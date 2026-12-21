# Olist Revenue Stagnation Analysis

[한국어](README.md)

Revenue stopped growing in 2018. What should be fixed first to grow it again? This project starts from how revenue breaks down and narrows down to low review scores and late deliveries.

## Data

[Brazilian E-Commerce (Olist)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce): 99,441 Brazilian e-commerce orders with item, payment, review, seller and location records (analysis period Jan 2017 to Aug 2018)

## Analysis

- Aggregated items, payments and reviews to one row per order with DuckDB
- Split revenue into orders and average order value, compared same months year over year, checked repeat purchases
- Compared 1-2 star review rates across factors, and review keywords with YAKE
- Compared late deliveries by stage, seller and customer state, and distance band
- Ranked sellers by late handovers, with bootstrap 95% intervals
