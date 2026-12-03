# Kiến trúc Flutter & Thiết kế Database (Local-first → Sẵn sàng nâng cấp Backend)

Tài liệu này quy định kiến trúc mã nguồn và lược đồ cơ sở dữ liệu sao cho phiên bản 1 chạy **100% offline trên Android**, nhưng khi nâng cấp lên **Backend + Database Server (REST API / PostgreSQL / Supabase)** thì **không phải viết lại UI hay nghiệp vụ**.

---

## 1. Kiến trúc Phân lớp (Feature-first + Repository Pattern)

```text
lib/
├── core/
│   ├── theme/          # Liquid Glass Theme Engine, BackgroundPresets, AccentColors
│   ├── database/       # Drift (SQLite) tables, DAOs, migrations
│   ├── utils/          # Format tiền VND, tính chu kỳ ngày, UUID v4 generator
│   └── widgets/        # GlassCard, GlassBottomBar, AppButton, StatusPill, GlassSheet
├── features/
│   ├── attendance/     # Domain (Entities, SalaryCalculator, IAttendanceRepo) -> Data (Local/Remote) -> UI
│   ├── cashflow/       # Domain (Transaction, BudgetSummary, ICashflowRepo) -> Data (Local/Remote) -> UI
│   ├── dashboard/      # Tổng hợp dữ liệu KPI kép từ Attendance + Cashflow
│   └── settings/       # Chu kỳ công/lương, 50/30/20, Đổi màu nền Liquid Glass, Backup/Restore
└── main.dart
```

### Nguyên tắc tách lớp để sau này lên Backend mượt mà
1. **UI & State (Riverpod)** chỉ gọi qua **Repository Interface** (ví dụ `AttendanceRepository`, `CashflowRepository`, `CycleRepository`), không bao giờ gọi trực tiếp câu lệnh SQLite.
2. **Domain Entities** thuần Dart, tách biệt khỏi Table của Drift và JSON của API.
3. Mọi bản ghi dùng **UUID v4** sinh ngay trên điện thoại làm khóa chính (`id`), không dùng `AUTO_INCREMENT integer` (tránh trùng ID khi đồng bộ nhiều thiết bị lên Server sau này).
4. Mọi bảng đều có sẵn các cột đồng bộ:
   - `created_at` (ISO-8601 UTC)
   - `updated_at` (ISO-8601 UTC)
   - `deleted_at` (nullable — xóa mềm để server biết bản ghi nào đã bị xóa khi sync)
   - `sync_status` (`pending` | `synced` | `conflict` — ở bản local mặc định `pending`)

---

## 2. Công nghệ Lưu trữ Local: `sqflite` (SQLite)

- **Vì sao chọn `sqflite` (SQLite thuần)?**
  - Truy vấn cộng tổng theo chu kỳ ngày (`BETWEEN start_date AND end_date`), lọc đa điều kiện (theo danh mục + tag `Đi làm` + loại giao dịch), và đảm bảo toàn vẹn khóa ngoại giữa **Chấm công → Chốt lương → Giao dịch Thu**.
  - Không phụ thuộc codegen (`build_runner`), build Android nhanh và ổn định.
  - Cấu trúc bảng SQL tương thích 1-1 với **PostgreSQL / Supabase** khi mở rộng thành Backend sau này.

---

## 3. Lược đồ Cơ sở Dữ liệu (6 Bảng cốt lõi)

### 3.1. `work_cycles` (Chu kỳ công & Cấu hình tài chính theo từng tháng)
*Lưu snapshot cấu hình cho từng tháng để khi bạn chuyển từ CTV (10 ngày = 3tr) sang Chính thức (22 ngày), dữ liệu các tháng cũ vẫn giữ nguyên số đúng.*

