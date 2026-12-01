import 'package:shared/models/user_model.dart';
import 'package:shared/models/driver_model.dart';
import 'package:shared/models/hub_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/merchant_model.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/wallet_transaction_model.dart';

/// ============================================================
/// MOCK DATA - Dữ liệu giả lập để kiểm thử (không cần Firebase)
/// ============================================================
/// Sử dụng: import file này trong màn hình cần test
/// VD: final merchants = MockData.mockMerchants;

class MockData {
  // ─────────────────────────────────────────────────────────
  // 1. DANH SÁCH HUB (7 Hub tại Cần Thơ)
  // ─────────────────────────────────────────────────────────
  static final List<HubModel> mockHubs = [
    HubModel(
      maHub: 'HUB001',
      tenHub: 'Tòa nhà Viettel Cần Thơ',
      kinhDo: 105.7469,
      viDo: 10.0341,
      banKinhMacDinh: 500,
      diaChi: '166 Trần Hưng Đạo, Ninh Kiều, Cần Thơ',
      dangHoatDong: true,
    ),
    HubModel(
      maHub: 'HUB002',
      tenHub: 'Co.opMart Hưng Lợi',
      kinhDo: 105.7701,
      viDo: 10.0183,
      banKinhMacDinh: 500,
      diaChi: 'Khu dân cư Hưng Lợi, Ninh Kiều, Cần Thơ',
      dangHoatDong: true,
    ),
    HubModel(
      maHub: 'HUB003',
      tenHub: 'FPT Software Cần Thơ',
      kinhDo: 105.7800,
      viDo: 10.0290,
      banKinhMacDinh: 500,
      diaChi: 'Khu phần mềm Quang Trung, Cần Thơ',
      dangHoatDong: true,
    ),
    // ── MẠNG LƯỚI 6 HUB CỐ ĐỊNH PHỦ KÍN 100% QUẬN CÁI RĂNG ──
    HubModel(
      maHub: 'HUB_CR01',
      tenHub: 'Hub KDC Hồng Loan & Nam Cần Thơ',
      kinhDo: 105.7445,
      viDo: 9.9983,
      banKinhMacDinh: 500,
      diaChi: 'KDC Hồng Loan, P. Hưng Thạnh, Q. Cái Răng, Cần Thơ',
      dangHoatDong: true,
    ),
    HubModel(
      maHub: 'HUB_CR02',
      tenHub: 'Hub KCN Hưng Phú 1 (Võ Nguyên Giáp)',
      kinhDo: 105.7485,
      viDo: 10.0030,
      banKinhMacDinh: 500,
      diaChi: 'Đại lộ Võ Nguyên Giáp, P. Hưng Phú, Q. Cái Răng',
      dangHoatDong: true,
    ),
    HubModel(
      maHub: 'HUB_CR03',
      tenHub: 'Hub KCN Hưng Phú 2 (Khu Cảng & Kho Vận)',
      kinhDo: 105.7620,
      viDo: 10.0150,
      banKinhMacDinh: 500,
      diaChi: 'Đường Lê Hồng Phong mở rộng, P. Hưng Phú, Q. Cái Răng',
      dangHoatDong: true,
    ),
    HubModel(
      maHub: 'HUB_CR04',
      tenHub: 'Hub KDC 586 & ĐH Tây Đô',
      kinhDo: 105.7480,
      viDo: 9.9820,
      banKinhMacDinh: 500,
      diaChi: 'Đường Trần Chiên, P. Phú Thứ, Q. Cái Răng',
      dangHoatDong: true,
    ),
    HubModel(
      maHub: 'HUB_CR05',
      tenHub: 'Hub KDC Nam Long (Rìa Hưng Thạnh)',
      kinhDo: 105.7550,
      viDo: 9.9910,
      banKinhMacDinh: 500,
      diaChi: 'KDC Nam Long 2, P. Hưng Thạnh, Q. Cái Răng',
      dangHoatDong: true,
    ),
    HubModel(
      maHub: 'HUB_CR_SUB1',
      tenHub: 'Hub Bến Xe Trung Tâm Cần Thơ',
      kinhDo: 105.7380,
      viDo: 9.9890,
      banKinhMacDinh: 500,
      diaChi: 'Khu quy hoạch Bến Xe, P. Hưng Thạnh, Q. Cái Răng',
      dangHoatDong: true,
    ),
  ];

