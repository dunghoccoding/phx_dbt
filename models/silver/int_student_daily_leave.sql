WITH approved_leaves AS (
    SELECT
        lv.id AS leave_request_id,
        TRIM(lv.student_code) AS student_code,
        lv.school_id::integer AS school_id,
        lv.classroom_id::integer AS classroom_id,
        COALESCE(opt.code, 'FULL_DAY') AS leave_type_code,
        lv.shift_code,
        {{ vn_school_date('lv.on_leave_at') }} AS start_date,
        CASE
            WHEN lv.go_school_at IS NOT NULL
             AND ({{ vn_school_date('lv.go_school_at') }} - 1) >= {{ vn_school_date('lv.on_leave_at') }}
            THEN LEAST(
                ({{ vn_school_date('lv.go_school_at') }} - 1),
                ({{ vn_school_date('lv.on_leave_at') }} + 30)
            )
            ELSE {{ vn_school_date('lv.on_leave_at') }}
        END AS end_date,
        COALESCE(lv.updated_at, lv.created_at) AS last_modified_at
    FROM {{ dedup_bronze('public__student_affairs_on_leave') }} AS lv
    LEFT JOIN {{ dedup_bronze('public__student_affairs_on_leave_option') }} AS opt
        ON lv.option_id = opt.id
    WHERE lv.status = 1
      AND lv.on_leave_at IS NOT NULL
      AND lv.student_code IS NOT NULL
      AND TRIM(lv.student_code) <> ''
),
expanded AS (
    SELECT
        al.leave_request_id,
        al.student_code,
        gs.day_dt::date AS attendance_date,
        al.school_id,
        al.classroom_id,
        al.leave_type_code,
        al.shift_code,
        al.last_modified_at
    FROM approved_leaves AS al
    CROSS JOIN LATERAL generate_series(
        al.start_date::timestamp,
        al.end_date::timestamp,
        INTERVAL '1 day'
    ) AS gs(day_dt)
    WHERE al.start_date = al.end_date
       OR EXTRACT(ISODOW FROM gs.day_dt) NOT IN (6, 7)
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY student_code, attendance_date
            ORDER BY
                CASE WHEN leave_type_code = 'FULL_DAY' THEN 1 ELSE 2 END,
                last_modified_at DESC NULLS LAST,
                leave_request_id DESC
        ) AS rn
    FROM expanded
)

SELECT
    md5(student_code || '|' || attendance_date::text) AS daily_leave_key,
    student_code,
    attendance_date,
    school_id,
    classroom_id,
    leave_request_id,
    leave_type_code,
    shift_code
FROM ranked
WHERE rn = 1