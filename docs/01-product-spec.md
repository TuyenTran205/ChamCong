# Tài liệu Đặc tả Sản phẩm — App Chấm Công & Dòng Tiền Cá Nhân

**Phạm vi:** Ứng dụng di động Android xây dựng bằng **Flutter** (chạy offline-first trên máy, sẵn sàng nâng cấp lên Backend + Database).  
**Phương án giao diện đã chốt:** **Phương án A (KPI kép + Lối tắt ngón cái + Thanh điều hướng dưới 4 mục)** theo phong cách **Liquid Glass** (tùy biến màu nền trong Cài đặt).

---

## 1. Mục tiêu & Đối tượng sử dụng

1. **Hiện tại (Chế độ CTV):**
   - Người dùng là cộng tác viên đi làm **10 ngày/tháng** (~2,5 ngày/tuần), mức lương chuẩn **3.000.000 đ/tháng** (tương đương **300.000 đ/ngày công**).
   - Công ty đã có máy chấm công vân tay; app đóng vai trò **sổ tay đối soát cá nhân** (ghi lại ngày đi làm `1.0` hoặc `0.5` sáng/chiều, giờ vào/ra thực tế, trạng thái khớp bảng công HR).
   - Kết hợp **quản lý dòng tiền hàng tháng**: ghi món vừa mua, theo dõi khoản cố định hàng tháng, kiểm soát chi tiêu hàng ngày và trích quỹ tiết kiệm.
2. **Mở rộng tương lai (Chế độ Nhân viên chính thức & Tùy biến chu kỳ):**
   - Trong phần **Cài đặt**, người dùng có thể đổi số ngày công mục tiêu, mức lương chuẩn theo từng tháng, hoặc chuyển sang chế độ **Nhân viên chính thức** (công chuẩn 22–26 ngày, lương cứng + phụ cấp, OT).
   - Kiến trúc lưu dữ liệu theo **từng chu kỳ (`work_cycles`)** giúp thay đổi cấu hình tháng mới mà không làm sai số liệu lịch sử các tháng trước.

---

## 2. Nghiệp vụ Chấm công & Đối soát

### 2.1. Các loại bản ghi công
| Loại ca (`session_type`) | Giá trị công (`day_value`) | Ý nghĩa |
| --- | --- | --- |
| `full` (Cả ngày) | `1.0` | Đi làm trọn ngày |
| `morning` (Nửa ngày sáng) | `0.5` | Đi làm buổi sáng |
| `afternoon` (Nửa ngày chiều) | `0.5` | Đi làm buổi chiều |
| `planned` (Dự kiến) | `0.5` hoặc `1.0` | Đánh dấu lịch dự kiến đi làm, **chưa cộng** vào công thực tế |

### 2.2. Trạng thái đối soát với máy vân tay (`verify_status`)
- `planned`: Lịch dự kiến, chưa đi làm.
- `pending_hr`: Đã bấm vân tay và tự ghi trên app, chờ đối soát cuối tháng.
- `matched`: Đã khớp với bảng công HR công ty gửi.
- `mismatch`: Phát hiện lệch (quên bấm vân tay ra / HR tính thiếu), kèm ghi chú để khiếu nại.

### 2.3. Công thức tính lương công theo chế độ
1. **Chế độ CTV (`collaborator`):**
   - `Đơn giá 1 ngày công` = `base_salary / target_days` (mặc định: `3.000.000 / 10 = 300.000 đ`).
   - `Công đã thực hiện` = Tổng `day_value` của các ngày khác `planned`.
   - `Lương tạm tính`:
     - Nếu quy tắc là `by_unit_price` (nhân đơn giá): `Công đã thực hiện × Đơn giá`.
     - Nếu quy tắc là `fixed_cap` (khoán cứng đủ 10 ngày = 3tr, dư không tính thêm, thiếu trừ theo đơn giá): `min(Công đã thực hiện, target_days) × Đơn giá`.
2. **Chế độ Nhân viên chính thức (`official` — mở rộng):**
   - `Lương ngày` = `(base_salary + allowance) / target_days` (vd: `target_days = 22` hoặc `26`).
   - Hỗ trợ cộng `OT giờ` (theo hệ số `1.5x` / `2.0x` nếu bật) hoặc trừ ngày nghỉ không lương.