  // ─────────────────────────────────────────────────────────
  // 2. DANH SÁCH NGƯỜI DÙNG / KHÁCH HÀNG (4 users - CR-COR01)
  // ─────────────────────────────────────────────────────────
  static final List<UserModel> mockUsers = [
    UserModel(
      maKhachHang: 'KH001',
      tenKhachHang: 'Nguyễn Văn An',
      soDienThoai: '0901234567',
      email: 'nguyenvanan@gomdon.vn',
      soDuVi: 500000.0,
      trangThaiVi: 'connected',
      maHubDaChon: 'HUB001',
      luaChonMacDinh: 'Chắc chắn ăn',
      matKhau: '123456',
    ),
    UserModel(
      maKhachHang: 'KH002',
      tenKhachHang: 'Trần Thị Bích',
      soDienThoai: '0912345678',
      email: 'tranthibich@gomdon.vn',
      soDuVi: 450000.0,
      trangThaiVi: 'connected',
      maHubDaChon: 'HUB001',
      luaChonMacDinh: 'Đảm bảo rẻ',
      matKhau: '123456',
    ),
    UserModel(
      maKhachHang: 'KH003',
      tenKhachHang: 'Lê Minh Châu',
      soDienThoai: '0923456789',
      email: 'leminhchau@gomdon.vn',
      soDuVi: 300000.0,
      trangThaiVi: 'connected',
      maHubDaChon: 'HUB002',
      luaChonMacDinh: 'Đảm bảo rẻ',
      matKhau: '123456',
    ),
    UserModel(
      maKhachHang: 'KH004',
      tenKhachHang: 'Phạm Quốc Dũng',
      soDienThoai: '0934567890',
      email: 'phamquocdung@gomdon.vn',
      soDuVi: 600000.0,
      trangThaiVi: 'connected',
      maHubDaChon: 'HUB_CR01',
      luaChonMacDinh: 'Chắc chắn ăn',
      matKhau: '123456',
    ),
  ];

  // ─────────────────────────────────────────────────────────
  // 2B. DANH SÁCH ĐỐI TÁC TÀI XẾ (5 drivers)
  // ─────────────────────────────────────────────────────────
  static final List<DriverModel> mockDrivers = [
    
    DriverModel(
      maTaiXe: 'TX_8PZWK',
      hoTen: 'Nguyễn Văn A',
      soDienThoai: '0778862846',
      bienSoXe: '65B1-123-45',
      loaiXe: 'Honda Wave Alpha',
      gplx: '123456789',
      email: 'nguyenvana@gmail.com',
      uid: '8PzWk1FE2TdI19JJnAWO1ejR4Kl2',
      danhGia: 0.0,
      soChuyenHoanThanh: 0,
      trangThaiApp: 'Hoạt động',
      trangThaiChuyen: '🟢 Đang rảnh (Sẵn sàng nhận chuyến)',
      ngayDangKy: '3/8/2026',
    ),
  ];

