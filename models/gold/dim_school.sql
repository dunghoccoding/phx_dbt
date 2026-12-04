SELECT
    'UNKNOWN'::text AS school_key,
    (-1)::integer AS school_id,
    'UNKNOWN'::text AS school_code,
    'Unknown School'::text AS school_name

UNION ALL

SELECT
    md5(school_id::text) AS school_key,
    school_id::integer AS school_id,
    school_code::text AS school_code,
    school_name::text AS school_name
FROM {{ ref('stg_school') }}