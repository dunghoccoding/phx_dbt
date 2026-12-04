WITH classes AS (
    SELECT id, classroom_id, teacher_code, school_id, created_at
    FROM {{ dedup_bronze('attendance__student_affairs_attendance_class') }} AS t
),
details AS (
    SELECT id, attendance_class_id, TRIM(student_code) AS student_code, "time", created_at
    FROM {{ dedup_bronze('attendance__student_affairs_attendance_class_detail') }} AS t
    WHERE student_code IS NOT NULL AND TRIM(student_code) <> ''
),
logs AS (
    SELECT id, attendance_class_detail_id, status, come_in_at, created_at, updated_at
    FROM {{ dedup_bronze('attendance__student_affairs_attendance_class_log') }} AS t
    WHERE status IN (1, 2, 3, 4)
),
ranked AS (
    SELECT
        det.student_code,
        {{ vn_school_date('COALESCE(det."time", cls.created_at)') }} AS attendance_date,
        cls.school_id::integer AS school_id,
        cls.classroom_id::integer AS classroom_id,
        lg.status::integer AS homeroom_status_code,
        sc.status_label AS homeroom_status_label,
        lg.come_in_at AS homeroom_come_in_at,
        ROW_NUMBER() OVER (
            PARTITION BY det.student_code, {{ vn_school_date('COALESCE(det."time", cls.created_at)') }}
            ORDER BY COALESCE(lg.updated_at, lg.created_at) DESC NULLS LAST, lg.id DESC
        ) AS rn
    FROM logs AS lg
    INNER JOIN details AS det
        ON lg.attendance_class_detail_id = det.id
    INNER JOIN classes AS cls
        ON det.attendance_class_id = cls.id
    LEFT JOIN {{ ref('seed_attendance_status_codes') }} AS sc
        ON sc.domain = 'homeroom' AND sc.status_code = lg.status
)

SELECT
    md5(student_code || '|' || attendance_date::text) AS daily_homeroom_key,
    student_code,
    attendance_date,
    school_id,
    classroom_id,
    homeroom_status_code,
    homeroom_status_label,
    homeroom_come_in_at
FROM ranked
WHERE rn = 1