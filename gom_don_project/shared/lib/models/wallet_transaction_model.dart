/// Model đại diện cho 1 giao dịch ví (Nạp tiền, Tạm khóa, Hoàn tiền...)
class WalletTransactionModel {
  final String maGiaoDich;
  final String maKhachHang;
  final String loaiGiaoDich; // 'tam_khoa', 'hoan_tien_ship', 'hoan_tien_huy_don', 'nap_tien'
  final double soTien;
  final String thoiGian;
  final String noiDung;
  final String? maDonHang;

  WalletTransactionModel({
    required this.maGiaoDich,
    required this.maKhachHang,
    required this.loaiGiaoDich,
    required this.soTien,
    required this.thoiGian,
    required this.noiDung,
    this.maDonHang,
  });

  factory WalletTransactionModel.fromJson(Map<String, dynamic> json) {
    return WalletTransactionModel(
      maGiaoDich: json['maGiaoDich'] ?? json['MaGiaoDich'] ?? '',
      maKhachHang: json['maKhachHang'] ?? json['MaKhachHang'] ?? '',
      loaiGiaoDich: json['loaiGiaoDich'] ?? json['LoaiGiaoDich'] ?? 'tam_khoa',
      soTien: (json['soTien'] ?? json['SoTien'] ?? 0.0).toDouble(),
      thoiGian: json['thoiGian'] ?? json['ThoiGian'] ?? '',
      noiDung: json['noiDung'] ?? json['NoiDung'] ?? '',
      maDonHang: json['maDonHang'] ?? json['MaDonHang'],
    );
  }

  Map<String, dynamic> toJson() => {
    'maGiaoDich': maGiaoDich,
    'maKhachHang': maKhachHang,
    'loaiGiaoDich': loaiGiaoDich,
    'soTien': soTien,
    'thoiGian': thoiGian,
    'noiDung': noiDung,
    'maDonHang': maDonHang,
  };
}
