CREATE OR REPLACE TABLE items AS
SELECT
    i.order_id,
    i.seller_id,
    i.product_id,
    i.price,
    i.freight_value,
    TRY_CAST(i.shipping_limit_date AS TIMESTAMP) AS shipping_limit_date,
    COALESCE(t.product_category_name_english, p.product_category_name) AS category,
    p.product_weight_g
FROM read_csv('olist_order_items_dataset.csv') AS i
LEFT JOIN read_csv('olist_products_dataset.csv') AS p USING (product_id)
LEFT JOIN read_csv('product_category_name_translation.csv') AS t USING (product_category_name);

CREATE OR REPLACE TABLE raw_orders AS
SELECT
    order_id,
    customer_id,
    order_status,
    TRY_CAST(order_purchase_timestamp AS TIMESTAMP) AS purchased_at,
    TRY_CAST(order_approved_at AS TIMESTAMP) AS approved_at,
    TRY_CAST(order_delivered_carrier_date AS TIMESTAMP) AS carrier_at,
    TRY_CAST(order_delivered_customer_date AS TIMESTAMP) AS delivered_at,
    TRY_CAST(order_estimated_delivery_date AS TIMESTAMP) AS estimated_at
FROM read_csv('olist_orders_dataset.csv');

-- One coordinate per ZIP prefix (median of all listed points).
CREATE OR REPLACE TABLE zip_points AS
SELECT
    geolocation_zip_code_prefix AS zip_code_prefix,
    MEDIAN(geolocation_lat) AS lat,
    MEDIAN(geolocation_lng) AS lng
FROM read_csv('olist_geolocation_dataset.csv')
WHERE geolocation_lat BETWEEN -90 AND 90
  AND geolocation_lng BETWEEN -180 AND 180
GROUP BY geolocation_zip_code_prefix;

-- strict_mode = false skips malformed comments; keep the latest review per order.
CREATE OR REPLACE TABLE reviews AS
SELECT
    order_id,
    review_id,
    COUNT(*) OVER (PARTITION BY order_id) AS review_rows,
    TRY_CAST(review_score AS INTEGER) AS review_score,
    review_comment_message AS review_text
FROM read_csv('olist_order_reviews_dataset.csv', strict_mode = false)
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY order_id
    ORDER BY
        TRY_CAST(review_answer_timestamp AS TIMESTAMP) DESC NULLS LAST,
        TRY_CAST(review_creation_date AS TIMESTAMP) DESC NULLS LAST,
        review_id DESC
) = 1;

CREATE OR REPLACE TABLE orders AS
WITH item_counts AS (
    SELECT
        order_id,
        COUNT(*) AS item_rows,
        COUNT(DISTINCT seller_id) AS seller_count,
        COUNT(DISTINCT product_id) AS product_count,
        SUM(price) AS price,
        SUM(freight_value) AS freight,
        MAX(product_weight_g) AS max_weight_g,
        ARG_MAX(category, price) AS category  -- category of the most expensive item
    FROM items
    GROUP BY order_id
), payment_counts AS (
    SELECT order_id, COUNT(*) AS payment_rows, SUM(payment_value) AS payment_value
    FROM read_csv('olist_order_payments_dataset.csv')
    GROUP BY order_id
)
SELECT
    o.*,
    c.customer_unique_id,
    c.customer_state,
    zip.lat AS customer_lat,
    zip.lng AS customer_lng,
    i.* EXCLUDE (order_id),
    p.payment_rows,
    p.payment_value,
    r.review_id,
    r.review_rows,
    r.review_score,
    r.review_text
FROM raw_orders AS o
LEFT JOIN read_csv('olist_customers_dataset.csv') AS c USING (customer_id)
LEFT JOIN zip_points AS zip ON c.customer_zip_code_prefix = zip.zip_code_prefix
LEFT JOIN item_counts AS i USING (order_id)
LEFT JOIN payment_counts AS p USING (order_id)
LEFT JOIN reviews AS r USING (order_id);

CREATE OR REPLACE TABLE order_sellers AS
WITH seller_items AS (
    SELECT
        i.order_id,
        i.seller_id,
        COUNT(*) AS seller_items,
        COUNT(i.shipping_limit_date) AS items_with_deadline,
        BOOL_OR(o.carrier_at > i.shipping_limit_date) AS any_item_late,
        MAX(GREATEST(EPOCH(o.carrier_at - i.shipping_limit_date) / 3600, 0)) AS handover_delay_hours
    FROM items AS i
    JOIN raw_orders AS o USING (order_id)
    GROUP BY i.order_id, i.seller_id
)
SELECT
    si.*,
    s.seller_state,
    zip.lat AS seller_lat,
    zip.lng AS seller_lng
FROM seller_items AS si
LEFT JOIN read_csv('olist_sellers_dataset.csv') AS s USING (seller_id)
LEFT JOIN zip_points AS zip ON s.seller_zip_code_prefix = zip.zip_code_prefix;
