# Thiết kế UI/UX — Liquid Glass & Hợp đồng Nguyên tố (Flutter)

Tài liệu này khóa chuẩn giao diện cho toàn bộ 4 màn hình dựa trên **Phương án A** và phong cách **Liquid Glass**, đảm bảo tính đồng nhất, dễ đọc con số tài chính và tối ưu hiệu năng trên Android.

---

## 1. Kiến trúc Chủ đề & Đổi màu nền trong Cài đặt

Để người dùng thay đổi được **các màu nền** ngay trong màn Cài đặt mà không làm vỡ độ tương phản chữ, hệ thống tách làm 3 lớp token độc lập:

### 1.1. Các Preset Màu nền (`BackgroundPreset`)
| ID | Tên hiển thị | Chế độ | Dải màu nền (Mesh / Gradient) | Phù hợp khi |
| --- | --- | --- | --- | --- |
| `pastel_mist` | **Sương Mai Pastel** *(Mặc định)* | Light | `#EEF2FF` → `#E0F2FE` → `#F3E8FF` | Dùng ban ngày, số liệu sáng rõ |
| `mint_breeze` | **Bạc Hà Mát** | Light | `#ECFDF5` → `#E0F2FE` → `#F0FDFA` | Dịu mắt, cảm giác tài chính xanh |
| `warm_peach` | **Hoàng Hôn Ấm** | Light | `#FFF7ED` → `#FFE4E6` → `#FEF3C7` | Ấm áp, thân thiện |
| `lavender_sky` | **Oải Hương Nhẹ** | Light | `#F5F3FF` → `#FCE7F3` → `#E0E7FF` | Mềm mại, hiện đại |
| `midnight_glass` | **Đêm Navy Kính** | Dark | `#090D1F` → `#111834` → `#1E1B4B` | Dùng ban đêm, dịu mắt |
| `obsidian_emerald` | **Ngọc Lục Bảo Tối** | Dark | `#071314` → `#0C1F21` → `#111827` | Nền tối sang trọng |
| `custom` | **Tự chọn màu nền** | Light/Dark | 2–3 điểm màu do người dùng chọn từ Color Picker | Cá nhân hóa hoàn toàn |

### 1.2. Màu nhấn (`AccentColor`)
Cho phép chọn 1 màu nhấn duy nhất toàn app (mặc định **Chàm `#4F46E5`**), gợi ý sẵn: Chàm (`#4F46E5`), Xanh Ngọc (`#0D9488`), Cam (`#EA580C`), Tím (`#7C3AED`), Xanh Dương (`#2563EB`), hoặc chọn mã màu bất kỳ.
*Lưu ý:* Khi chọn nền Dark (`midnight_glass`, `obsidian_emerald`), token màu nhấn tự động nâng độ sáng lên ~2 bậc (ví dụ `#818CF8` cho Chàm, `#2DD4BF` cho Ngọc) để chữ/thanh tiến độ giữ tương phản ≥ 4.5:1.

### 1.3. Thông số vật liệu Liquid Glass
- **Nền Light Glass Card:** `Colors.white.withOpacity(0.68)`, viền `Colors.white.withOpacity(0.78)` dày `1.0px`, vệt sáng mép trên `Colors.white.withOpacity(0.85)`, bo góc `16px–20px`.
- **Nền Dark Glass Card:** `Color(0xFF14192D).withOpacity(0.62)`, viền `Colors.white.withOpacity(0.14)` dày `1.0px`, vệt sáng mép trên `Colors.white.withOpacity(0.18)`.
- **Độ mờ (`BackdropFilter`):** `sigmaX: 20, sigmaY: 20` cho card nổi & modal; `sigmaX: 24, sigmaY: 24` cho thanh điều hướng dưới (Bottom Nav Bar).
- **Quy tắc tối ưu GPU Android (Quan trọng):**
  - Chỉ gắn `BackdropFilter` cho **khung card lớn**, **header**, **bottom bar**, và **bottom sheet/modal**.
  - **Không** đặt `BackdropFilter` cho từng dòng bên trong danh sách giao dịch cuộn dài (`ListView.builder`) để tránh giật khung hình trên máy Android tầm trung. Các dòng bên trong dùng nền bán trong suốt phẳng kết hợp đường chia mảnh.

