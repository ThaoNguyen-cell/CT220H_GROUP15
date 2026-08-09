import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';

/// Service tự động chốt đơn trên Firestore Cloud khi mốc 10:00 AM được kích hoạt
class CutOffService {
  CutOffService._();

  static bool _isProcessing = false;

  /// Khởi tạo listener tự động theo dõi mốc 10:00 AM để chốt Firestore
  static void initAutoCutoffListener() {
    TimeHelper.timeNotifier.addListener(() {
      if (TimeHelper.daQua10h) {
        kiemTraVaChotDonFirestore();
      }
    });
    // Gọi thử 1 lần khi khởi tạo
    if (TimeHelper.daQua10h) {
      kiemTraVaChotDonFirestore();
    }
  }

  /// Tự động duyệt & chốt các phòng/đơn trên Firestore khi qua 10:00 AM
  static Future<void> kiemTraVaChotDonFirestore() async {
    if (!FirebaseCoreService.isInitialized || _isProcessing) return;
    if (!TimeHelper.daQua10h) return;

    _isProcessing = true;
    try {
      final db = FirebaseFirestore.instance;

      // 1. Cập nhật tất cả phòng gom đang gom -> 'Thành công'
      final roomSnap = await db.collection('rooms').get();
      if (roomSnap.docs.isNotEmpty) {
        final batch = db.batch();
        int roomCount = 0;
        for (var doc in roomSnap.docs) {
          final data = doc.data();
          final status = data['TrangThaiPhong'] ?? data['trangThaiPhong'] ?? data['trangThai'] ?? '';
          if (status == 'Đang gom' || status == 'Chờ chốt') {
            batch.update(doc.reference, {
              'TrangThaiPhong': 'Thành công',
              'trangThaiPhong': 'Thành công',
              'TrangThaiBep': 'Đang chuẩn bị',
              'trangThaiBep': 'Đang chuẩn bị',
              'ThoiGianChot': TimeHelper.now.toIso8601String(),
            });
            roomCount++;
          }
        }
        if (roomCount > 0) {
          await batch.commit();
          print('✅ [CutOffService] Đã tự động chốt $roomCount phòng gom trên Firestore sang "Thành công"!');
        }
      }

      // 2. Cập nhật tất cả đơn hàng đang gom -> 'Đang giao'
      // Lưu ý: Trạng thái 'Thành công' CHỈ được đặt sau khi tài xế xác nhận PIN giao tận tay.
      // Sau cutoff 10h, đơn chuyển sang 'Đang giao' để tài xế biết cần đi giao.
      final orderSnap = await db.collection('orders').get();
      if (orderSnap.docs.isNotEmpty) {
        final batch = db.batch();
        int orderCount = 0;
        for (var doc in orderSnap.docs) {
          final data = doc.data();
          final status = data['TrangThaiDonHang'] ?? data['trangThaiDonHang'] ?? data['trangThai'] ?? '';
          if (status == 'Chờ chốt' || status == 'Đang gom') {
            batch.update(doc.reference, {
              'TrangThaiDonHang': 'Đang giao',
              'trangThaiDonHang': 'Đang giao',
              'ThoiGianChot': TimeHelper.now.toIso8601String(),
            });
            orderCount++;
          }
        }
        if (orderCount > 0) {
          await batch.commit();
          print('✅ [CutOffService] Đã chuyển $orderCount đơn hàng trên Firestore sang "Đang giao" (chờ tài xế giao tận tay)!');
        }
      }
    } catch (e) {
      print('⚠️ Lỗi kiemTraVaChotDonFirestore: $e');
    } finally {
      _isProcessing = false;
    }
  }
}
