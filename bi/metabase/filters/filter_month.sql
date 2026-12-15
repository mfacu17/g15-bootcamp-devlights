/*
================================================================================
Dashboard:    Bikelytics
Type:         Global Filter Auxiliary Query
Filter:       Month (Variable: {{mes}})
Target Field: dw.dim_date.month_label (Text / Category -> Is)
Description:  Lists months with a numeric prefix (01 - January to
              12 - December) to preserve chronological sorting in Metabase
              dropdown menus.
================================================================================
*/

SELECT DISTINCT month_label
FROM dw.dim_date
ORDER BY month_label;