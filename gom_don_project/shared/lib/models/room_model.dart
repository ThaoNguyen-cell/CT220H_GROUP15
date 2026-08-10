import '../services/time_helper.dart';

/// Model: Phòng Gom Đơn
/// Collection Firestore: rooms
/// Mỗi phòng = 1 Hub + 1 Quán + 1 Ngày giao cụ thể
class RoomModel {
  final String maPhong;
  final String maHubGoc;           // Hub phòng này gom cho
  final String maQuan;             // Mã quán ăn (Ví dụ: QA001)
  final String? tenQuan;           // Tên quán ăn
  final String? maTaiXe;           // Nullable: chưa có tài xế khi đang gom
  final String? tenTaiXe;          // Tên tài xế (sau khi nhận chuyến)
  final String thoiGianTao;        // ISO String: "2026-07-07T08:00:00Z"
  final String ngayGiao;           // VD: "2026-07-08"
  final int banKinhHienTai;        // 500m → mở rộng 1000m lúc 9h30
  final String trangThaiPhong;     // "Đang gom" | "Thành công" | "Thất bại" | "Đang giao" | "Đã giao"
  final String trangThaiBep;       // "Chờ chốt" | "Đang nấu" | "Đang đóng gói" | "Sẵn sàng giao" | "Đã bàn giao"
  final String maPinChuyen;        // Mã PIN 4 số của Chuyến Gộp cho Bếp (VD: "6868")
  final int soThanhVien;           // Số người đã vào phòng
  final int tongSoMon;             // Tổng số lượng món trong phòng
  final List<String> danhSachHubGop; // Danh sách các Hub đã gộp vào phòng này
  final String? maPhongChinh;      // null = phòng chính; != null = phòng PHỤ đã gộp vào phòng chính này

  RoomModel({
    required this.maPhong,
    required this.maHubGoc,
    this.maQuan = 'QA001',
    this.tenQuan,
    this.maTaiXe,
    this.tenTaiXe,
    required this.thoiGianTao,
    required this.ngayGiao,
    this.banKinhHienTai = 500,
    this.trangThaiPhong = 'Đang gom',
    this.trangThaiBep = 'Chờ chốt',
    this.maPinChuyen = '6868',
    this.soThanhVien = 0,
    this.tongSoMon = 0,
    this.danhSachHubGop = const [],
    this.maPhongChinh,
  });