  // ─────────────────────────────────────────────────────────
  // 3. DANH SÁCH QUÁN ĂN & THỰC ĐƠN (3 quán tại Ninh Kiều)
  // ─────────────────────────────────────────────────────────
  static final List<MerchantModel> mockMerchants = [
    MerchantModel(
      maQuan: 'QA001',
      tenQuan: 'Cơm Tấm Ba Cường',
      email: 'merchant1@gomdon.vn',
      diaChi: '45 Ngô Đức Kế, Ninh Kiều, Cần Thơ',
      tuyenGiaoHang: 'Ninh Kiều → Hưng Lợi → FPT',
      tyLeChietKhau: 0.15,
      danhGia: 4.8,
      dangHoatDong: true,
      thucDon: [
        FoodItem(
          maMon: 'M001',
          tenMon: 'Cơm tấm sườn bì chả',
          giaTien: 45000,
          moTa: 'Sườn nướng than hoa, bì sợi, chả hấp, dưa chua, nước mắm đặc biệt',
        ),
        FoodItem(
          maMon: 'M002',
          tenMon: 'Cơm tấm sườn nướng',
          giaTien: 40000,
          moTa: 'Sườn non nướng lửa than, rau xà lách, cà chua, nước mắm',
        ),
        FoodItem(
          maMon: 'M003',
          tenMon: 'Cơm tấm bì chả trứng',
          giaTien: 38000,
          moTa: 'Bì sợi dai ngon, chả hấp mịn, trứng ốp la, dưa leo',
        ),
        FoodItem(
          maMon: 'M004',
          tenMon: 'Canh khổ qua dồn thịt',
          giaTien: 20000,
          moTa: 'Canh khổ qua nấu tôm thịt thanh mát giải nhiệt',
        ),
      ],
    ),
    MerchantModel(
      maQuan: 'QA002',
      tenQuan: 'Trà Sữa KOI Thé',
      email: 'merchant2@gomdon.vn',
      diaChi: '209 Đường 30/4, Ninh Kiều, Cần Thơ',
      tuyenGiaoHang: 'Ninh Kiều → Hưng Lợi → Cái Răng',
      tyLeChietKhau: 0.15,
      danhGia: 4.9,
      dangHoatDong: true,
      thucDon: [
        FoodItem(
          maMon: 'M005',
          tenMon: 'Trà sữa Lục Trà Trân Châu Hoàng Kim',
          giaTien: 48000,
          moTa: 'Lục trà thanh mát kết hợp trân châu hoàng kim dẻo ngọt',
        ),
        FoodItem(
          maMon: 'M006',
          tenMon: 'Trà sữa Ô Long Macchiato',
          giaTien: 52000,
          moTa: 'Trà ô long nướng thơm đậm cùng lớp kem macchiato béo mịn',
        ),
        FoodItem(
          maMon: 'M007',
          tenMon: 'Hồng Trà Mật Ong',
          giaTien: 36000,
          moTa: 'Hồng trà ủ lạnh pha mật ong nguyên chất dịu nhẹ',
        ),
      ],
    ),
    MerchantModel(
      maQuan: 'QA003',
      tenQuan: 'Bún Bò Huế Chị Ba',
      email: 'merchant3@gomdon.vn',
      diaChi: '112 Mậu Thân, Ninh Kiều, Cần Thơ',
      tuyenGiaoHang: 'Ninh Kiều → Cái Răng → KCN Hưng Phú',
      tyLeChietKhau: 0.12,
      danhGia: 4.7,
      dangHoatDong: true,
      thucDon: [
        FoodItem(
          maMon: 'M008',
          tenMon: 'Bún Bò Huế Đặc Biệt',
          giaTien: 55000,
          moTa: 'Tô đầy đủ tái, nạm, gân, chả cua và giò heo hầm mềm',
        ),
        FoodItem(
          maMon: 'M009',
          tenMon: 'Bún Bò Tái Nạm',
          giaTien: 42000,
          moTa: 'Nước dùng sả ớt chuẩn vị Huế, thịt bò tái nạm thái mỏng',
        ),
        FoodItem(
          maMon: 'M010',
          tenMon: 'Bún Chả Cua',
          giaTien: 38000,
          moTa: 'Chả cua nhà làm thơm ngọt, kèm rau sống tươi',
        ),
      ],
    ),
  ];

  // ─────────────────────────────────────────────────────────
  // 4. DANH SÁCH PHÒNG GOM ĐƠN
  // ─────────────────────────────────────────────────────────
  static final List<RoomModel> mockRooms = [
    RoomModel(
      maPhong: 'PHONG001',
      maHubGoc: 'HUB001',
      maQuan: 'QA001',
      tenQuan: 'Cơm Tấm Ba Cường',
      maTaiXe: 'TX001',
      tenTaiXe: 'Trần Hùng Cường',
      thoiGianTao: '2026-08-09T08:00:00Z',
      ngayGiao: '2026-08-09',
      banKinhHienTai: 500,
      trangThaiPhong: 'Thành công',
      trangThaiBep: 'Đang chuẩn bị',
      soThanhVien: 3,
      tongSoMon: 5,
    ),
    RoomModel(
      maPhong: 'PHONG002',
      maHubGoc: 'HUB002',
      maQuan: 'QA002',
      tenQuan: 'Trà Sữa KOI Thé',
      maTaiXe: 'TX001',
      tenTaiXe: 'Trần Hùng Cường',
      thoiGianTao: '2026-08-09T07:30:00Z',
      ngayGiao: '2026-08-09',
      banKinhHienTai: 500,
      trangThaiPhong: 'Thành công',
      trangThaiBep: 'Sẵn sàng giao',
      soThanhVien: 5,
      tongSoMon: 8,
    ),
    RoomModel(
      maPhong: 'PHONG003',
      maHubGoc: 'HUB_CR01',
      maQuan: 'QA001',
      tenQuan: 'Cơm Tấm Ba Cường',
      maTaiXe: null,
      tenTaiXe: null,
      thoiGianTao: '2026-08-09T09:15:00Z',
      ngayGiao: '2026-08-09',
      banKinhHienTai: 500,
      trangThaiPhong: 'Đang gom',
      trangThaiBep: 'Chờ chốt',
      soThanhVien: 2,
      tongSoMon: 3,
    ),
  ];

