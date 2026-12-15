/*
================================================================================
Dashboard:     Bikelytics
Tab:           Tab 1 - Executive Summary
Card:          Valid Orders (KPI)
Visualization: Number (Scalar KPI)
Description:   Counts distinct valid orders excluding rejected orders
               (order_status <> 3).

Variables (Field Filters):
  - {{anio}}      -> dw.dim_date.year
  - {{mes}}       -> dw.dim_date.month_label
  - {{tienda}}    -> dw.dim_store.store_name
  - {{categoria}} -> dw.dim_product.category_name
  - {{marca}}     -> dw.dim_product.brand_name
  - {{modelo}}    -> dw.dim_product.model_name
================================================================================
*/

SELECT
    COUNT(DISTINCT f.order_id) AS valid_orders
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
  [[AND {{model}}]];