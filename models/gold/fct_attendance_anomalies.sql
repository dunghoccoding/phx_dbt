-- Grain: 1 dòng = 1 học sinh × 1 ngày × 1 loại cảnh báo
WITH daily AS (
    SELECT
        student_key,
        student_code,
        attendance_date,
        date_key,
        school_key,
        classroom_key,
        morning_bus_boarded_flag,
        first_morning_bus_on_at,
        gate_checkin_flag,
        first_gate_checkin_at,
        homeroom_status_code,
        absent_lessons_count,
        approved_leave_flag
    FROM {{ ref('fct_daily_student_attendance') }}
),
rules AS (
    -- Luật 1: Đã lên xe buýt sáng nhưng vắng không phép ở lớp
    SELECT
        d.*,
        'BUS_BOARDED_CLASS_ABSENT'::text AS anomaly_type,
        'CRITICAL'::text AS severity,
        'Lên xe sáng lúc '
            || COALESCE(TO_CHAR(d.first_morning_bus_on_at AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI'), '?')
            || ' nhưng lớp chủ nhiệm báo vắng không phép' AS evidence_summary
    FROM daily AS d
    WHERE d.morning_bus_boarded_flag AND d.homeroom_status_code = 3

    UNION ALL

    -- Luật 2: Đã quét thẻ qua cổng nhưng vắng không phép ở lớp
    SELECT
        d.*,
        'GATE_CHECKIN_CLASS_ABSENT'::text,
        'HIGH'::text,
        'Quét cổng lúc '
            || COALESCE(TO_CHAR(d.first_gate_checkin_at AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI'), '?')
            || ' nhưng lớp chủ nhiệm báo vắng không phép'
    FROM daily AS d
    WHERE d.gate_checkin_flag AND d.homeroom_status_code = 3

    UNION ALL

    -- Luật 3: Vắng không phép và không có đơn nghỉ được duyệt
    SELECT
        d.*,
        'UNEXCUSED_CLASS_ABSENCE'::text,
        'MEDIUM'::text,
        'Vắng không phép, không có đơn nghỉ được duyệt'
    FROM daily AS d
    WHERE d.homeroom_status_code = 3 AND NOT d.approved_leave_flag

    UNION ALL

    -- Luật 4: Có mặt / đi muộn đầu giờ nhưng bỏ tiết bộ môn
    SELECT
        d.*,
        'HOMEROOM_PRESENT_LESSON_ABSENT'::text,
        'HIGH'::text,
        'Có mặt đầu giờ nhưng vắng không phép '
            || d.absent_lessons_count::text || ' tiết bộ môn'
    FROM daily AS d
    WHERE d.homeroom_status_code IN (1, 4) AND d.absent_lessons_count > 0
)

SELECT
    md5(student_code || '|' || attendance_date::text || '|' || anomaly_type) AS anomaly_key,
    student_key,
    student_code,
    attendance_date,
    date_key,
    school_key,
    classroom_key,
    anomaly_type,
    severity,
    evidence_summary
FROM rules