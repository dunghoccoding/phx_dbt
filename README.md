# K-12 Student Attendance & Safety — dbt Transformation Layer (`dbt_k12`)

Dự án **dbt Core (`dbt-postgres`)** đảm nhận toàn bộ tầng xử lý **Quarantine -> Silver -> Gold (Kimball Star Schema)** trong hệ thống Data Pipeline giám sát chuyên cần và an toàn học sinh phổ thông (K-12).

---

## 1. Bối cảnh dự án tổng thể

Trong vận hành trường học K-12, dữ liệu điểm danh nằm phân tán ở nhiều phân hệ OLTP độc lập:
1. **Xe buýt đưa đón (`bus`)**: Ghi nhận học sinh lên/xuống xe buýt.
2. **Cổng trường (`gate`)**: Lượt quẹt thẻ/nhận diện ra vào cổng theo ca.
3. **Điểm danh chủ nhiệm (`homeroom`)**: Giáo viên chủ nhiệm điểm danh đầu buổi.
4. **Điểm danh tiết học (`lesson`)**: Giáo viên bộ môn điểm danh từng tiết học.
5. **Đơn xin nghỉ phép (`on_leave`)**: Đơn xin nghỉ có phép từ phụ huynh.

Pipeline hợp nhất các nguồn này về cùng một **Grain (`1 học sinh x 1 ngày học`)** để theo dõi chuyên cần và tự động cảnh báo các rủi ro an toàn (ví dụ: *đã lên xe buýt hoặc đã qua cổng trường nhưng không có mặt tại lớp*).

### Kiến trúc toàn hệ thống (Medallion Architecture)

```mermaid
flowchart LR
    Src["Source PostgreSQL (21 bảng OLTP)"] -->|"Python psycopg (Idempotent Window)"| Bronze["Schema bronze"]
    subgraph dbt["dbt_k12 (Repository này)"]
        Quarantine["Schema quarantine (Bản ghi lỗi / mồ côi)"]
        Silver["Schema silver (Khử trùng, Chuẩn hóa & HMAC-SHA256 PII)"]
        Gold["Schema gold (Kimball Star Schema: 4 Dims + 3 Facts)"]
    end
    Bronze --> Quarantine
    Bronze --> Silver
    Silver -->|"dbt build (WAP Tests)"| Gold
    Gold -->|"Read-only (metabase_ro)"| BI["Metabase Dashboard"]
    Dagster["Dagster Orchestrator (06:00 ICT)"] -.->|"Điều phối tự động"| Bronze
    Dagster -.->|"dbt seed / run / test / build"| dbt
```

---

## 2. Điểm nhấn thiết kế trong `dbt_k12`

- **Khử trùng tầng Bronze nhất quán (`macros/dedup_bronze.sql`)**: Chuẩn hóa logic khử bản ghi trùng lặp từ `21` bảng nguồn ở schema `bronze` trước khi đưa vào biến đổi.
- **Không âm thầm làm rơi dữ liệu bẩn (`Quarantine Pattern`)**:
  - Model `quarantine_attendance_records` gom toàn bộ bản ghi thiếu định danh (`MISSING_STUDENT_CODE`) hoặc không khớp danh mục học sinh hợp lệ (`ORPHAN_STUDENT_CODE`, `ORPHAN_STUDENT_ID`) kèm `source_domain` và `error_reason` để phục vụ đối soát dữ liệu nguồn.
- **Ẩn danh hóa PII có muối (`macros/hash_pii.sql`)**:
  - Mã hóa một chiều trường thông tin nhạy cảm bằng `HMAC-SHA256` (`pgcrypto`) kết hợp biến môi trường `PII_HASH_SALT`, đảm bảo khả năng `JOIN` xác định mà không lưu dữ liệu định danh thô ở `silver` / `gold`.
- **Chuẩn hóa ngày học theo múi giờ Việt Nam (`macros/vn_school_date.sql`)**:
  - Quy đổi toàn bộ mốc thời gian sự kiện UTC về ngày học thực tế theo múi giờ `Asia/Ho_Chi_Minh`.
- **Write-Audit-Publish (WAP) & Kiểm định chất lượng dữ liệu**:
  - Kiểm tra khóa chính (`unique`, `not_null`), toàn vẹn tham chiếu (`relationships`), tập giá trị hợp lệ (`accepted_values`) và 2 bài kiểm thử nghiệp vụ chuyên biệt (`tests/`).

---

## 3. Danh mục Models & Lineage

### Tầng Quarantine (`schema: quarantine`)
| Model | Mô tả |
| :--- | :--- |
| `quarantine_attendance_records` | Cách ly các bản ghi điểm danh lỗi/mồ côi từ 4 luồng `homeroom`, `bus`, `gate`, `leave` kèm mã lỗi. |

### Tầng Silver (`schema: silver`)
| Model / Seed | Mô tả |
| :--- | :--- |
| `seed_attendance_status_codes` | Từ điển ánh xạ mã trạng thái điểm danh (`homeroom` & `lesson`) sang các cờ logic chuẩn. |
| `stg_school`, `stg_classroom` | Chuẩn hóa danh mục trường học, khối lớp, lớp học và năm học. |
| `int_student_bridge` | Bảng cầu nối ánh xạ `1-1` giữa `student_id`, `student_code` và khóa thay thế `student_key`. |
| `int_student_daily_bus` | Tổng hợp trạng thái đi xe buýt trong ngày của từng học sinh. |
| `int_student_daily_gate` | Tổng hợp giờ check-in sớm nhất / check-out muộn nhất tại cổng trường trong ngày. |
| `int_student_daily_homeroom` | Trạng thái điểm danh lớp chủ nhiệm theo ngày của từng học sinh. |
| `int_student_daily_leave` | Trạng thái và hiệu lực đơn xin nghỉ phép theo ngày học. |
| `int_lesson_sessions_valid` | Làm sạch phiên điểm danh từng tiết học bộ môn hợp lệ. |

