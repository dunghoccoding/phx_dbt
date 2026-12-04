SELECT
    'UNKNOWN'::text AS classroom_key,
    (-1)::integer AS classroom_id,
    'UNKNOWN'::text AS classroom_code,
    'Unknown Classroom'::text AS classroom_name,
    (-1)::integer AS school_id,
    (-1)::integer AS grade_id,
    'Unknown Grade'::text AS grade_name,
    (-1)::integer AS educational_level_id,
    'Unknown Year'::text AS school_year_name

UNION ALL

SELECT
    md5(classroom_id::text) AS classroom_key,
    classroom_id::integer AS classroom_id,
    classroom_code::text AS classroom_code,
    classroom_name::text AS classroom_name,
    COALESCE(school_id, -1)::integer AS school_id,
    COALESCE(grade_id, -1)::integer AS grade_id,
    grade_name::text AS grade_name,
    COALESCE(educational_level_id, -1)::integer AS educational_level_id,
    school_year_name::text AS school_year_name
FROM {{ ref('stg_classroom') }}