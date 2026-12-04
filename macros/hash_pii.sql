{% macro hash_pii(col_expr) -%}
    CASE
        WHEN {{ col_expr }} IS NULL OR TRIM({{ col_expr }}::text) = '' THEN NULL
        ELSE encode(
            hmac(
                TRIM({{ col_expr }}::text)::bytea,
                '{{ env_var("PII_HASH_SALT") }}'::bytea,
                'sha256'
            ),
            'hex'
        )
    END
{%- endmacro %}