### Tầng Gold — Kimball Star Schema (`schema: gold`)
| Model | Loại | Grain & Ý nghĩa nghiệp vụ |
| :--- | :--- | :--- |
| `dim_date` | Dimension | 1 dòng / 1 ngày lịch học. |
| `dim_school` | Dimension | 1 dòng / 1 trường học (`school_key`). |
| `dim_classroom` | Dimension | 1 dòng / 1 lớp học (`classroom_key`). |
| `dim_student` | Dimension | 1 dòng / 1 học sinh (`student_key`, đã ẩn danh PII). |
| `fct_daily_student_attendance` | Fact | **1 học sinh x 1 ngày học** — hợp nhất 4 điểm chạm (`bus`, `gate`, `homeroom`, `lesson`) & `leave`. |
| `fct_lesson_attendance_summary` | Fact | **1 tiết học x 1 lớp** — tổng hợp sĩ số có mặt, vắng có phép/không phép và tỷ lệ chuyên cần. |
| `fct_attendance_anomalies` | Fact | Ghi nhận & phân loại **4 kịch bản cảnh báo an toàn học sinh** theo mức độ `CRITICAL` / `HIGH` / `MEDIUM`. |

#### 4 Mã cảnh báo trong `fct_attendance_anomalies`
- `BUS_BOARDED_CLASS_ABSENT` (`CRITICAL`): Đã lên xe buýt nhưng vắng mặt tại lớp chủ nhiệm.
- `GATE_CHECKIN_CLASS_ABSENT` (`CRITICAL`): Đã check-in cổng trường nhưng vắng mặt tại lớp chủ nhiệm.
- `HOMEROOM_PRESENT_LESSON_ABSENT` (`HIGH`): Có mặt giờ chủ nhiệm nhưng vắng tiết học bộ môn không phép.
- `UNEXCUSED_CLASS_ABSENCE` (`MEDIUM`): Vắng mặt tại lớp không có đơn xin nghỉ hợp lệ.

---

## 4. Cấu trúc thư mục

```text
.
├── dbt_project.yml
├── profiles.yml
├── macros/
│   ├── dedup_bronze.sql
│   ├── generate_schema_name.sql
│   ├── hash_pii.sql
│   └── vn_school_date.sql
├── seeds/
│   └── seed_attendance_status_codes.csv
├── models/
│   ├── sources.yml                                     # 21 bảng nguồn tại schema bronze
│   ├── quarantine/
│   │   └── quarantine_attendance_records.sql
│   ├── silver/
│   │   ├── silver.schema.yml
│   │   ├── stg_school.sql
│   │   ├── stg_classroom.sql
│   │   ├── int_student_bridge.sql
│   │   ├── int_student_daily_bus.sql
│   │   ├── int_student_daily_gate.sql
│   │   ├── int_student_daily_homeroom.sql
│   │   ├── int_student_daily_leave.sql
│   │   └── int_lesson_sessions_valid.sql
│   └── gold/
│       ├── schema.yml
│       ├── dim_date.sql
│       ├── dim_school.sql
│       ├── dim_classroom.sql
│       ├── dim_student.sql
│       ├── fct_daily_student_attendance.sql
│       ├── fct_lesson_attendance_summary.sql
│       └── fct_attendance_anomalies.sql
└── tests/
    ├── assert_no_untaken_lessons_in_summary.sql        # Đảm bảo tiết chưa điểm danh không lọt vào bảng tổng hợp
    └── assert_valid_attendance_rate_bounds.sql         # Đảm bảo tỷ lệ chuyên cần luôn nằm trong đoạn [0, 1]
```

---

## 5. Cấu hình & Cách chạy

### Yêu cầu trước khi chạy
1. PostgreSQL 15+ đã bật extension `pgcrypto` (`CREATE EXTENSION IF NOT EXISTS pgcrypto;`) và đã có dữ liệu tại schema `bronze`.
2. Thiết lập đầy đủ các biến môi trường (không lưu mật khẩu trực tiếp trong `profiles.yml`):

```powershell
$env:WAREHOUSE_DB_HOST = "localhost"
$env:WAREHOUSE_DB_PORT = "5436"
$env:WAREHOUSE_DB_NAME = "k12_warehouse"
$env:WAREHOUSE_DB_USER = "warehouse_admin"
$env:WAREHOUSE_DB_PASSWORD = "<your_password>"
$env:PII_HASH_SALT = "<your_64_char_random_salt>"
```

### Các lệnh thực thi dbt
```powershell
# Kiểm tra kết nối tới Data Warehouse
dbt debug --profiles-dir .

# 1. Nạp bảng từ điển trạng thái điểm danh
dbt seed --profiles-dir .

# 2. Chạy tầng Quarantine & Silver kèm kiểm thử chất lượng
dbt run --select quarantine silver --profiles-dir .
dbt test --select silver --profiles-dir .

# 3. Xây dựng tầng Gold và chạy toàn bộ bài kiểm định WAP
dbt build --select gold --profiles-dir .
```
