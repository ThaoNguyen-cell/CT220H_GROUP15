import '../services/time_helper.dart';

/// Lớp con: Chi tiết 1 món trong đơn hàng
class OrderItem {
  final String maMon;
  final String tenMon;
  final int soLuong;
  final int giaTien;         // Đơn giá (VND)
  final String? ghiChuMon;  // Ghi chú riêng: "Ít cơm", "Không hành"...

  OrderItem({
    required this.maMon,
    required this.tenMon,
    required this.soLuong,
    required this.giaTien,
    this.ghiChuMon,
  });

  int get thanhTien => soLuong * giaTien;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      maMon: json['MaMon'] ?? json['maMon'] ?? '',
      tenMon: json['TenMon'] ?? json['tenMon'] ?? '',
      soLuong: json['SoLuong'] ?? json['soLuong'] ?? 1,
      giaTien: json['GiaTien'] ?? json['giaTien'] ?? 0,
      ghiChuMon: json['GhiChuMon'] ?? json['ghiChuMon'],
    );
  }

  Map<String, dynamic> toJson() => {
    'MaMon': maMon,
    'TenMon': tenMon,
    'SoLuong': soLuong,
    'GiaTien': giaTien,
    'GhiChuMon': ghiChuMon,
  };

  OrderItem copyWith({
    String? maMon,
    String? tenMon,
    int? soLuong,
    int? giaTien,
    String? ghiChuMon,
  }) {
    return OrderItem(
      maMon: maMon ?? this.maMon,
      tenMon: tenMon ?? this.tenMon,
      soLuong: soLuong ?? this.soLuong,
      giaTien: giaTien ?? this.giaTien,
      ghiChuMon: ghiChuMon ?? this.ghiChuMon,
    );
  }

  @override
  String toString() => 'OrderItem($tenMon x$soLuong = ${thanhTien}đ)';
}

/// Model chính: Đơn hàng cá nhân
/// Collection Firestore: orders
class OrderModel {
  final String maDonHang;
  final String maPhong;           // Phòng gom mà đơn này thuộc về

  // ── Thông tin khách hàng ──────────────────────────────
  final String maKhachHang;
  final String tenKhachHang;
  final String soDienThoaiKhach;
  final String diaChiChiTiet;    // Địa chỉ nhận hàng cá nhân chi tiết
  final double? viDoGiao;        // Tọa độ GPS Vĩ độ của khách
  final double? kinhDoGiao;      // Tọa độ GPS Kinh độ của khách

  // ── Thông tin quán ăn ────────────────────────────────
  final String maQuan;
  final String tenQuan;

  // ── Thông tin tài xế & chuyến gộp (trống khi đang gom)
  final String? maTaiXe;
  final String? tenTaiXe;
  final String? maChuyenGop;     // Mã chuyến gộp sỉ tại Bếp (VD: TRIP_PHONG_HUB_CR01)
  final String? maPinChuyen;     // Mã PIN 4 số của Chuyến Gộp (VD: 6868)

  // ── Thời gian ────────────────────────────────────────
  final String thoiGianDat;      // ISO: "2026-07-07T08:30:15Z"
  final String ngayGiao;          // VD: "2026-07-07"

  // ── Cấu hình & Tài chính ─────────────────────────────
  final String luaChonCaiDat;    // "Chắc chắn ăn" | "Đảm bảo rẻ"
  final int phiShipGoc;          // Phí ship khi đi 1 mình (VND)
  final int phiShipThucTe;       // Phí ship thực tế sau chia (VND)
  final int tongTienMon;         // Tổng tiền món ăn (VND)
  final int soTienTamKhoa;       // = tongTienMon + phiShipGoc (tạm đóng băng)
  final String maXacThuc;        // Mã PIN 4 số để tài xế xác nhận giao hàng cá nhân

  // ── Trạng thái ──────────────────────────────────────
  final String trangThaiDonHang; // "Chờ chốt" | "Thành công" | "Đã hủy tự động" | "Đã giao"

  // ── Danh sách món đặt ───────────────────────────────
  final List<OrderItem> danhSachMonAn;

  OrderModel({
    required this.maDonHang,
    required this.maPhong,
    required this.maKhachHang,
    required this.tenKhachHang,
    required this.soDienThoaiKhach,
    this.diaChiChiTiet = 'Chưa nhập địa chỉ chi tiết',
    this.viDoGiao,
    this.kinhDoGiao,
    required this.maQuan,
    required this.tenQuan,
    this.maTaiXe,
    this.tenTaiXe,
    this.maChuyenGop,
    this.maPinChuyen,
    required this.thoiGianDat,
    required this.ngayGiao,
    required this.luaChonCaiDat,
    required this.phiShipGoc,
    this.phiShipThucTe = 30000,
    required this.tongTienMon,
    required this.soTienTamKhoa,
    required this.maXacThuc,
    this.trangThaiDonHang = 'Chờ chốt',
    required this.danhSachMonAn,
  });

