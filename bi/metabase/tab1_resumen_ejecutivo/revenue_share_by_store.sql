/*
================================================================================
Dashboard:     Bikelytics
Tab:           Tab 1 - Executive Summary
Card:          Net Revenue Share by Store
Visualization: Row Chart (Y-Axis: store | X-Axis: revenue_share_pct)
Description:   Calculates net revenue and percentage share per store over
               total filtered net revenue, excluding rejected orders
               (order_status <> 3).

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
    s.store_name AS store,
    ROUND(SUM(f.net_amount), 2) AS net_revenue,
    ROUND(
        SUM(f.net_amount) / NULLIF(SUM(SUM(f.net_amount)) OVER (), 0),
        4
    ) AS revenue_share_pct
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
GROUP BY s.store_name
ORDER BY net_revenue DESC;