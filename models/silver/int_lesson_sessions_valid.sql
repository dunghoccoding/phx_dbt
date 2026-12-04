WITH lessons AS (
    SELECT id, classroom_id, lesson_id, subject_name, start_at, end_at, school_id, status, created_at
    FROM {{ dedup_bronze('attendance__student_affairs_attendance_lesson') }} AS t
),
details AS (
    SELECT
        id,
        attendance_lesson_id,
        TRIM(student_code) AS student_code,
        status,
        attendance_at,
        created_at,
        updated_at
    FROM {{ dedup_bronze('attendance__student_affairs_attendance_lesson_detail') }} AS t
    WHERE status IN (1, 2, 3, 4, 5)
      AND student_code IS NOT NULL
      AND TRIM(student_code) <> ''
),
active_session_ids AS (
    SELECT id AS lesson_session_id
    FROM lessons
    WHERE status = 2

    UNION

    SELECT DISTINCT attendance_lesson_id AS lesson_session_id
    FROM details
    WHERE status IN (1, 2, 3, 4)
),
ranked AS (
    SELECT
        det.id AS lesson_detail_id,
        les.id AS lesson_session_id,
        les.school_id::integer AS school_id,
        les.classroom_id::integer AS classroom_id,
        les.lesson_id::integer AS lesson_id,
        COALESCE(NULLIF(TRIM(les.subject_name), ''), 'Unknown Subject') AS subject_name,
        les.start_at AS session_start_at,
        {{ vn_school_date('COALESCE(les.start_at, det.attendance_at, les.created_at)') }} AS attendance_date,
        det.student_code,
        det.status::integer AS lesson_status_code,
        sc.status_label AS lesson_status_label,
        det.attendance_at,
        ROW_NUMBER() OVER (
            PARTITION BY les.id, det.student_code
            ORDER BY COALESCE(det.updated_at, det.created_at) DESC NULLS LAST, det.id DESC
        ) AS rn
    FROM details AS det
    INNER JOIN active_session_ids AS act
        ON det.attendance_lesson_id = act.lesson_session_id
    INNER JOIN lessons AS les
        ON det.attendance_lesson_id = les.id
    LEFT JOIN {{ ref('seed_attendance_status_codes') }} AS sc
        ON sc.domain = 'lesson' AND sc.status_code = det.status
)

SELECT
    md5(lesson_session_id::text || '|' || student_code) AS lesson_student_key,
    lesson_detail_id,
    lesson_session_id,
    school_id,
    classroom_id,
    lesson_id,
    subject_name,
    session_start_at,
    attendance_date,
    student_code,
    lesson_status_code,
    lesson_status_label,
    attendance_at
FROM ranked
WHERE rn = 1