
WITH profiles AS (
    SELECT *
    FROM {{ dedup_bronze('public__profile_student') }} as t
    WHERE student_id IS NOT NULL
      AND user_code IS NOT NULL
      AND TRIM(user_code) <> ''
),
users AS (
    SELECT * FROM {{ dedup_bronze('public__users') }} as t
),
latest_enrollment AS (
    SELECT
        cs.student_id,
        cs.classroom_id
    FROM (
        SELECT
            enr.student_id,
            enr.classroom_id,
            ROW_NUMBER() OVER (
                PARTITION BY enr.student_id
                ORDER BY COALESCE(cl.school_year_start_at, enr.created_at) DESC NULLS LAST, enr.id DESC
            ) AS rn
        FROM {{ dedup_bronze('public__classroom_student') }} AS enr
        LEFT JOIN {{ ref('stg_classroom') }} AS cl
            ON enr.classroom_id = cl.classroom_id
        WHERE enr.student_id IS NOT NULL
    ) AS cs
    WHERE cs.rn = 1
)

SELECT
    md5(p.student_id::text || '|' || TRIM(p.user_code)) AS student_key,
    p.student_id::integer AS student_id,
    TRIM(p.user_code) AS student_code,
    le.classroom_id::integer AS current_classroom_id,
    p.grade_id::integer AS grade_id,
    p.school_id::integer AS school_id,
    u.gender::integer AS gender,
    EXTRACT(YEAR FROM (p.birth_day AT TIME ZONE 'Asia/Ho_Chi_Minh'))::integer AS birth_year,
    p.student_status::integer AS student_status,
    {{ vn_school_date('p.admission_date') }} AS admission_date,
    -- Các trường PII đã được băm một chiều HMAC-SHA256
    {{ hash_pii('u.phone_number') }} AS phone_hash,
    {{ hash_pii('u.email') }} AS email_hash,
    {{ hash_pii('u.cccd_number') }} AS cccd_hash,
    {{ hash_pii('p."CSDLQG_code"') }} AS csdlqg_code_hash,
    {{ hash_pii('p.address') }} AS address_hash,
    p.created_at,
    p.updated_at
FROM profiles AS p
LEFT JOIN users AS u
    ON p.student_id = u.id
LEFT JOIN latest_enrollment AS le
    ON p.student_id = le.student_id