  factory RoomModel.fromJson(Map<String, dynamic> json) {
    return RoomModel(
      maPhong: json['MaPhong'] ?? json['maPhong'] ?? '',
      maHubGoc: json['MaHubGoc'] ?? json['maHubGoc'] ?? '',
      maQuan: json['MaQuan'] ?? json['maQuan'] ?? 'QA001',
      tenQuan: json['TenQuan'] ?? json['tenQuan'],
      maTaiXe: json['MaTaiXe'] ?? json['maTaiXe'],
      tenTaiXe: json['TenTaiXe'] ?? json['tenTaiXe'],
      thoiGianTao: json['ThoiGianTao'] ?? json['thoiGianTao'] ?? '',
      ngayGiao: json['NgayGiao'] ?? json['ngayGiao'] ?? '',
      banKinhHienTai: json['BanKinhHienTai'] ?? json['banKinhHienTai'] ?? 500,
      trangThaiPhong: json['TrangThaiPhong'] ?? json['trangThaiPhong'] ?? 'Đang gom',
      trangThaiBep: json['TrangThaiBep'] ?? json['trangThaiBep'] ?? 'Chờ chốt',
      maPinChuyen: json['MaPinChuyen'] ?? json['maPinChuyen'] ?? '6868',
      soThanhVien: json['SoThanhVien'] ?? json['soThanhVien'] ?? 0,
      tongSoMon: json['TongSoMon'] ?? json['tongSoMon'] ?? 0,
      danhSachHubGop: List<String>.from(json['DanhSachHubGop'] ?? json['danhSachHubGop'] ?? []),
      maPhongChinh: (json['MaPhongChinh'] ?? json['maPhongChinh'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'MaPhong': maPhong,
    'MaHubGoc': maHubGoc,
    'MaQuan': maQuan,
    'TenQuan': tenQuan,
    'MaTaiXe': maTaiXe,
    'TenTaiXe': tenTaiXe,
    'ThoiGianTao': thoiGianTao,
    'NgayGiao': ngayGiao,
    'BanKinhHienTai': banKinhHienTai,
    'TrangThaiPhong': trangThaiPhong,
    'TrangThaiBep': trangThaiBep,
    'MaPinChuyen': maPinChuyen,
    'SoThanhVien': soThanhVien,
    'TongSoMon': tongSoMon,
    'DanhSachHubGop': danhSachHubGop,
    if (maPhongChinh != null) 'MaPhongChinh': maPhongChinh,
  };

  RoomModel copyWith({
    String? maPhong,
    String? maHubGoc,
    String? maQuan,
    String? tenQuan,
    String? maTaiXe,
    String? tenTaiXe,
    String? thoiGianTao,
    String? ngayGiao,
    int? banKinhHienTai,
    String? trangThaiPhong,
    String? trangThaiBep,
    String? maPinChuyen,
    int? soThanhVien,
    int? tongSoMon,
    List<String>? danhSachHubGop,
    String? maPhongChinh,
    bool clearMaPhongChinh = false,
  }) {
    return RoomModel(
      maPhong: maPhong ?? this.maPhong,
      maHubGoc: maHubGoc ?? this.maHubGoc,
      maQuan: maQuan ?? this.maQuan,
      tenQuan: tenQuan ?? this.tenQuan,
      maTaiXe: maTaiXe ?? this.maTaiXe,
      tenTaiXe: tenTaiXe ?? this.tenTaiXe,
      thoiGianTao: thoiGianTao ?? this.thoiGianTao,
      ngayGiao: ngayGiao ?? this.ngayGiao,
      banKinhHienTai: banKinhHienTai ?? this.banKinhHienTai,
      trangThaiPhong: trangThaiPhong ?? this.trangThaiPhong,
      trangThaiBep: trangThaiBep ?? this.trangThaiBep,
      maPinChuyen: maPinChuyen ?? this.maPinChuyen,
      soThanhVien: soThanhVien ?? this.soThanhVien,
      tongSoMon: tongSoMon ?? this.tongSoMon,
      danhSachHubGop: danhSachHubGop ?? this.danhSachHubGop,
      maPhongChinh: clearMaPhongChinh ? null : (maPhongChinh ?? this.maPhongChinh),
    );
  }

  bool get dangGom => trangThaiPhong == 'Đang gom';
  bool get thanhCong => trangThaiPhong == 'Thành công';
  bool get thatBai => trangThaiPhong == 'Thất bại';
  bool get daNhanTaiXe => maTaiXe != null;
  bool get daMoRongBanKinh => banKinhHienTai > 500;
  bool get dangGopHub => danhSachHubGop.isNotEmpty;
  /// true nếu đây là phòng PHỤ đã gộp vào phòng chính khác → KHÔNG hiển thị cho Tài xế
  bool get laPhongPhu => maPhongChinh != null && maPhongChinh!.isNotEmpty;
  /// Mã phòng định dạng đẹp dùng cho Tài xế 🤝 Chủ quán giao tiếp
  String get maPhongGiaoTiep {
    if (maPhong.startsWith('PHONG') || maPhong.startsWith('MP')) {
      return maPhong;
    }
    if (maPhong.length > 8) {
      return 'MP-${maPhong.substring(maPhong.length - 6).toUpperCase()}';
    }
    return 'MP-$maPhong';
  }

  /// Format ngayGiao thành dạng hiển thị (VD: "Hôm nay (09/08/2026)")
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

  /// Tên hiển thị thân thiện, gợi nhớ các địa danh & tòa nhà thực tế
  String get tenHienThi {
    if (maHubGoc.contains('CR01') || maPhong.contains('CR01')) return 'KDC Hồng Loan';
    if (maHubGoc.contains('CR02') || maPhong.contains('CR02')) return 'KCN Hưng Phú 1';
    if (maHubGoc.contains('CR03') || maPhong.contains('CR03')) return 'KCN Hưng Phú 2';
    if (maHubGoc.contains('NK01') || maPhong.contains('NK01')) return 'Vincom Xuân Khánh';
    if (maHubGoc.contains('NK02') || maPhong.contains('NK02')) return 'ĐH Cần Thơ (Khu II)';
    if (maHubGoc == 'HUB001' || maPhong.contains('HUB001')) return 'Tòa nhà Viettel';
    if (maHubGoc == 'HUB002' || maPhong.contains('HUB002')) return 'Co.opMart Hưng Lợi';
    if (maHubGoc == 'HUB003' || maPhong.contains('HUB003')) return 'FPT Software';

    final parts = maPhong.split('_');
    if (parts.length >= 3) {
      final sub = parts[2].replaceAll('HUB', 'Khu ');
      return 'Khu vực $sub';
    }

    if (maPhong.length > 8) {
      return 'Chuyến #${maPhong.substring(maPhong.length - 4)}';
    }
    return maPhong;
  }

  @override
  String toString() => 'RoomModel(ma: $maPhong, ten: $tenHienThi, trangThai: $trangThaiPhong)';
}
