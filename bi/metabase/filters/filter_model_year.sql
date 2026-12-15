/*
================================================================================
Dashboard:    Bikelytics
Type:         Global Filter Auxiliary Query
Filter:       Model Year (Variable: {{model_year}})
Target Field: dw.dim_product.model_year (Number -> Equal to)
Description:  Lists distinct non-null product model years associated with valid
              sales (excluding rejected orders), ordered chronologically.
================================================================================
*/

SELECT DISTINCT p.model_year
FROM dw.dim_product p
JOIN dw.fact_sales f ON p.product_id = f.product_id
WHERE f.order_status <> 3
  AND p.model_year IS NOT NULL
ORDER BY p.model_year;