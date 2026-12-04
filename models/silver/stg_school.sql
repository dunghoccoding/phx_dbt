SELECT
    s.id::integer AS school_id,
    COALESCE(NULLIF(TRIM(s.code), ''), 'SCH_' || s.id::text) AS school_code,
    TRIM(s.name) AS school_name,
    s.created_at,
    s.updated_at
FROM {{ dedup_bronze('public__school') }} AS s