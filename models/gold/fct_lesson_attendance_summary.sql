-- Grain: 1 dòng = 1 tiết học đã thực sự điểm danh (1 lớp × 1 ngày × 1 tiết)
WITH agg AS (
    SELECT
        lesson_session_id,
        MAX(classroom_id) AS classroom_id,
        MAX(school_id) AS school_id,
        MIN(attendance_date) AS attendance_date,
        MAX(subject_name) AS subject_name,
        MAX(lesson_id) AS lesson_id,
        MIN(session_start_at) AS session_start_at,
        COUNT(*) AS marked_students_count,
        COUNT(*) FILTER (WHERE lesson_status_code = 1) AS present_count,
        COUNT(*) FILTER (WHERE lesson_status_code = 2) AS absent_unexcused_count,
        COUNT(*) FILTER (WHERE lesson_status_code IN (3, 4)) AS late_count,
        COUNT(*) FILTER (WHERE lesson_status_code = 5) AS absent_on_leave_count
    FROM {{ ref('int_lesson_sessions_valid') }}
    GROUP BY lesson_session_id
)

SELECT
    md5(a.lesson_session_id::text) AS lesson_summary_key,
    a.lesson_session_id,
    a.attendance_date,
    COALESCE(dd.date_key, TO_CHAR(a.attendance_date, 'YYYYMMDD')::integer) AS date_key,
    COALESCE(dsch.school_key, 'UNKNOWN') AS school_key,
    COALESCE(dcls.classroom_key, 'UNKNOWN') AS classroom_key,
    a.subject_name,
    a.lesson_id,
    a.session_start_at,
    a.marked_students_count,
    a.present_count,
    a.absent_unexcused_count,
    a.late_count,
    a.absent_on_leave_count,
    ROUND(
        100.0 * (a.present_count + a.late_count) / NULLIF(a.marked_students_count, 0),
        2
    ) AS attendance_rate_pct
FROM agg AS a
LEFT JOIN {{ ref('dim_date') }} AS dd
    ON dd.calendar_date = a.attendance_date
LEFT JOIN {{ ref('dim_school') }} AS dsch
    ON dsch.school_id = a.school_id
LEFT JOIN {{ ref('dim_classroom') }} AS dcls
    ON dcls.classroom_id = a.classroom_id