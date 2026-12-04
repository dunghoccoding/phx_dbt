{% macro vn_school_date(ts_expr) -%}
    (({{ ts_expr }}) AT TIME ZONE 'Asia/Ho_Chi_Minh')::date
{%- endmacro %}