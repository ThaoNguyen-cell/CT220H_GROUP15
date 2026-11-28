import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/services/cutoff_policy.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';

/// Service tự động chốt đơn trên Firestore Cloud khi mốc 10:00 AM được kích hoạt.
/// CR-COR01: Đảm bảo toàn vẹn tất toán tài chính, lũy đẳng (idempotency) và an toàn tương tranh
/// khi 3 ứng dụng (app_user, app_driver, app_merchant) cùng gọi tiến trình chốt đơn lúc 10:00 AM.
class CutOffService {
  CutOffService._();

  static bool _isProcessing = false;

  /// Khởi tạo listener tự động theo dõi mốc 10:00 AM để chốt Firestore.
  /// LƯU Ý: KHÔNG gọi ngay khi init vì customOffset chưa được load từ Firestore.
  static void initAutoCutoffListener() {
    TimeHelper.timeNotifier.addListener(() {
      if (TimeHelper.daQua10h) {
        kiemTraVaChotDonFirestore();
      }
    });
  }

  /// Tự động duyệt & chốt các phòng/đơn thuộc phiên hôm nay trên Firestore khi qua 10:00 AM.
  /// Giữ nguyên chữ ký hàm để tương thích 100% với app_driver và app_merchant.
  static Future<void> kiemTraVaChotDonFirestore() async {
    if (!FirebaseCoreService.isInitialized || _isProcessing) return;
    if (!TimeHelper.daQua10h) return;

    _isProcessing = true;
    try {
      final db = FirebaseFirestore.instance;
      final ngayHienTai = TimeHelper.layNgayPhienHienTai();

      // CR-COR01: Truy vấn có điều kiện (indexed query) thay vì full-collection scan toàn bộ lịch sử rooms
      const activeStatuses = ['Đang gom', 'Chờ chốt'];
      final roomSnap1 = await db
          .collection('rooms')
          .where('TrangThaiPhong', whereIn: activeStatuses)
          .get();
      final roomSnap2 = await db
          .collection('rooms')
          .where('trangThaiPhong', whereIn: activeStatuses)
          .get();

      final Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> uniqueRoomDocs = {};
      for (final d in roomSnap1.docs) {
        uniqueRoomDocs[d.id] = d;
      }
      for (final d in roomSnap2.docs) {
        uniqueRoomDocs[d.id] = d;
      }
      if (uniqueRoomDocs.isEmpty) return;

      // Chỉ chốt các phòng của phiên hôm nay (hoặc phiên cũ chưa đóng), KHÔNG chốt nhầm phòng đặt trước ngày mai
      final phongCanXuLy = uniqueRoomDocs.values.where((doc) {
        final data = doc.data();
        final maPhongChinh = (data['MaPhongChinh'] ?? data['maPhongChinh'] ?? '').toString().trim();
        if (maPhongChinh.isNotEmpty) return false; // Bỏ qua phòng phụ đã được gộp
        final ngay = (data['NgayGiao'] ?? data['ngayGiao'] ?? '').toString().trim();
        return ngay.isEmpty || ngay.compareTo(ngayHienTai) <= 0;
      }).toList();

      if (phongCanXuLy.isEmpty) return;

      print('⏰ [CutOffService] Xử lý ${phongCanXuLy.length} phòng đang gom lúc 10:00...');

      for (final phongDoc in phongCanXuLy) {
        final maPhong = phongDoc.id;

        // Lấy tất cả đơn trong phòng (hỗ trợ song song MaPhong/maPhong)
        final orderSnap = await db
            .collection('orders')
            .where('MaPhong', isEqualTo: maPhong)
            .get();
        final orderSnap2 = await db
            .collection('orders')
            .where('maPhong', isEqualTo: maPhong)
            .get();

        final Map<String, Map<String, dynamic>> allOrderDocs = {};
        for (final d in orderSnap.docs) {
          allOrderDocs[d.id] = {...d.data(), 'MaDonHang': d.id, '_ref': d.reference};
        }
        for (final d in orderSnap2.docs) {
          allOrderDocs[d.id] = {...d.data(), 'MaDonHang': d.id, '_ref': d.reference};
        }

        final donChoChot = allOrderDocs.values.where((d) {
          final st = (d['TrangThaiDonHang'] ?? d['trangThaiDonHang'] ?? '').toString().trim();
          return st == 'Chờ chốt' || st == 'Đang gom';
        }).toList();

        // Lấy phí ship gốc đại diện của phòng (mặc định 30.000đ)
        int phiShipGoc = CutOffPolicy.phiShipMacDinh;
        if (donChoChot.isNotEmpty) {
          final rawShip = donChoChot.first['PhiShipGoc'] ?? donChoChot.first['phiShipGoc'];
          if (rawShip is num && rawShip > 0) phiShipGoc = rawShip.toInt();
        }

        // CR-COR01: Áp dụng chính sách chốt đơn chuẩn hóa
        final decision = CutOffPolicy.danhGiaChotPhong(
          donChoChot,
          phiShipGoc: phiShipGoc,
        );
        final thoiGianChotIso = TimeHelper.now.toIso8601String();
        final roomRef = db.collection('rooms').doc(maPhong);

        // 1. Hủy và hoàn tiền NGUYÊN TỬ + LŨY ĐẲNG từng đơn bị hủy trước khi chốt trạng thái phòng
        for (final don in decision.donHuyHoanTien) {
          await _huyVaHoanTienNguyenTu(db, don, thoiGianChotIso);
        }

        // 2. Cập nhật trạng thái phòng & tính lại PhiShipThucTe cho toàn bộ đơn được giữ lại (chia lô <= 450 ops)
        if (decision.phongThanhCong) {
          await roomRef.update({
            'TrangThaiPhong': decision.trangThaiPhong,
            'trangThaiPhong': decision.trangThaiPhong,
            'TrangThaiBep': decision.trangThaiBep,
            'trangThaiBep': decision.trangThaiBep,
            'SoThanhVien': decision.donGiuLai.length,
            'soThanhVien': decision.donGiuLai.length,
            'ThoiGianChot': thoiGianChotIso,
          });

          final orderChunks = CutOffPolicy.chiaLo(decision.donGiuLai);
          for (final chunk in orderChunks) {
            final batch = db.batch();
            for (final don in chunk) {
              final ref = don['_ref'] as DocumentReference;
              final gocDon = (don['PhiShipGoc'] ?? don['phiShipGoc']) is num
                  ? ((don['PhiShipGoc'] ?? don['phiShipGoc']) as num).toInt()
                  : phiShipGoc;
              final phiShipDon =
                  CutOffPolicy.tinhPhiShipThucTe(gocDon, decision.donGiuLai.length);
              batch.update(ref, {
                'TrangThaiDonHang': 'Đang giao',
                'trangThaiDonHang': 'Đang giao',
                'PhiShipThucTe': phiShipDon,
                'phiShipThucTe': phiShipDon,
                'ThoiGianChot': thoiGianChotIso,
              });
            }
            await batch.commit();
          }

          print(
            '✅ [CutOffService] Phòng $maPhong: THÀNH CÔNG '
            '(${decision.donGiuLai.length} đơn giao, phiShip=${decision.phiShipThucTeSauChot}đ, '
            '${decision.donHuyHoanTien.length} đơn hủy hoàn tiền)',
          );
        } else {
          // Phòng thất bại (gồm cả phòng 0 đơn chờ chốt — CR-COR01 tránh đẩy phòng ma xuống bếp)
          await roomRef.update({
            'TrangThaiPhong': 'Thất bại',
            'trangThaiPhong': 'Thất bại',
            'SoThanhVien': 0,
            'soThanhVien': 0,
            'ThoiGianChot': thoiGianChotIso,
          });
          print(
            '❌ [CutOffService] Phòng $maPhong: THẤT BẠI '
            '(${decision.donHuyHoanTien.length} đơn đã hủy & hoàn tiền nguyên tử)',
          );
        }
      }
    } catch (e) {
      print('⚠️ Lỗi kiemTraVaChotDonFirestore: $e');
    } finally {
      _isProcessing = false;
    }
  }

