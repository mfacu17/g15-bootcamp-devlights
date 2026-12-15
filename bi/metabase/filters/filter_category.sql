/*
================================================================================
Dashboard:    Bikelytics
Type:         Global Filter Auxiliary Query
Filter:       Category (Variable: {{categoria}})
Target Field: dw.dim_product.category_name (Text / Category -> Is)
Description:  Lists bicycle categories from the product catalog ordered
              alphabetically.
================================================================================
*/

SELECT DISTINCT category_name
FROM dw.dim_product
ORDER BY category_name;