  // ─────────────────────────────────────────────────────────
  // 5. DANH SÁCH ĐƠN HÀNG
  // ─────────────────────────────────────────────────────────
  static final List<OrderModel> mockOrders = [
    OrderModel(
      maDonHang: 'DH001',
      maPhong: 'PHONG001',
      maKhachHang: 'KH001',
      tenKhachHang: 'Nguyễn Văn An',
      soDienThoaiKhach: '0901234567',
      diaChiChiTiet: 'Phòng 402, Tòa nhà Viettel, 166 Trần Hưng Đạo',
      maQuan: 'QA001',
      tenQuan: 'Cơm Tấm Ba Cường',
      maTaiXe: 'TX001',
      tenTaiXe: 'Trần Hùng Cường',
      thoiGianDat: '2026-08-09T08:15:30Z',
      ngayGiao: '2026-08-09',
      luaChonCaiDat: 'Chắc chắn ăn',
      phiShipGoc: 30000,
      phiShipThucTe: 10000,
      tongTienMon: 45000,
      soTienTamKhoa: 75000,
      maXacThuc: '2847',
      trangThaiDonHang: 'Thành công',
      danhSachMonAn: [
        OrderItem(maMon: 'M001', tenMon: 'Cơm tấm sườn bì chả',
            soLuong: 1, giaTien: 45000, ghiChuMon: 'Ít cơm, thêm dưa chua'),
      ],
    ),
    OrderModel(
      maDonHang: 'DH002',
      maPhong: 'PHONG001',
      maKhachHang: 'KH002',
      tenKhachHang: 'Trần Thị Bích',
      soDienThoaiKhach: '0912345678',
      diaChiChiTiet: 'Tầng 2, Tòa nhà Viettel, 166 Trần Hưng Đạo',
      maQuan: 'QA001',
      tenQuan: 'Cơm Tấm Ba Cường',
      maTaiXe: 'TX001',
      tenTaiXe: 'Trần Hùng Cường',
      thoiGianDat: '2026-08-09T08:30:00Z',
      ngayGiao: '2026-08-09',
      luaChonCaiDat: 'Đảm bảo rẻ',
      phiShipGoc: 30000,
      phiShipThucTe: 10000,
      tongTienMon: 83000,
      soTienTamKhoa: 113000,
      maXacThuc: '5193',
      trangThaiDonHang: 'Thành công',
      danhSachMonAn: [
        OrderItem(maMon: 'M002', tenMon: 'Cơm tấm sườn nướng',
            soLuong: 1, giaTien: 40000, ghiChuMon: null),
        OrderItem(maMon: 'M004', tenMon: 'Canh khổ qua dồn thịt',
            soLuong: 1, giaTien: 20000, ghiChuMon: 'Không đắng'),
      ],
    ),
    OrderModel(
      maDonHang: 'DH003',
      maPhong: 'PHONG002',
      maKhachHang: 'KH003',
      tenKhachHang: 'Lê Minh Châu',
      soDienThoaiKhach: '0923456789',
      diaChiChiTiet: 'Khu Co.opMart Hưng Lợi',
      maQuan: 'QA002',
      tenQuan: 'Trà Sữa KOI Thé',
      maTaiXe: 'TX001',
      tenTaiXe: 'Trần Hùng Cường',
      thoiGianDat: '2026-08-09T07:45:00Z',
      ngayGiao: '2026-08-09',
      luaChonCaiDat: 'Đảm bảo rẻ',
      phiShipGoc: 35000,
      phiShipThucTe: 7000,
      tongTienMon: 55000,
      soTienTamKhoa: 90000,
      maXacThuc: '7362',
      trangThaiDonHang: 'Thành công',
      danhSachMonAn: [
        OrderItem(maMon: 'M005', tenMon: 'Trà sữa Lục Trà Trân Châu Hoàng Kim',
            soLuong: 1, giaTien: 48000, ghiChuMon: '50% đường 50% đá'),
      ],
    ),
    OrderModel(
      maDonHang: 'DH004',
      maPhong: 'PHONG002',
      maKhachHang: 'KH001',
      tenKhachHang: 'Nguyễn Văn An',
      soDienThoaiKhach: '0901234567',
      diaChiChiTiet: 'Tòa nhà Viettel',
      maQuan: 'QA002',
      tenQuan: 'Trà Sữa KOI Thé',
      maTaiXe: 'TX001',
      tenTaiXe: 'Trần Hùng Cường',
      thoiGianDat: '2026-08-09T07:50:00Z',
      ngayGiao: '2026-08-09',
      luaChonCaiDat: 'Chắc chắn ăn',
      phiShipGoc: 35000,
      phiShipThucTe: 7000,
      tongTienMon: 100000,
      soTienTamKhoa: 135000,
      maXacThuc: '4821',
      trangThaiDonHang: 'Đã giao',
      danhSachMonAn: [
        OrderItem(maMon: 'M006', tenMon: 'Trà sữa Ô Long Macchiato',
            soLuong: 2, giaTien: 52000, ghiChuMon: 'Ít đường'),
      ],
    ),
    OrderModel(
      maDonHang: 'DH005',
      maPhong: 'PHONG003',
      maKhachHang: 'KH004',
      tenKhachHang: 'Phạm Quốc Dũng',
      soDienThoaiKhach: '0934567890',
      diaChiChiTiet: 'KDC Hồng Loan, Cái Răng',
      maQuan: 'QA001',
      tenQuan: 'Cơm Tấm Ba Cường',
      maTaiXe: null,
      tenTaiXe: null,
      thoiGianDat: '2026-08-09T09:15:00Z',
      ngayGiao: '2026-08-09',
      luaChonCaiDat: 'Chắc chắn ăn',
      phiShipGoc: 30000,
      phiShipThucTe: 30000,
      tongTienMon: 45000,
      soTienTamKhoa: 75000,
      maXacThuc: '9014',
      trangThaiDonHang: 'Chờ chốt',
      danhSachMonAn: [
        OrderItem(maMon: 'M001', tenMon: 'Cơm tấm sườn bì chả',
            soLuong: 1, giaTien: 45000, ghiChuMon: null),
      ],
    ),
  ];