  /// Hủy đơn và hoàn 100% tiền tạm khóa vào ví trong MỘT Firestore Transaction nguyên tử (CR-COR01).
  /// Kiểm tra kép trạng thái đơn + cờ `DaHoanTien` + mã giao dịch xác định `TX_HOAN_DAMBAORE_<maDon>`
  /// để chống hoàn tiền trùng (double-refund) khi nhiều thiết bị/app cùng chốt đơn lúc 10:00 AM.
  static Future<bool> _huyVaHoanTienNguyenTu(
    FirebaseFirestore db,
    Map<String, dynamic> don,
    String thoiGianChotIso,
  ) async {
    final maDon = (don['MaDonHang'] ?? don['maDonHang'] ?? '').toString().trim();
    final maKhach = (don['MaKhachHang'] ?? don['maKhachHang'] ?? '').toString().trim();
    final rawTamKhoa = don['SoTienTamKhoa'] ?? don['soTienTamKhoa'] ?? 0;
    final soTienTamKhoa = rawTamKhoa is num ? rawTamKhoa.toDouble() : 0.0;

    if (maDon.isEmpty) return false;

    final orderRef = (don['_ref'] as DocumentReference?) ?? db.collection('orders').doc(maDon);
    final txId = CutOffPolicy.taoMaGiaoDichHoanTien(maDon);
    final walletTxRef = db.collection('wallet_transactions').doc(txId);

    try {
      final now = TimeHelper.now;
      final nowStr =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')} - '
          '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';

      bool refunded = false;
      await db.runTransaction((transaction) async {
        final orderSnap = await transaction.get(orderRef);
        if (!orderSnap.exists) return;

        final orderData = orderSnap.data() as Map<String, dynamic>? ?? {};
        final currentStatus =
            (orderData['TrangThaiDonHang'] ?? orderData['trangThaiDonHang'] ?? '').toString().trim();
        final daHoanTien = orderData['DaHoanTien'] == true;

        // Chốt chặn idempotency #1: đơn không còn ở trạng thái chờ chốt hoặc đã hoàn tiền
        if (daHoanTien || (currentStatus != 'Chờ chốt' && currentStatus != 'Đang gom')) {
          return;
        }

        // Chốt chặn idempotency #2: giao dịch hoàn tiền xác định đã tồn tại
        final existingTxSnap = await transaction.get(walletTxRef);
        if (existingTxSnap.exists) {
          transaction.update(orderRef, {
            'TrangThaiDonHang': 'Đã hủy tự động',
            'trangThaiDonHang': 'Đã hủy tự động',
            'DaHoanTien': true,
            'ThoiGianChot': thoiGianChotIso,
          });
          return;
        }

        DocumentSnapshot<Map<String, dynamic>>? userSnap;
        DocumentReference<Map<String, dynamic>>? userRef;
        if (maKhach.isNotEmpty && soTienTamKhoa > 0) {
          userRef = db.collection('users').doc(maKhach);
          userSnap = await transaction.get(userRef);
        }

        // 1. Đánh dấu hủy đơn + gắn cờ hoàn tiền nguyên tử
        transaction.update(orderRef, {
          'TrangThaiDonHang': 'Đã hủy tự động',
          'trangThaiDonHang': 'Đã hủy tự động',
          'DaHoanTien': true,
          'ThoiGianHoanTien': thoiGianChotIso,
          'ThoiGianChot': thoiGianChotIso,
        });

        // 2. Cộng tiền ví và ghi sổ cái giao dịch với mã thống nhất 'hoan_tien_huy_don'
        if (userRef != null && userSnap != null && userSnap.exists && soTienTamKhoa > 0) {
          final userData = userSnap.data() ?? {};
          final rawBal = userData['SoDuVi'] ?? userData['soDuVi'];
          final currentBalance = rawBal is num ? rawBal.toDouble() : 0.0;
          final newBalance = currentBalance + soTienTamKhoa;

          transaction.update(userRef, {
            'SoDuVi': newBalance,
            'soDuVi': newBalance,
          });

          transaction.set(walletTxRef, {
            'maGiaoDich': txId,
            'maKhachHang': maKhach,
            'loaiGiaoDich': CutOffPolicy.loaiGiaoDichHoanHuy,
            'LoaiGiaoDich': CutOffPolicy.loaiGiaoDichHoanHuy,
            'soTien': soTienTamKhoa,
            'noiDung': 'Hoàn tiền đơn "Đảm bảo rẻ" (Phòng không đủ người)',
            'thoiGian': nowStr,
            'maDonHang': maDon,
            'createdAt': FieldValue.serverTimestamp(),
          });
          refunded = true;
        }
      });

      if (refunded) {
        print('  💰 Hoàn nguyên tử ${soTienTamKhoa.toInt()}đ vào ví $maKhach (đơn $maDon, $txId)');
      }
      return refunded;
    } catch (e) {
      print('  ⚠️ Lỗi _huyVaHoanTienNguyenTu ($maDon): $e');
      return false;
    }
  }
} // end class CutOffService
