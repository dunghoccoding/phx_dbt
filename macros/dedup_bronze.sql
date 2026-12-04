{% macro dedup_bronze(source_table_name, pk_col='id') -%}
(
    SELECT *
    FROM (
        SELECT
            src.*,
            ROW_NUMBER() OVER (
                PARTITION BY src.{{ pk_col }}
                ORDER BY COALESCE(src.updated_at, src.created_at) DESC NULLS LAST, src._ingested_at DESC
            ) AS _rn
        FROM {{ source('bronze', source_table_name) }} AS src
        WHERE src.deleted_at IS NULL
    ) AS deduped
    WHERE deduped._rn = 1
)
{%- endmacro %}