WITH trips AS (
    SELECT id, shift_code, start_at
    FROM {{ dedup_bronze('bus__bus_attendance') }} AS t
),
roster AS (
    SELECT id, bus_attendance_id, TRIM(student_code) AS student_code, school_id, created_at
    FROM {{ dedup_bronze('bus__bus_attendance_detail') }} AS t
    WHERE student_code IS NOT NULL AND TRIM(student_code) <> ''
),
logs AS (
    SELECT bus_attendance_detail_id, attendance_status, get_on_at, get_off_at
    FROM {{ dedup_bronze('bus__bus_attendance_log') }} AS t
    WHERE attendance_status IN (1, 2, 3)
),
joined AS (
    SELECT
        r.student_code,
        r.school_id,
        tr.shift_code,
        lg.attendance_status,
        lg.get_on_at,
        lg.get_off_at,
        {{ vn_school_date('COALESCE(lg.get_on_at, lg.get_off_at, tr.start_at, r.created_at)') }} AS attendance_date
    FROM logs AS lg
    INNER JOIN roster AS r
        ON lg.bus_attendance_detail_id = r.id
    INNER JOIN trips AS tr
        ON r.bus_attendance_id = tr.id
)

SELECT
    student_code,
    attendance_date,
    MAX(school_id)::integer AS school_id,
    BOOL_OR(shift_code = 'MORNING' AND attendance_status IN (1, 2)) AS morning_bus_boarded_flag,
    MIN(CASE WHEN shift_code = 'MORNING' AND attendance_status IN (1, 2) THEN get_on_at END) AS first_morning_bus_on_at,
    BOOL_OR(shift_code = 'AFTERNOON' AND attendance_status IN (1, 2)) AS afternoon_bus_boarded_flag,
    MAX(CASE WHEN shift_code = 'AFTERNOON' AND attendance_status IN (1, 2) THEN COALESCE(get_off_at, get_on_at) END) AS last_afternoon_bus_off_at,
    BOOL_OR(attendance_status = 3) AS bus_marked_absent_flag
FROM joined
GROUP BY student_code, attendance_date