---

## 2. Hợp đồng Nguyên tố (`D1`)

Mọi màn hình dùng chung đúng 7 nguyên tố sau, không tạo biến thể lẻ tẻ:

1. **Nút (`AppButton`):**
   - `primary`: Nền `--primary`, chữ `--primary-foreground`, cao tối thiểu `44px`, bo `12px` — **tối đa 1 nút `primary` trên mỗi màn hình**.
   - `outline`: Nền kính `surface/80`, viền `--border-strong`, chữ `--foreground`, cao `44px`.
   - `secondary`: Nền phụ `--secondary`, không viền (dùng cho nút `Huỷ` trong modal).
   - `ghost` / `danger`: Trong suốt hoặc nền `rose/10` + chữ `rose-700` cho thao tác xóa.
2. **Badge trạng thái (`StatusPill`):** Bo tròn hoàn toàn (`999px`), padding `10px × 3px`, chữ `12px Medium`.
3. **Ô nhập (`AppInput` & `AppSelectTrigger`):** Cao `44px`, bo `12px`, viền `--border-strong`, focus chuyển viền `--primary` + quầng mờ `2px`. Không dùng select/date picker thô mặc định của hệ thống nếu lệch phong cách — dùng Bottom Sheet kính đồng bộ.
4. **Card (`GlassCard`):** Bo `16px`–`20px`, padding `16px`, khoảng cách giữa các card `12px`–`16px`.
5. **Dòng danh sách (`TransactionRow` / `AttendanceRow`):** Cao tối thiểu `56px`, tối đa 2 dòng text (Tiêu đề 1 dòng cắt gọn + Dòng phụ `Danh mục · Giờ`), số tiền căn phải `tabular-nums`.
6. **Bottom Sheet / Modal (`GlassSheet`):** Bo góc trên `24px`, có thanh kéo nhỏ phía trên, nút hành động cố định ở đáy.
7. **Trạng thái Rỗng / Lỗi (`StateView`):**
   - Rỗng trong widget: 1 dòng chữ mờ căn giữa.
   - Rỗng cả màn: 1 câu giải thích ngắn + 1 nút `primary` bắt đầu thao tác đầu tiên.
   - Lỗi: Tiêu đề lỗi + lý do cụ thể + nút viền `Thử lại`.

---

## 3. Bảng Ánh xạ Trạng thái Duy nhất (`D2`)

| Ngữ cảnh | Nhãn | Tông màu (Light / Dark) | Icon |
| --- | --- | --- | --- |
| Đã khớp HR / Đủ tiết kiệm / An toàn | Thành công | Emerald (`#007A55` / `#34D399`) | `check-circle-2` |
| Chờ đối soát / Sắp chạm ngân sách (≥80%) | Cần chú ý | Amber (`#B45309` / `#FBBF24`) | `alert-circle` |
| Vượt ngân sách / Lệch bảng công | Lỗi / Cảnh báo | Red (`#DC2626` / `#F87171`) | `x-circle` |
| Lịch dự kiến / Chưa đóng | Trung lập | Neutral (`#52525B` / `#9CA3AF`) | `clock` |

---

## 4. Quy chuẩn Chữ & Số liệu

- **Font duy nhất:** `Inter` (nạp asset cục bộ trong `assets/fonts/` để chạy offline, kiểm tra chuẩn dấu tiếng Việt).
- **Số liệu tiền & công:** Luôn bật `fontFeatures: [FontFeature.tabularFigures()]` để các cột số thẳng hàng, không giật khi thay đổi giá trị.
- **Định dạng tiền VND:** Dùng dấu chấm phân cách hàng nghìn và chữ `đ` thường có khoảng trắng (ví dụ `3.000.000 đ`, `42.500 đ/ngày`), không dùng ký hiệu `₫`.