  // ─────────────────────────────────────────────────────────
  // 6. HÀM TIỆN ÍCH TRA CỨU NHANH
  // ─────────────────────────────────────────────────────────

  /// Lấy Hub theo mã
  static HubModel? getHubById(String maHub) {
    try { return mockHubs.firstWhere((h) => h.maHub == maHub); }
    catch (_) { return null; }
  }

  /// Lấy danh sách đơn theo phòng
  static List<OrderModel> getOrdersByRoom(String maPhong) =>
      mockOrders.where((o) => o.maPhong == maPhong).toList();

  /// Lấy danh sách đơn theo khách hàng
  static List<OrderModel> getOrdersByUser(String maKhachHang) =>
      mockOrders.where((o) => o.maKhachHang == maKhachHang).toList();

  /// Lấy quán theo mã
  static MerchantModel? getMerchantById(String maQuan) {
    try { return mockMerchants.firstWhere((m) => m.maQuan == maQuan); }
    catch (_) { return null; }
  }

  /// Tính Bulk Order (danh sách tổng cho bếp) từ các đơn thành công trong phòng
  static Map<String, int> getBulkOrder(String maPhong) {
    final orders = getOrdersByRoom(maPhong)
        .where((o) => o.thanhCong || o.daGiao)
        .toList();
    final Map<String, int> bulk = {};
    for (var order in orders) {
      for (var item in order.danhSachMonAn) {
        bulk[item.tenMon] = (bulk[item.tenMon] ?? 0) + item.soLuong;
      }
    }
    return bulk;
  }

