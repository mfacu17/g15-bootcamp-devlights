/*
================================================================================
Dashboard:    Bikelytics
Type:         Global Filter Auxiliary Query
Filter:       Brand (Variable: {{marca}})
Target Field: dw.dim_product.brand_name (Text / Category -> Is)
Description:  Lists available bicycle brands from the product catalog
              ordered alphabetically.
================================================================================
*/

SELECT DISTINCT brand_name
FROM dw.dim_product
ORDER BY brand_name;