---

## 3. Nghiệp vụ Tài chính Cá nhân (Quản lý Dòng tiền)

Áp dụng nguyên tắc **Trả cho mình trước (Pay Yourself First)** kết hợp khung **50 / 30 / 20** (tùy biến tỷ lệ trong Cài đặt).

### 3.1. Bốn nhóm dòng tiền
1. **Tổng Thu (`income`):**
   - **Lương công chính:** Lấy từ số tạm tính (khi đang trong tháng) hoặc số thực nhận khi bấm **"Chốt nhận lương"** (tạo giao dịch thu thật gắn với chu kỳ công).
   - **Thu nhập phụ:** Bán đồ cũ, thưởng, freelance, hoàn tiền...
2. **Quỹ Tiết kiệm (`savings_transfer`) — Mặc định `20%` Tổng Thu:**
   - Trích ngay mục tiêu tiết kiệm khi bắt đầu chu kỳ (ở mốc 3.000.000 đ là **600.000 đ/tháng**).
   - Giao dịch "Trích quỹ tiết kiệm" được tách riêng khỏi "Chi tiêu" để người dùng thấy rõ số tiền đã để dành được, không bị tính nhầm là tiền đã tiêu mất.
3. **Khoản Cố định hàng tháng (`fixed`):**
   - Danh sách các khoản lặp lại mỗi tháng: Tiền nhà/trọ (hoặc phụ gia đình), Điện, Nước, Internet Wi-Fi, Cước điện thoại/4G, Gửi xe tháng, Gói dịch vụ/Trả góp.
   - Mỗi chu kỳ mới tự sinh danh sách chờ đóng; người dùng chỉ cần **tick đã đóng** → tự tạo giao dịch Chi tương ứng.
4. **Chi tiêu hàng ngày (`daily`):**
   - **Thiết yếu hàng ngày (`daily_essential`):** Ăn uống (sáng/trưa/tối), Đi lại / Xăng xe *(hỗ trợ gắn tag `Đi làm` để thống kê chi phí gắn với ngày lên công ty)*, Nhu yếu phẩm / Sức khỏe.
   - **Linh hoạt / Mong muốn (`daily_flexible`):** Cà phê / Trà sữa, Mua sắm cá nhân (quần áo, phụ kiện, đồ công nghệ), Giải trí / Gặp gỡ bạn bè, Phát sinh đột xuất.

### 3.2. Công thức ngân sách hiển thị thời gian thực
- `Tổng Thu dự kiến / thực tế` = `Lương công (thực nhận hoặc tạm tính)` + `Thu nhập phụ`.
- `Tiết kiệm mục tiêu` = `Tổng Thu × savings_rate` (mặc định `20%`).
- `Ngân sách Chi tiêu tháng` = `Tổng Thu − Tiết kiệm mục tiêu`.
- `Hạn mức Chi tiêu hàng ngày` = `Ngân sách Chi tiêu tháng − Tổng Khoản Cố định dự kiến`.
- `Còn lại cho Chi tiêu hàng ngày` = `Hạn mức Chi tiêu hàng ngày − Đã chi hàng ngày`.
- `Gợi ý chi tối đa / ngày còn lại` = `max(0, Còn lại cho Chi tiêu hàng ngày) ÷ Số ngày còn lại trong chu kỳ`.
- `Chi phí ròng đi làm (tùy chọn)` = Tổng các khoản chi có gắn tag `Đi làm` trong chu kỳ.

---

## 4. Đặc tả 4 Màn hình (Theo Phương án A đã chốt)

### Màn 1: Tổng quan (`Overview`)
- **Header:** Tên màn hình + nhãn chu kỳ hiện tại (`Chu kỳ 01–31/12`).
- **Khối KPI kép:**
  - *Thẻ trái (Công):* Tiến độ `7,5 / 10 ngày`, % hoàn thành, thanh tiến độ, số ngày còn thiếu và lương tạm tính.
  - *Thẻ phải (Dòng tiền):* Con số nổi bật **Còn được tiêu / ngày** (`42.500 đ/ngày`) + badge trạng thái (`An toàn` / `Cảnh báo` / `Vượt mức`), kèm 3 chỉ số `Thu tháng`, `Đã chi`, `Để dành`.
  - *2 nút thao tác nhanh (1 chạm trong tầm ngón cái):* **Chấm công** (nút chính) và **+ Ghi thu / chi** (nút viền).
