/*
================================================================================
Dashboard:    Bikelytics
Type:         Global Filter Auxiliary Query
Filter:       Year (Variable: {{anio}})
Target Field: dw.dim_date.year (Number -> Equal to)
Description:  Lists available years in the calendar dimension ordered
              chronologically.
================================================================================
*/

SELECT DISTINCT year
FROM dw.dim_date
ORDER BY year;