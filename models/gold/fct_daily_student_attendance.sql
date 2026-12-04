-- Grain: 1 dòng = 1 học sinh × 1 ngày học (giờ Việt Nam)
WITH bridge AS (
    SELECT student_key, student_id, student_code, current_classroom_id, school_id
    FROM {{ ref('int_student_bridge') }}
),
bus AS (
    SELECT * FROM {{ ref('int_student_daily_bus') }}
),
gate AS (
    -- Cổng trường dùng student_id -> đổi sang student_code qua bảng cầu nối
    SELECT
        br.student_code,
        g.attendance_date,
        g.school_id,
        g.gate_checkin_flag,
        g.first_gate_checkin_at,
        g.last_gate_checkout_at
    FROM {{ ref('int_student_daily_gate') }} AS g
    INNER JOIN bridge AS br
        ON g.student_id = br.student_id
),
homeroom AS (
    SELECT * FROM {{ ref('int_student_daily_homeroom') }}
),
leave AS (
    SELECT * FROM {{ ref('int_student_daily_leave') }}
),
lessons AS (
    SELECT
        student_code,
        attendance_date,
        MAX(school_id) AS school_id,
        MAX(classroom_id) AS classroom_id,
        COUNT(*) AS completed_lessons_count,
        COUNT(*) FILTER (WHERE lesson_status_code = 2) AS absent_lessons_count,
        COUNT(*) FILTER (WHERE lesson_status_code IN (3, 4)) AS late_lessons_count,
        COUNT(*) FILTER (WHERE lesson_status_code = 5) AS leave_lessons_count
    FROM {{ ref('int_lesson_sessions_valid') }}
    GROUP BY student_code, attendance_date
),
spine AS (
    SELECT student_code, attendance_date FROM bus
    UNION
    SELECT student_code, attendance_date FROM gate
    UNION
    SELECT student_code, attendance_date FROM homeroom
    UNION
    SELECT student_code, attendance_date FROM leave
    UNION
    SELECT student_code, attendance_date FROM lessons
),
joined AS (
    SELECT
        s.student_code,
        s.attendance_date,
        br.student_key,
        COALESCE(hr.school_id, lv.school_id, ls.school_id, bs.school_id, gt.school_id, br.school_id) AS school_id,
        COALESCE(hr.classroom_id, lv.classroom_id, ls.classroom_id, br.current_classroom_id) AS classroom_id,
        COALESCE(bs.morning_bus_boarded_flag, FALSE) AS morning_bus_boarded_flag,
        bs.first_morning_bus_on_at,
        COALESCE(bs.afternoon_bus_boarded_flag, FALSE) AS afternoon_bus_boarded_flag,
        bs.last_afternoon_bus_off_at,
        COALESCE(gt.gate_checkin_flag, FALSE) AS gate_checkin_flag,
        gt.first_gate_checkin_at,
        gt.last_gate_checkout_at,
        hr.homeroom_status_code,
        COALESCE(hr.homeroom_status_label, 'NOT_TAKEN') AS homeroom_status_label,
        hr.homeroom_come_in_at,
        COALESCE(ls.completed_lessons_count, 0) AS completed_lessons_count,
        COALESCE(ls.absent_lessons_count, 0) AS absent_lessons_count,
        COALESCE(ls.late_lessons_count, 0) AS late_lessons_count,
        COALESCE(ls.leave_lessons_count, 0) AS leave_lessons_count,
        (lv.student_code IS NOT NULL) AS approved_leave_flag,
        lv.leave_type_code
    FROM spine AS s
    LEFT JOIN bridge AS br
        ON s.student_code = br.student_code
    LEFT JOIN bus AS bs
        ON s.student_code = bs.student_code AND s.attendance_date = bs.attendance_date
    LEFT JOIN gate AS gt
        ON s.student_code = gt.student_code AND s.attendance_date = gt.attendance_date
    LEFT JOIN homeroom AS hr
        ON s.student_code = hr.student_code AND s.attendance_date = hr.attendance_date
    LEFT JOIN leave AS lv
        ON s.student_code = lv.student_code AND s.attendance_date = lv.attendance_date
    LEFT JOIN lessons AS ls
        ON s.student_code = ls.student_code AND s.attendance_date = ls.attendance_date
)

SELECT
    md5(j.student_code || '|' || j.attendance_date::text) AS daily_attendance_key,
    COALESCE(j.student_key, 'UNKNOWN') AS student_key,
    j.student_code,
    j.attendance_date,
    COALESCE(dd.date_key, TO_CHAR(j.attendance_date, 'YYYYMMDD')::integer) AS date_key,
    COALESCE(dsch.school_key, 'UNKNOWN') AS school_key,
    COALESCE(dcls.classroom_key, 'UNKNOWN') AS classroom_key,
    j.morning_bus_boarded_flag,
    j.first_morning_bus_on_at,
    j.afternoon_bus_boarded_flag,
    j.last_afternoon_bus_off_at,
    j.gate_checkin_flag,
    j.first_gate_checkin_at,
    j.last_gate_checkout_at,
    j.homeroom_status_code,
    j.homeroom_status_label,
    j.homeroom_come_in_at,
    j.completed_lessons_count,
    j.absent_lessons_count,
    j.late_lessons_count,
    j.leave_lessons_count,
    j.approved_leave_flag,
    j.leave_type_code
FROM joined AS j
LEFT JOIN {{ ref('dim_date') }} AS dd
    ON dd.calendar_date = j.attendance_date
LEFT JOIN {{ ref('dim_school') }} AS dsch
    ON dsch.school_id = j.school_id
LEFT JOIN {{ ref('dim_classroom') }} AS dcls
    ON dcls.classroom_id = j.classroom_id