- **Khối 3 hũ dòng tiền:** Tiến độ thực tế / hạn mức của `Khoản cố định tháng`, `Chi tiêu hàng ngày`, `Quỹ tiết kiệm (20%)`.
- **Khối Mua gì & chi gì gần đây:** 3–5 giao dịch mới nhất, chạm vào để sửa/xem chi tiết, có link `Tất cả` sang tab Dòng tiền.

### Màn 2: Chấm công (`Attendance`)
- **Thẻ tóm tắt chu kỳ:** Công hiện tại / Mục tiêu (`7,5 / 10 ngày`), nút phụ **Chốt nhận lương** và nút xuất báo cáo đối soát (CSV/Text copy gửi HR).
- **Lịch tháng 6 hàng cố định:** Phân biệt trực quan `1.0 ngày` (tô đặc), `0.5 ngày` (nền nhạt màu nhấn), `Dự kiến` (viền đứt), `Hôm nay` (viền focus + chấm trạng thái).
- **Panel chi tiết ngày đang chọn:** Chọn nhanh `0.5 Sáng` / `0.5 Chiều` / `1.0 Cả ngày` / `Dự kiến`, lưu giờ vào/ra bấm vân tay, ghi chú công việc và nút đổi trạng thái `Đã khớp HR`.

### Màn 3: Dòng tiền (`Cashflow`)
- **Thẻ tổng hợp 3 chỉ số:** `Tổng Thu`, `Tổng Chi`, `Còn lại / Để dành`.
- **Thanh lọc chip ngang + nút `+ Thêm thu / chi`:** Lọc theo `Tất cả`, `Cố định tháng`, `Chi hàng ngày`, `Tag: Đi làm`, `Tiết kiệm` + chuyển xem biểu đồ phân loại danh mục.
- **Khối Khoản cố định tháng:** Danh sách checkbox tick đã đóng theo chu kỳ hiện tại.
- **Sổ thu – chi tháng:** Gom nhóm theo ngày, hiển thị rõ tên món đã mua, danh mục, giờ, tag `Đi làm` (nếu có) và số tiền.

### Màn 4: Cài đặt (`Settings`)
1. **Định mức Công & Lương tháng:**
   - Chọn chế độ: `CTV (Theo công)` hoặc `Chính thức`.
   - Nhập `Số ngày công mục tiêu`, `Mức lương chuẩn tháng`, `Ngày bắt đầu chu kỳ` (mùng 1 hoặc ngày chốt lương tùy công ty), `Quy tắc tính dư/thiếu công`.
   - Áp dụng cho **chu kỳ hiện tại** hoặc **từ chu kỳ tiếp theo**.
2. **Phân bổ Tài chính & Khoản cố định:**
   - Chỉnh `% Trích tiết kiệm mặc định` (mặc định `20%`), quản lý danh mục và quản lý mẫu `Khoản cố định lặp lại hàng tháng`.
3. **Giao diện Liquid Glass & Màu nền (Yêu cầu bổ sung):**
   - Chọn **Bảng màu nền (Background Preset)**: nhiều bộ nền gradient pastel sáng và kính tối để thay đổi tùy sở thích.
   - Tùy chọn **Tự phối màu nền (Custom Gradient Picker)** và chọn **Màu nhấn (Accent Color)** + chỉnh độ mờ kính (`Glass Intensity`).
4. **Nhắc nhở, Bảo mật & Dữ liệu:**
   - Nhắc giờ bấm vân tay vào/ra theo lịch dự kiến; cảnh báo cuối tháng nếu thiếu công.
   - Khóa app bằng PIN / Sinh trắc học thiết bị.
   - Xuất / Nhập file Backup (`JSON`), Xuất bảng kê đối soát (`CSV`).
