/// Model: Đối tác Tài xế
/// Collection Firestore: drivers
class DriverModel {
  final String maTaiXe;
  final String hoTen;
  final String soDienThoai;
  final String bienSoXe;
  final String loaiXe;
  final String gplx;
  final String email;
  final String role;
  final double danhGia;
  final int soChuyenHoanThanh;
  final String trangThaiApp;    // "Hoạt động", "Chờ duyệt", "Tạm khóa"
  final String trangThaiChuyen; // "🟢 Đang rảnh", "🚚 Đang giao...", "⚪ Chưa cấp phép"
  final String ngayDangKy;
  final String? uid;

  DriverModel({
    required this.maTaiXe,
    required this.hoTen,
    required this.soDienThoai,
    required this.bienSoXe,
    this.loaiXe = 'Xe máy',
    this.gplx = '',
    this.email = '',
    this.role = 'driver',
    this.danhGia = 5.0,
    this.soChuyenHoanThanh = 0,
    this.trangThaiApp = 'Hoạt động',
    this.trangThaiChuyen = '🟢 Đang rảnh (Sẵn sàng nhận chuyến)',
    this.ngayDangKy = '',
    this.uid,
  });

  factory DriverModel.fromJson(Map<String, dynamic> json) {
    return DriverModel(
      maTaiXe: json['maTaiXe'] ?? json['MaTaiXe'] ?? '',
      hoTen: json['hoTen'] ?? json['displayName'] ?? json['TenTaiXe'] ?? '',
      soDienThoai: json['soDienThoai'] ?? json['phoneNumber'] ?? json['SoDienThoai'] ?? '',
      bienSoXe: json['bienSoXe'] ?? json['BienSoXe'] ?? '',
      loaiXe: json['loaiXe'] ?? json['LoaiXe'] ?? 'Xe máy',
      gplx: json['gplx'] ?? json['GPLX'] ?? '',
      email: json['email'] ?? json['Email'] ?? '',
      role: json['role'] ?? 'driver',
      danhGia: (json['danhGia'] ?? 5.0).toDouble(),
      soChuyenHoanThanh: (json['soChuyenHoanThanh'] ?? 0).toInt(),
      trangThaiApp: json['trangThaiApp'] ?? 'Hoạt động',
      trangThaiChuyen: json['trangThaiChuyen'] ?? '🟢 Đang rảnh (Sẵn sàng nhận chuyến)',
      ngayDangKy: json['ngayDangKy'] ?? '',
      uid: json['uid'],
    );
  }

  Map<String, dynamic> toJson() => {
    'maTaiXe': maTaiXe,
    'hoTen': hoTen,
    'soDienThoai': soDienThoai,
    'bienSoXe': bienSoXe,
    'loaiXe': loaiXe,
    'gplx': gplx,
    'email': email,
    'role': role,
    'danhGia': danhGia,
    'soChuyenHoanThanh': soChuyenHoanThanh,
    'trangThaiApp': trangThaiApp,
    'trangThaiChuyen': trangThaiChuyen,
    'ngayDangKy': ngayDangKy,
    if (uid != null) 'uid': uid,
  };

  DriverModel copyWith({
    String? maTaiXe,
    String? hoTen,
    String? soDienThoai,
    String? bienSoXe,
    String? loaiXe,
    String? gplx,
    String? email,
    String? role,
    double? danhGia,
    int? soChuyenHoanThanh,
    String? trangThaiApp,
    String? trangThaiChuyen,
    String? ngayDangKy,
    String? uid,
  }) {
    return DriverModel(
      maTaiXe: maTaiXe ?? this.maTaiXe,
      hoTen: hoTen ?? this.hoTen,
      soDienThoai: soDienThoai ?? this.soDienThoai,
      bienSoXe: bienSoXe ?? this.bienSoXe,
      loaiXe: loaiXe ?? this.loaiXe,
      gplx: gplx ?? this.gplx,
      email: email ?? this.email,
      role: role ?? this.role,
      danhGia: danhGia ?? this.danhGia,
      soChuyenHoanThanh: soChuyenHoanThanh ?? this.soChuyenHoanThanh,
      trangThaiApp: trangThaiApp ?? this.trangThaiApp,
      trangThaiChuyen: trangThaiChuyen ?? this.trangThaiChuyen,
      ngayDangKy: ngayDangKy ?? this.ngayDangKy,
      uid: uid ?? this.uid,
    );
  }

  @override
  String toString() => 'DriverModel(maTaiXe: $maTaiXe, hoTen: $hoTen, bienSo: $bienSoXe)';
}
