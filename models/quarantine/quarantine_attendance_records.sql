WITH valid_students AS (
    SELECT student_id, student_code
    FROM {{ ref('int_student_bridge') }}
),
homeroom_raw AS (
    SELECT id, student_code, school_id, created_at
    FROM {{ dedup_bronze('attendance__student_affairs_attendance_class_detail') }} AS t
),
bus_raw AS (
    SELECT id, student_code, school_id, created_at
    FROM {{ dedup_bronze('bus__bus_attendance_detail') }} AS t
),
gate_raw AS (
    SELECT id, student_id, school_id, created_at
    FROM {{ dedup_bronze('attendance__student_checkin_gate') }} AS t
    WHERE checkin_at IS NOT NULL OR checkout_at IS NOT NULL
),
leave_raw AS (
    SELECT id, student_code, on_leave_at, school_id, created_at
    FROM {{ dedup_bronze('public__student_affairs_on_leave') }} AS t
),
flagged AS (
    SELECT
        'homeroom'::text AS source_domain,
        h.id::bigint AS raw_record_id,
        h.student_code::text AS raw_student_identifier,
        h.school_id::integer AS school_id,
        h.created_at AS record_created_at,
        CASE
            WHEN h.student_code IS NULL OR TRIM(h.student_code) = '' THEN 'MISSING_STUDENT_CODE'
            ELSE 'ORPHAN_STUDENT_CODE'
        END AS error_reason
    FROM homeroom_raw AS h
    LEFT JOIN valid_students AS vs
        ON TRIM(h.student_code) = vs.student_code
    WHERE h.student_code IS NULL OR TRIM(h.student_code) = '' OR vs.student_code IS NULL

    UNION ALL

    SELECT
        'bus'::text AS source_domain,
        b.id::bigint AS raw_record_id,
        b.student_code::text AS raw_student_identifier,
        b.school_id::integer AS school_id,
        b.created_at AS record_created_at,
        CASE
            WHEN b.student_code IS NULL OR TRIM(b.student_code) = '' THEN 'MISSING_STUDENT_CODE'
            ELSE 'ORPHAN_STUDENT_CODE'
        END AS error_reason
    FROM bus_raw AS b
    LEFT JOIN valid_students AS vs
        ON TRIM(b.student_code) = vs.student_code
    WHERE b.student_code IS NULL OR TRIM(b.student_code) = '' OR vs.student_code IS NULL

    UNION ALL

    SELECT
        'gate'::text AS source_domain,
        g.id::bigint AS raw_record_id,
        g.student_id::text AS raw_student_identifier,
        g.school_id::integer AS school_id,
        g.created_at AS record_created_at,
        CASE
            WHEN g.student_id IS NULL THEN 'MISSING_STUDENT_ID'
            ELSE 'ORPHAN_STUDENT_ID'
        END AS error_reason
    FROM gate_raw AS g
    LEFT JOIN valid_students AS vs
        ON g.student_id = vs.student_id
    WHERE g.student_id IS NULL OR vs.student_id IS NULL

    UNION ALL

    SELECT
        'on_leave'::text AS source_domain,
        lv.id::bigint AS raw_record_id,
        lv.student_code::text AS raw_student_identifier,
        lv.school_id::integer AS school_id,
        lv.created_at AS record_created_at,
        CASE
            WHEN lv.student_code IS NULL OR TRIM(lv.student_code) = '' THEN 'MISSING_STUDENT_CODE'
            WHEN lv.on_leave_at IS NULL THEN 'MISSING_ON_LEAVE_AT'
            ELSE 'ORPHAN_STUDENT_CODE'
        END AS error_reason
    FROM leave_raw AS lv
    LEFT JOIN valid_students AS vs
        ON TRIM(lv.student_code) = vs.student_code
    WHERE lv.student_code IS NULL
       OR TRIM(lv.student_code) = ''
       OR lv.on_leave_at IS NULL
       OR vs.student_code IS NULL
)

SELECT
    md5(source_domain || '|' || raw_record_id::text || '|' || error_reason) AS quarantine_id,
    source_domain,
    raw_record_id,
    raw_student_identifier,
    school_id,
    record_created_at,
    error_reason,
    now() AS quarantined_at
FROM flagged