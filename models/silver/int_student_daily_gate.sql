WITH gate_header AS (
    SELECT id, student_id, school_id, checkin_at, checkout_at, created_at
    FROM {{ dedup_bronze('attendance__student_checkin_gate') }} AS t
    WHERE student_id IS NOT NULL
),
gate_shift AS (
    SELECT student_checkin_gate_id, checkin_at, checkout_at
    FROM {{ dedup_bronze('attendance__student_checkin_gate_shift') }} AS t
    WHERE checkin_at IS NOT NULL OR checkout_at IS NOT NULL
),
all_scans AS (
    SELECT
        gh.student_id::integer AS student_id,
        gh.school_id::integer AS school_id,
        gh.checkin_at,
        gh.checkout_at,
        {{ vn_school_date('COALESCE(gh.checkin_at, gh.checkout_at, gh.created_at)') }} AS attendance_date
    FROM gate_header AS gh
    WHERE gh.checkin_at IS NOT NULL OR gh.checkout_at IS NOT NULL

    UNION ALL

    SELECT
        gh.student_id::integer AS student_id,
        gh.school_id::integer AS school_id,
        gs.checkin_at,
        gs.checkout_at,
        {{ vn_school_date('COALESCE(gs.checkin_at, gs.checkout_at, gh.created_at)') }} AS attendance_date
    FROM gate_shift AS gs
    INNER JOIN gate_header AS gh
        ON gs.student_checkin_gate_id = gh.id
)

SELECT
    student_id,
    attendance_date,
    MAX(school_id)::integer AS school_id,
    TRUE AS gate_checkin_flag,
    MIN(checkin_at) AS first_gate_checkin_at,
    MAX(checkout_at) AS last_gate_checkout_at
FROM all_scans
GROUP BY student_id, attendance_date