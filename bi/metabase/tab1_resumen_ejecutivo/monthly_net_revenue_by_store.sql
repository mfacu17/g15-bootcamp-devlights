/*
================================================================================
Dashboard:     Bikelytics
Tab:           Tab 1 - Executive Summary
Card:          Monthly Net Revenue Trend by Store
Visualization: Line / Area Chart (X-Axis: period | Y-Axis: net_revenue | Series: store)
Description:   Tracks monthly net revenue evolution across stores over time,
               excluding rejected orders (order_status <> 3).

Variables (Field Filters):
  - {{year}}     -> dw.dim_date.year
  - {{month}}    -> dw.dim_date.month_label
  - {{store}}    -> dw.dim_store.store_name
  - {{category}} -> dw.dim_product.category_name
  - {{brand}}    -> dw.dim_product.brand_name
  - {{model}}    -> dw.dim_product.model_name
================================================================================
*/

SELECT
    d.year_month AS period,
    s.store_name AS store,
    ROUND(SUM(f.net_amount), 2) AS net_revenue
FROM dw.fact_sales f
JOIN dw.dim_date d ON f.order_date_key = d.date_key
JOIN dw.dim_store s ON f.store_id = s.store_id
JOIN dw.dim_product p ON f.product_id = p.product_id
WHERE f.order_status <> 3
  [[AND {{year}}]]
  [[AND {{month}}]]
  [[AND {{store}}]]
  [[AND {{category}}]]
  [[AND {{brand}}]]
  [[AND {{model}}]]
GROUP BY d.year_month, s.store_name
ORDER BY d.year_month, s.store_name;