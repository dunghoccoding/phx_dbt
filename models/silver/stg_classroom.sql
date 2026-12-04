
WITH classrooms AS (
    SELECT * FROM {{ dedup_bronze('public__classroom') }} as t
),
grades AS (
    SELECT * FROM {{ dedup_bronze('public__grade') }} as t
),
school_years AS (
    SELECT * FROM {{ dedup_bronze('public__school_year') }} AS t
)

SELECT
    c.id::integer AS classroom_id,
    COALESCE(NULLIF(TRIM(c.code), ''), 'CLS_' || c.id::text) AS classroom_code,
    TRIM(c.name) AS classroom_name,
    c.school_id::integer AS school_id,
    c.grade_id::integer AS grade_id,
    TRIM(g.code) AS grade_code,
    COALESCE(TRIM(g.name), 'Unknown Grade') AS grade_name,
    g.educational_level_id::integer AS educational_level_id,
    c.school_year_id::integer AS school_year_id,
    COALESCE(TRIM(sy.name), 'Unknown Year') AS school_year_name,
    sy.start_at AS school_year_start_at,
    sy.end_at AS school_year_end_at,
    c.created_at,
    c.updated_at
FROM classrooms AS c
LEFT JOIN grades AS g
    ON c.grade_id = g.id
LEFT JOIN school_years AS sy
    ON c.school_year_id = sy.id