| Cột | Kiểu | Mô tả |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID v4 |
| `name` | `TEXT` | Vd: `"Tháng 12/2026"` |
| `start_date` | `DATETIME` | Ngày bắt đầu chu kỳ |
| `end_date` | `DATETIME` | Ngày kết thúc chu kỳ |
| `work_mode` | `TEXT` | `'collaborator'` \| `'official'` |
| `target_days` | `REAL` | Số ngày công chuẩn (`10.0` cho CTV, `22.0`–`26.0` cho chính thức) |
| `base_salary` | `INTEGER` | Lương chuẩn tháng (`3000000` VND) |
| `allowance` | `INTEGER` | Phụ cấp (mặc định `0`, dùng khi lên chính thức) |
| `excess_rule` | `TEXT` | `'unit_price'` (nhân đơn giá) \| `'fixed_cap'` (khoán trần) |
| `savings_rate` | `REAL` | Tỷ lệ trích tiết kiệm (mặc định `0.20`) |
| `is_salary_settled` | `INTEGER` | `0`/`1` — đã bấm "Chốt nhận lương" chưa |
| `settled_amount` | `INTEGER` | Số tiền công thực nhận khi chốt (nullable) |
| `created_at`, `updated_at`, `deleted_at`, `sync_status` | `TEXT/INT` | Cột đồng bộ chuẩn |

### 3.2. `attendance_logs` (Nhật ký chấm công đối soát vân tay)
| Cột | Kiểu | Mô tả |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID v4 |
| `cycle_id` | `TEXT FK` | Tham chiếu `work_cycles.id` |
| `work_date` | `TEXT` | Định dạng `YYYY-MM-DD` (unique trong `deleted_at IS NULL`) |
| `day_value` | `REAL` | `0.5` hoặc `1.0` |
| `session_type` | `TEXT` | `'full'` \| `'morning'` \| `'afternoon'` \| `'planned'` |
| `check_in_time` | `TEXT` | Giờ vào bấm vân tay (`HH:mm`, nullable) |
| `check_out_time` | `TEXT` | Giờ ra bấm vân tay (`HH:mm`, nullable) |
| `verify_status` | `TEXT` | `'planned'` \| `'pending_hr'` \| `'matched'` \| `'mismatch'` |
| `note` | `TEXT` | Ghi chú công việc hôm đó |
| `created_at`, `updated_at`, `deleted_at`, `sync_status` | `TEXT/INT` | Cột đồng bộ chuẩn |

### 3.3. `categories` (Danh mục Thu / Chi / Tiết kiệm)
| Cột | Kiểu | Mô tả |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID v4 |
| `name` | `TEXT` | Tên danh mục (Ăn uống, Đi lại, Mua sắm, Internet...) |
| `group_type` | `TEXT` | `'fixed'` \| `'daily_essential'` \| `'daily_flexible'` \| `'income'` \| `'savings'` |
| `icon_key` | `TEXT` | Mã icon ánh xạ sang IconData |
| `sort_order` | `INTEGER` | Thứ tự hiển thị |
| `is_system` | `INTEGER` | `1` nếu là danh mục mặc định |
| `created_at`, `updated_at`, `deleted_at`, `sync_status` | `TEXT/INT` | Cột đồng bộ chuẩn |

### 3.4. `recurring_fixed_templates` & `recurring_fixed_records` (Khoản cố định tháng)
- `recurring_fixed_templates`: `id`, `title`, `default_amount`, `category_id`, `due_day`, `is_active`, sync fields.
- `recurring_fixed_records`: `id`, `cycle_id`, `template_id`, `title`, `amount`, `is_paid`, `paid_transaction_id` (nullable), sync fields.

### 3.5. `transactions` (Sổ dòng tiền Thu – Chi – Tiết kiệm)
| Cột | Kiểu | Mô tả |
| --- | --- | --- |
| `id` | `TEXT PK` | UUID v4 |
| `cycle_id` | `TEXT FK` | Tham chiếu `work_cycles.id` |
| `category_id` | `TEXT FK` | Tham chiếu `categories.id` |
| `type` | `TEXT` | `'income'` \| `'expense'` \| `'savings_transfer'` |
| `amount` | `INTEGER` | Số tiền VND (số nguyên dương) |
| `title` | `TEXT` | Mua gì / Chi gì / Nguồn thu |
| `note` | `TEXT` | Ghi chú thêm (nullable) |
| `occurred_at` | `DATETIME` | Thời điểm phát sinh |
| `is_work_related` | `INTEGER` | `1` nếu gắn tag `Đi làm` (xăng xe, cơm trưa văn phòng...) |
| `source` | `TEXT` | `'manual'` \| `'salary_settlement'` \| `'fixed_bill'` |
| `created_at`, `updated_at`, `deleted_at`, `sync_status` | `TEXT/INT` | Cột đồng bộ chuẩn |