  /// Di chuyển các đơn hàng từ phòng nguồn sang phòng đích (khi gộp phòng)
  static int moveOrdersBetweenRooms({
    required String maPhongNguon,
    required String maPhongDich,
  }) {
    int count = 0;
    for (int i = 0; i < mockOrders.length; i++) {
      if (mockOrders[i].maPhong == maPhongNguon) {
        mockOrders[i] = mockOrders[i].copyWith(maPhong: maPhongDich);
        count++;
      }
    }
    return count;
  }

  /// Đăng ký người dùng mới vào MockData
  static bool dangKy({
    required String tenKhachHang,
    required String soDienThoai,
    required String matKhau,
  }) {
    if (mockUsers.any((u) => u.soDienThoai == soDienThoai)) {
      return false;
    }
    int maxNum = 0;
    for (final u in mockUsers) {
      final parsed = int.tryParse(u.maKhachHang.replaceAll(RegExp(r'[^0-9]'), ''));
      if (parsed != null && parsed > maxNum) maxNum = parsed;
    }
    final maKhachHang = 'KH${(maxNum + 1).toString().padLeft(3, '0')}';
    final newUser = UserModel(
      maKhachHang: maKhachHang,
      tenKhachHang: tenKhachHang,
      soDienThoai: soDienThoai,
      matKhau: matKhau,
      trangThaiVi: 'connected',
      soDuVi: 500000.0,
    );
    mockUsers.add(newUser);
    return true;
  }

  /// Thêm đơn hàng mới vào danh sách & đồng bộ phòng gom
  static void addOrder(OrderModel order) {
    mockOrders.add(order);
    final existingRoomIdx = mockRooms.indexWhere((r) => r.maPhong == order.maPhong);
    final itemsCount = order.danhSachMonAn.fold<int>(0, (s, i) => s + i.soLuong);

    if (existingRoomIdx >= 0) {
      final room = mockRooms[existingRoomIdx];
      mockRooms[existingRoomIdx] = room.copyWith(
        soThanhVien: room.soThanhVien + 1,
        tongSoMon: room.tongSoMon + itemsCount,
      );
    } else {
      mockRooms.add(RoomModel(
        maPhong: order.maPhong,
        maHubGoc: 'HUB001',
        maQuan: order.maQuan,
        tenQuan: order.tenQuan,
        thoiGianTao: DateTime.now().toIso8601String(),
        ngayGiao: order.ngayGiao,
        soThanhVien: 1,
        tongSoMon: itemsCount,
        trangThaiPhong: 'Đang gom',
      ));
    }
  }

  // ─────────────────────────────────────────────────────────
  // 5. DANH SÁCH LỊCH SỬ GIAO DỊCH VÍ (Tạm khóa & Hoàn tiền)
  // ─────────────────────────────────────────────────────────
  static final List<WalletTransactionModel> mockWalletTransactions = [
    WalletTransactionModel(
      maGiaoDich: 'TX1001',
      maKhachHang: 'KH989104',
      loaiGiaoDich: 'tam_khoa',
      soTien: 75000,
      thoiGian: '11:50 - 09/08/2026',
      noiDung: 'Tạm khóa tiền đặt hàng Cơm Tấm Ba Cường',
      maDonHang: 'DH1786251000849',
    ),
    WalletTransactionModel(
      maGiaoDich: 'TX1002',
      maKhachHang: 'KH989104',
      loaiGiaoDich: 'hoan_tien_ship',
      soTien: 30000,
      thoiGian: '10:00 - 09/08/2026',
      noiDung: 'Hoàn tiền ship chênh lệch (Gom nhóm thành công)',
      maDonHang: 'DH1786251000849',
    ),
    WalletTransactionModel(
      maGiaoDich: 'TX1000',
      maKhachHang: 'KH989104',
      loaiGiaoDich: 'nap_tien',
      soTien: 500000,
      thoiGian: '08:00 - 09/08/2026',
      noiDung: 'Nạp tiền vào ví GomĐơn Pay',
    ),
  ];
}
