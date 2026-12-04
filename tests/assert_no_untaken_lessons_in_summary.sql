SELECT lesson_session_id, marked_students_count
FROM {{ ref('fct_lesson_attendance_summary') }}
WHERE marked_students_count IS NULL OR marked_students_count <= 0