### 3.6. `app_settings` (Cấu hình Giao diện Màu nền & Hệ thống)
| Cột | Kiểu | Mô tả |
| --- | --- | --- |
| `id` | `TEXT PK` | `'default'` |
| `bg_preset_id` | `TEXT` | `'pastel_mist'`, `'mint_breeze'`, `'midnight_glass'`, `'custom'`... |
| `custom_bg_colors` | `TEXT` | JSON array các mã hex khi chọn nền tùy chỉnh |
| `accent_color_hex` | `TEXT` | Vd: `'#4F46E5'` |
| `glass_blur_sigma` | `REAL` | Độ mờ kính (mặc định `20.0`) |
| `glass_opacity` | `REAL` | Độ đục nền kính (mặc định `0.68`) |
| `default_work_mode` | `TEXT` | Mẫu mặc định cho chu kỳ mới (`'collaborator'` \| `'official'`) |
| `default_target_days` | `REAL` | `10.0` |
| `default_base_salary` | `INTEGER` | `3000000` |
| `default_cycle_start_day` | `INTEGER` | `1` (hoặc `25` tùy công ty) |
| `default_savings_rate` | `REAL` | `0.20` |
| `reminder_enabled` | `INTEGER` | Bật/tắt nhắc chấm công & đóng tiền cố định |
| `updated_at` | `TEXT` | Thời điểm cập nhật |

---

## 4. Lộ trình nâng cấp lên Backend + Database Server (Phase 2)

Khi bạn muốn đồng bộ nhiều thiết bị hoặc làm Backend riêng (Node.js/NestJS, Go, FastAPI hoặc Supabase):
1. **Authentication:** Thêm màn đăng nhập (JWT / OAuth) ở lớp `features/auth`, gán thêm `user_id` khi đẩy lên server.
2. **Remote DataSource:** Triển khai `RemoteAttendanceDataSource` & `RemoteCashflowDataSource` gọi API `GET /sync?since=<last_sync_at>` và `POST /sync` (batch upsert).
3. **Sync Engine:** Chạy nền khi có mạng:
   - Đẩy mọi bản ghi có `sync_status = 'pending'` lên server.
   - Kéo thay đổi từ server về theo `updated_at > last_sync_at` (Last-Write-Wins hoặc đánh dấu `conflict` nếu sửa cùng bản ghi).
4. **Không cần sửa UI:** Các màn hình Tổng quan, Chấm công, Dòng tiền, Cài đặt vẫn đọc trực tiếp từ Local SQLite nên tốc độ mở app luôn tức thì kể cả khi mất mạng.

---

## 5. Các thư viện Flutter đề xuất (Phiên bản 1 Local)

| Mục đích | Package đề xuất | Ghi chú |
| --- | --- | --- |
| State Management | `flutter_riverpod` | Gọn, dễ test, tách Repository sạch |
| Local Database | `sqflite` + `path` | SQLite chuẩn, hỗ trợ migration & khóa ngoại tốt |
| UUID | `uuid` | Sinh UUID v4 offline-safe |
| Định dạng ngày/số | `intl` | Format ngày tiếng Việt & số VND |
| Icon | `lucide_icons_flutter` (hoặc `lucide_icons`) | Đồng nhất bộ icon đã duyệt ở wireframe |
| Color Picker | `flex_color_picker` (hoặc picker gọn tự dựng) | Cho tính năng tự đổi màu nền/màu nhấn |
| Thông báo local | `flutter_local_notifications` | Nhắc bấm vân tay & hạn đóng khoản cố định |
| Export/Share | `share_plus` | Xuất file JSON backup & CSV đối soát |
