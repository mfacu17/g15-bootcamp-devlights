/*
================================================================================
Dashboard:    Bikelytics
Type:         Global Filter Auxiliary Query
Filter:       Model (Variable: {{modelo}})
Target Field: dw.dim_product.model_name (Text / Category -> Is)
Description:  Lists distinct product model names excluding null values.
================================================================================
*/

SELECT DISTINCT model_name
FROM dw.dim_product
WHERE model_name IS NOT NULL
ORDER BY model_name;