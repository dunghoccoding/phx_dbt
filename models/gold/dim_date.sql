SELECT
    gs.d::date AS calendar_date,
    TO_CHAR(gs.d, 'YYYYMMDD')::integer AS date_key,
    EXTRACT(YEAR FROM gs.d)::integer AS calendar_year,
    EXTRACT(MONTH FROM gs.d)::integer AS calendar_month,
    EXTRACT(WEEK FROM gs.d)::integer AS iso_week_of_year,
    EXTRACT(ISODOW FROM gs.d)::integer AS day_of_week_num,
    TRIM(TO_CHAR(gs.d, 'Day')) AS day_of_week_name,
    (EXTRACT(ISODOW FROM gs.d) IN (6, 7)) AS is_weekend
FROM generate_series(
    '2023-01-01'::timestamp,
    '2027-12-31'::timestamp,
    INTERVAL '1 day'
) AS gs(d)