  /// Tổng tiền thực tế phải trả (sau chốt đơn)
  int get tongThanhToan => tongTienMon + phiShipThucTe;

  /// Tiền được hoàn (phần ship được giảm sau gom thành công)
  /// Luôn >= 0: phòng trường hợp phiShipThucTe bằng hoặc gần bằng phiShipGoc
  int get tienDuocHoan => (soTienTamKhoa - tongThanhToan).clamp(0, soTienTamKhoa);

  bool get choChot => trangThaiDonHang == 'Chờ chốt';
  bool get thanhCong => trangThaiDonHang == 'Thành công';
  bool get daGiao => trangThaiDonHang == 'Đã giao';
  bool get daHuy => trangThaiDonHang == 'Đã hủy tự động';

  /// Định dạng thoiGianDat ISO sang dạng chuỗi hiển thị đẹp "HH:mm - dd/MM/yyyy"
  String get thoiGianDatHienThi {
    if (thoiGianDat.isEmpty) return 'Chưa ghi nhận';
    try {
      final dt = DateTime.parse(thoiGianDat).toLocal();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      final dd = dt.day.toString().padLeft(2, '0');
      final mo = dt.month.toString().padLeft(2, '0');
      final yyyy = dt.year;
      return '$hh:$mm - $dd/$mo/$yyyy';
    } catch (_) {
      return thoiGianDat;
    }
  }

  /// Định dạng ngayGiao thành dạng hiển thị đẹp (VD: "Hôm nay (09/08/2026)")
  String get ngayGiaoHienThi {
    if (ngayGiao.isEmpty) return 'Hôm nay';
    try {
      final parts = ngayGiao.split('-');
      if (parts.length == 3) {
        final year = parts[0];
        final month = parts[1].padLeft(2, '0');
        final day = parts[2].padLeft(2, '0');
        final now = TimeHelper.now;
        final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        if (ngayGiao == todayStr) {
          return 'Hôm nay ($day/$month/$year)';
        }
        return '$day/$month/$year';
      }
    } catch (_) {}
    return ngayGiao;
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    var list = json['DanhSachMonAn'] as List? ?? json['danhSachMonAn'] as List? ?? [];
    List<OrderItem> itemsList = list.map((i) => OrderItem.fromJson(Map<String, dynamic>.from(i))).toList();

    return OrderModel(
      maDonHang: json['MaDonHang'] ?? json['maDonHang'] ?? '',
      maPhong: json['MaPhong'] ?? json['maPhong'] ?? '',
      maKhachHang: json['MaKhachHang'] ?? json['maKhachHang'] ?? '',
      tenKhachHang: json['TenKhachHang'] ?? json['tenKhachHang'] ?? '',
      soDienThoaiKhach: json['SoDienThoaiKhach'] ?? json['soDienThoaiKhach'] ?? '',
      diaChiChiTiet: json['DiaChiChiTiet'] ?? json['diaChiChiTiet'] ?? 'Chưa nhập địa chỉ chi tiết',
      viDoGiao: (json['ViDoGiao'] ?? json['viDoGiao'] as num?)?.toDouble(),
      kinhDoGiao: (json['KinhDoGiao'] ?? json['kinhDoGiao'] as num?)?.toDouble(),
      maQuan: json['MaQuan'] ?? json['maQuan'] ?? '',
      tenQuan: json['TenQuan'] ?? json['tenQuan'] ?? '',
      maTaiXe: json['MaTaiXe'] ?? json['maTaiXe'],
      tenTaiXe: json['TenTaiXe'] ?? json['tenTaiXe'],
      maChuyenGop: json['MaChuyenGop'] ?? json['maChuyenGop'],
      maPinChuyen: json['MaPinChuyen'] ?? json['maPinChuyen'],
      thoiGianDat: json['ThoiGianDat'] ?? json['thoiGianDat'] ?? '',
      ngayGiao: json['NgayGiao'] ?? json['ngayGiao'] ?? '',
      luaChonCaiDat: json['LuaChonCaiDat'] ?? json['luaChonCaiDat'] ?? 'Chắc chắn ăn',
      phiShipGoc: json['PhiShipGoc'] ?? json['phiShipGoc'] ?? 30000,
      phiShipThucTe: json['PhiShipThucTe'] ?? json['phiShipThucTe'] ?? (json['PhiShipGoc'] ?? json['phiShipGoc'] ?? 30000),
      tongTienMon: json['TongTienMon'] ?? json['tongTienMon'] ?? 0,
      soTienTamKhoa: json['SoTienTamKhoa'] ?? json['soTienTamKhoa'] ?? 0,
      maXacThuc: json['MaXacThuc'] ?? json['maXacThuc'] ?? '',
      trangThaiDonHang: json['TrangThaiDonHang'] ?? json['trangThaiDonHang'] ?? 'Chờ chốt',
      danhSachMonAn: itemsList,
    );
  }

