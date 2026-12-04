SELECT
    'UNKNOWN'::text AS student_key,
    (-1)::integer AS student_id,
    'UNKNOWN'::text AS student_code,
    (-1)::integer AS current_classroom_id,
    (-1)::integer AS grade_id,
    (-1)::integer AS school_id,
    (-1)::integer AS gender,
    NULL::integer AS birth_year,
    (-1)::integer AS student_status,
    NULL::date AS admission_date,
    NULL::text AS phone_hash,
    NULL::text AS email_hash,
    NULL::text AS cccd_hash,
    NULL::text AS csdlqg_code_hash,
    NULL::text AS address_hash

UNION ALL

SELECT
    student_key::text AS student_key,
    student_id::integer AS student_id,
    student_code::text AS student_code,
    COALESCE(current_classroom_id, -1)::integer AS current_classroom_id,
    COALESCE(grade_id, -1)::integer AS grade_id,
    COALESCE(school_id, -1)::integer AS school_id,
    COALESCE(gender, -1)::integer AS gender,
    birth_year::integer AS birth_year,
    COALESCE(student_status, -1)::integer AS student_status,
    admission_date::date AS admission_date,
    phone_hash::text AS phone_hash,
    email_hash::text AS email_hash,
    cccd_hash::text AS cccd_hash,
    csdlqg_code_hash::text AS csdlqg_code_hash,
    address_hash::text AS address_hash
FROM {{ ref('int_student_bridge') }}