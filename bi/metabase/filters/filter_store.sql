/*
================================================================================
Dashboard:    Bikelytics
Type:         Global Filter Auxiliary Query
Filter:       Store (Variable: {{tienda}})
Target Field: dw.dim_store.store_name (Text / Category -> Is)
Description:  Lists active store locations ordered alphabetically.
================================================================================
*/

SELECT DISTINCT store_name
FROM dw.dim_store
ORDER BY store_name;