/// Chính sách thuần (pure domain policy) cho tiến trình chốt đơn 10:00 AM (CR-COR01).
/// Tách khỏi lớp I/O Firestore để đảm bảo 100% kiểm thử tự động, tính lũy đẳng
/// và nhất quán nghiệp vụ giữa cả 4 phân hệ (app_user, app_driver, app_merchant, app_admin).
class CutOffOrderDecision {
  /// Trạng thái phòng sau chốt: 'Thành công' hoặc 'Thất bại'
  final String trangThaiPhong;

  /// Trạng thái bếp sau chốt: 'Đang chuẩn bị' khi phòng thành công, null khi thất bại
  final String? trangThaiBep;

  /// Các đơn được giữ lại để giao ('Đang giao')
  final List<Map<String, dynamic>> donGiuLai;

  /// Các đơn bị hủy tự động và cần hoàn tiền nguyên tử ('Đã hủy tự động')
  final List<Map<String, dynamic>> donHuyHoanTien;

  /// Phí ship thực tế tính lại theo đúng số đơn còn lại trong phòng sau khi chốt
  final int phiShipThucTeSauChot;

  bool get phongThanhCong => trangThaiPhong == 'Thành công';

  const CutOffOrderDecision({
    required this.trangThaiPhong,
    required this.trangThaiBep,
    required this.donGiuLai,
    required this.donHuyHoanTien,
    required this.phiShipThucTeSauChot,
  });
}

class CutOffPolicy {
  CutOffPolicy._();

  /// Ngưỡng đạt Freeship 0đ của mô hình GomĐơn
  static const int nguongFreeship = 6;

  /// Phí ship lẻ mặc định (VNĐ)
  static const int phiShipMacDinh = 30000;

  /// Giới hạn an toàn thao tác cho mỗi Firestore WriteBatch (trần cứng 500)
  static const int maxBatchOps = 450;

  /// Mã loại giao dịch hoàn tiền thống nhất với WalletTransactionModel & WalletHistoryScreen
  static const String loaiGiaoDichHoanHuy = 'hoan_tien_huy_don';

  /// Tính phí ship thực tế của mỗi đơn theo số thành viên còn lại trong phòng:
  /// - >= 6 người: 0đ (Freeship)
  /// - <= 1 người: giữ nguyên phí ship gốc
  /// - 2..5 người: chia đều làm tròn
  static int tinhPhiShipThucTe(int phiShipGoc, int soThanhVien) {
    final goc = phiShipGoc > 0 ? phiShipGoc : phiShipMacDinh;
    if (soThanhVien >= nguongFreeship) return 0;
    if (soThanhVien <= 1) return goc;
    return (goc / soThanhVien).round();
  }

  /// Tạo mã giao dịch hoàn tiền xác định (deterministic) theo mã đơn hàng
  /// để đảm bảo tính lũy đẳng (idempotency), ngăn ghi trùng sổ cái ví khi nhiều app cùng chốt.
  static String taoMaGiaoDichHoanTien(String maDonHang) =>
      'TX_HOAN_DAMBAORE_${maDonHang.trim()}';

  /// Chia danh sách thao tác thành các lô <= [kichThuocLo] (mặc định 450) để không vượt trần 500 ops của Firestore.
  static List<List<T>> chiaLo<T>(List<T> items, {int kichThuocLo = maxBatchOps}) {
    if (items.isEmpty) return const [];
    final safeSize = kichThuocLo <= 0 ? maxBatchOps : kichThuocLo;
    final List<List<T>> chunks = [];
    for (int i = 0; i < items.length; i += safeSize) {
      final end = (i + safeSize < items.length) ? i + safeSize : items.length;
      chunks.add(items.sublist(i, end));
    }
    return chunks;
  }

  /// Đánh giá kết quả chốt phòng lúc 10:00 AM từ danh sách đơn đang ở trạng thái 'Chờ chốt'/'Đang gom':
  /// 1. Phòng 0 đơn chờ chốt -> 'Thất bại' (không đẩy phòng ma xuống bếp/tài xế).
  /// 2. Phòng >= 6 đơn -> Đạt Freeship 0đ: giữ TOÀN BỘ đơn (cả 'Chắc chắn ăn' lẫn 'Đảm bảo rẻ').
  /// 3. Phòng < 6 đơn:
  ///    - Nếu có ít nhất 1 đơn 'Chắc chắn ăn': giữ đơn 'Chắc chắn ăn', hủy + hoàn tiền đơn 'Đảm bảo rẻ',
  ///      và TÍNH LẠI PhiShipThucTe theo số đơn giữ lại.
  ///    - Nếu toàn bộ là 'Đảm bảo rẻ': hủy tất cả + hoàn tiền, phòng -> 'Thất bại'.
  static CutOffOrderDecision danhGiaChotPhong(
    List<Map<String, dynamic>> donChoChot, {
    int phiShipGoc = phiShipMacDinh,
  }) {
    final goc = phiShipGoc > 0 ? phiShipGoc : phiShipMacDinh;

    if (donChoChot.isEmpty) {
      return CutOffOrderDecision(
        trangThaiPhong: 'Thất bại',
        trangThaiBep: null,
        donGiuLai: const [],
        donHuyHoanTien: const [],
        phiShipThucTeSauChot: goc,
      );
    }

    // Đủ >= 6 người => đạt Freeship 0đ, thỏa mãn điều kiện của cả "Đảm bảo rẻ" lẫn "Chắc chắn ăn"
    if (donChoChot.length >= nguongFreeship) {
      return CutOffOrderDecision(
        trangThaiPhong: 'Thành công',
        trangThaiBep: 'Đang chuẩn bị',
        donGiuLai: List<Map<String, dynamic>>.from(donChoChot),
        donHuyHoanTien: const [],
        phiShipThucTeSauChot: 0,
      );
    }

    final donChacChanAn = <Map<String, dynamic>>[];
    final donDamBaoRe = <Map<String, dynamic>>[];

    for (final d in donChoChot) {
      final luaChon =
          (d['LuaChonCaiDat'] ?? d['luaChonCaiDat'] ?? 'Chắc chắn ăn').toString().trim();
      if (luaChon == 'Đảm bảo rẻ') {
        donDamBaoRe.add(d);
      } else {
        donChacChanAn.add(d);
      }
    }

    if (donChacChanAn.isNotEmpty) {
      final phiShipMoi = tinhPhiShipThucTe(goc, donChacChanAn.length);
      return CutOffOrderDecision(
        trangThaiPhong: 'Thành công',
        trangThaiBep: 'Đang chuẩn bị',
        donGiuLai: donChacChanAn,
        donHuyHoanTien: donDamBaoRe,
        phiShipThucTeSauChot: phiShipMoi,
      );
    }

    return CutOffOrderDecision(
      trangThaiPhong: 'Thất bại',
      trangThaiBep: null,
      donGiuLai: const [],
      donHuyHoanTien: donDamBaoRe,
      phiShipThucTeSauChot: goc,
    );
  }
}