  Map<String, dynamic> toJson() => {
    'MaDonHang': maDonHang,
    'MaPhong': maPhong,
    'MaKhachHang': maKhachHang,
    'TenKhachHang': tenKhachHang,
    'SoDienThoaiKhach': soDienThoaiKhach,
    'DiaChiChiTiet': diaChiChiTiet,
    'ViDoGiao': viDoGiao,
    'KinhDoGiao': kinhDoGiao,
    'MaQuan': maQuan,
    'TenQuan': tenQuan,
    'MaTaiXe': maTaiXe,
    'TenTaiXe': tenTaiXe,
    'MaChuyenGop': maChuyenGop,
    'MaPinChuyen': maPinChuyen,
    'ThoiGianDat': thoiGianDat,
    'NgayGiao': ngayGiao,
    'LuaChonCaiDat': luaChonCaiDat,
    'PhiShipGoc': phiShipGoc,
    'PhiShipThucTe': phiShipThucTe,
    'TongTienMon': tongTienMon,
    'SoTienTamKhoa': soTienTamKhoa,
    'MaXacThuc': maXacThuc,
    'TrangThaiDonHang': trangThaiDonHang,
    'DanhSachMonAn': danhSachMonAn.map((e) => e.toJson()).toList(),
  };

  OrderModel copyWith({
    String? maDonHang,
    String? maPhong,
    String? maKhachHang,
    String? tenKhachHang,
    String? soDienThoaiKhach,
    String? diaChiChiTiet,
    double? viDoGiao,
    double? kinhDoGiao,
    String? maQuan,
    String? tenQuan,
    String? maTaiXe,
    String? tenTaiXe,
    String? maChuyenGop,
    String? maPinChuyen,
    String? thoiGianDat,
    String? ngayGiao,
    String? luaChonCaiDat,
    int? phiShipGoc,
    int? phiShipThucTe,
    int? tongTienMon,
    int? soTienTamKhoa,
    String? maXacThuc,
    String? trangThaiDonHang,
    List<OrderItem>? danhSachMonAn,
  }) {
    return OrderModel(
      maDonHang: maDonHang ?? this.maDonHang,
      maPhong: maPhong ?? this.maPhong,
      maKhachHang: maKhachHang ?? this.maKhachHang,
      tenKhachHang: tenKhachHang ?? this.tenKhachHang,
      soDienThoaiKhach: soDienThoaiKhach ?? this.soDienThoaiKhach,
      diaChiChiTiet: diaChiChiTiet ?? this.diaChiChiTiet,
      viDoGiao: viDoGiao ?? this.viDoGiao,
      kinhDoGiao: kinhDoGiao ?? this.kinhDoGiao,
      maQuan: maQuan ?? this.maQuan,
      tenQuan: tenQuan ?? this.tenQuan,
      maTaiXe: maTaiXe ?? this.maTaiXe,
      tenTaiXe: tenTaiXe ?? this.tenTaiXe,
      maChuyenGop: maChuyenGop ?? this.maChuyenGop,
      maPinChuyen: maPinChuyen ?? this.maPinChuyen,
      thoiGianDat: thoiGianDat ?? this.thoiGianDat,
      ngayGiao: ngayGiao ?? this.ngayGiao,
      luaChonCaiDat: luaChonCaiDat ?? this.luaChonCaiDat,
      phiShipGoc: phiShipGoc ?? this.phiShipGoc,
      phiShipThucTe: phiShipThucTe ?? this.phiShipThucTe,
      tongTienMon: tongTienMon ?? this.tongTienMon,
      soTienTamKhoa: soTienTamKhoa ?? this.soTienTamKhoa,
      maXacThuc: maXacThuc ?? this.maXacThuc,
      trangThaiDonHang: trangThaiDonHang ?? this.trangThaiDonHang,
      danhSachMonAn: danhSachMonAn ?? this.danhSachMonAn,
    );
  }

  @override
  String toString() => 'OrderModel(ma: $maDonHang, khach: $tenKhachHang, trangThai: $trangThaiDonHang)';
}
