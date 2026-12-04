SELECT lesson_session_id, attendance_rate_pct
FROM {{ ref('fct_lesson_attendance_summary') }}
WHERE attendance_rate_pct < 0 OR attendance_rate_pct > 100