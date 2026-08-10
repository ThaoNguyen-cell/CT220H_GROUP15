# 📋 BẢNG MA TRẬN KỊCH BẢN KIỂM THỬ (TEST CASES)
## Nghiệp Vụ Gom Đơn & Tạo Phòng (2 Giai Đoạn)

---

### 🔹 NHÓM 1: Giai Đoạn 1 (10h00 Hôm Nay ➔ 09h30 Hôm Sau — Bán Kính 500m)

| Mã TC | Tên Kịch Bản | Điều Kiện Đầu Vào | Kết Quả Kỳ Vọng (Expected Result) |
| :--- | :--- | :--- | :--- |
| **TC1.1** | Đạt chuẩn tự chốt ở Giai đoạn 1 | Phòng tại Hub A, Quán X có **6 đến 9 người đặt** trước 09h30. | Đến 09h30, phòng **tự động chốt THÀNH CÔNG**, không cần gộp với Hub khác. |
| **TC1.2** | Đạt tối đa sức chứa (Full Room) | Phòng tại Hub A, Quán X đạt **đủ 10 người đặt** trước 09h30. | Phòng tự động **khóa nhận đơn mới**, báo trạng thái "Phòng đã đầy", tự động chốt thành công. |
| **TC1.3** | Thiếu người ở Giai đoạn 1 | Phòng tại Hub A, Quán X chỉ có **1 đến 5 người đặt** trước 09h30. | Đến 09h30, phòng giữ trạng thái `Pending` (Đang gom), được đẩy sang **Giai đoạn 2** để gộp. |

---

### 🔹 NHÓM 2: Giai Đoạn 2 (09h30 ➔ 10h00 — Nới Bán Kính 1000m & Gộp Phòng Động)

| Mã TC | Tên Kịch Bản | Điều Kiện Đầu Vào | Kết Quả Kỳ Vọng (Expected Result) |
| :--- | :--- | :--- | :--- |
| **TC2.1** | Gộp 2 phòng thành công (Đủ điều kiện) | • Phòng A (Hub 1): 3 đơn.<br>• Phòng B (Hub 2): 4 đơn.<br>• Cùng Quán X, Khoảng cách Hub 1 & 2 $\le$ 1000m (vd: 700m). | Hệ thống gộp Phòng B vào Phòng A $\rightarrow$ Tổng = **7 đơn** ($\ge$ 6 và $\le$ 10) $\rightarrow$ **Gộp THÀNH CÔNG**, phòng chốt thành công. |
| **TC2.2** | Gộp nhiều phòng liên hoàn (Multi-merge) | • Phòng A (Hub 1): 2 đơn.<br>• Phòng B (Hub 2): 2 đơn.<br>• Phòng C (Hub 3): 3 đơn.<br>• Cùng Quán X, khoảng cách các Hub $\le$ 1000m. | Gộp cả 3 phòng vào A $\rightarrow$ Tổng = **7 đơn** ($\ge$ 6 và $\le$ 10) $\rightarrow$ **Gộp THÀNH CÔNG**. |
| **TC2.3** | Không gộp do **Vượt sức chứa (> 10 đơn)** | • Phòng A: 7 đơn.<br>• Phòng B: 5 đơn.<br>• Cùng Quán X, khoảng cách = 400m. | Tổng = 12 đơn (> 10) $\rightarrow$ **KHÔNG GỘP B vào A** (Hệ thống giữ nguyên A và tìm phòng khác phù hợp hơn). |
| **TC2.4** | Không gộp do **Khoảng cách quá xa (> 1000m)** | • Phòng A (Hub 1): 3 đơn.<br>• Phòng B (Hub 4): 3 đơn.<br>• Cùng Quán X, Khoảng cách Hub 1 & 4 = 1.5km. | Khoảng cách > 1000m $\rightarrow$ **KHÔNG GỘP**, 2 phòng đứng độc lập. |
| **TC2.5** | Không gộp do **Khác Quán ăn** | • Phòng A (Hub 1): Cơm tấm Ba Cường (3 đơn).<br>• Phòng B (Hub 2): Bún bò Huế Chị Ba (3 đơn).<br>• Khoảng cách 2 Hub = 300m. | Khác mã quán $\rightarrow$ **KHÔNG GỘP**, phòng nào ở nguyên phòng đó. |

---

### 🔹 NHÓM 3: Mốc 10h00 (Phân Loại Đơn Lẻ / Orphan Rooms Theo Lựa Chọn Người Dùng)

| Mã TC | Tên Kịch Bản | Điều Kiện Đầu Vào | Kết Quả Kỳ Vọng (Expected Result) |
| :--- | :--- | :--- | :--- |
| **TC3.1** | Phòng không đủ người — Khách chọn **"Chắc chắn ăn"** | Đến 10h00, Phòng A chỉ có 3 đơn, không gộp được thêm. Khách Hàng A chọn cài đặt **"Chắc chắn ăn"**. | Đơn hàng của Khách A **VẪN ĐƯỢC GIỮ & CHỐT GIAO**. Khách nhận món đúng giờ (chấp nhận chia phí ship theo số người thực tế). |
| **TC3.2** | Phòng không đủ người — Khách chọn **"Đảm bảo rẻ"** | Đến 10h00, Phòng A chỉ có 3 đơn, không gộp được thêm. Khách Hàng B chọn cài đặt **"Đảm bảo rẻ"**. | Đơn hàng của Khách B **TỰ ĐỘNG HỦY**. Tiền tạm khóa lập tức **hoàn lại vào Ví GomĐơn** của khách B. |
| **TC3.3** | Phòng hỗn hợp cả 2 lựa chọn | Đến 10h00, Phòng A có 4 đơn (2 người chọn "Chắc chắn ăn", 2 người chọn "Đảm bảo rẻ"). | • 2 đơn "Chắc chắn ăn": **Giữ lại và giao**.<br>• 2 đơn "Đảm bảo rẻ": **Hủy & Hoàn tiền**. |

---

### 🔹 NHÓM 4: Biên Thời Gian (Edge Cases / Time Boundaries)

| Mã TC | Tên Kịch Bản | Điều Kiện Đầu Vào | Kết Quả Kỳ Vọng (Expected Result) |
| :--- | :--- | :--- | :--- |
| **TC4.1** | Đặt đơn sát giờ 09h29 | Khách đặt đơn vào lúc **09:29:50**. | Đơn được tính vào Giai đoạn 1 (Bán kính 500m). |
| **TC4.2** | Đặt đơn ngay trong Giai đoạn 2 (09h31) | Khách đặt đơn vào lúc **09:31:00**. | Đơn được đưa thẳng vào phòng đã được nới bán kính 1000m (hoặc phòng đã gộp). |
| **TC4.3** | Đặt đơn sau 10h00 | Khách đặt đơn vào lúc **10:05:00**. | Hệ thống báo: "Đã qua giờ chốt hôm nay. Đơn hàng sẽ được xếp vào **Chuyến giao 10h00 Ngày Mai**". |
