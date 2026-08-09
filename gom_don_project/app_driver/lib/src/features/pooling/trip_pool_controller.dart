import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/room_model.dart';

/// Controller: Xử lý danh sách chuyến và nhận chuyến từ Firestore
class TripPoolController {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Lấy danh sách phòng thành công chưa có tài xế nhận (sau 10:05)
  Future<List<RoomModel>> layDanhSachPhongThanhCong() async {
    try {
      final snapshot = await _db
          .collection('rooms')
          .where('TrangThaiPhong', isEqualTo: 'Thành công')
          .get();

      // Lọc các phòng chưa có MaTaiXe hoặc maTaiXe
      return snapshot.docs
          .where((doc) {
            final data = doc.data();
            final driver = data['MaTaiXe'] ?? data['maTaiXe'];
            return driver == null || driver.toString().trim().isEmpty;
          })
          .map((doc) => RoomModel.fromJson({...doc.data(), 'MaPhong': doc.id}))
          .toList();
    } catch (e) {
      print('Error layDanhSachPhongThanhCong: $e');
      return [];
    }
  }

  /// Tài xế bấm nhận chuyến → khóa phòng cho tài xế đó và cập nhật TẤT CẢ đơn hàng thuộc phòng
  Future<bool> nhanChuyen(String maPhong, String maTaiXe, String tenTaiXe) async {
    try {
      final roomRef = _db.collection('rooms').doc(maPhong);

      final success = await _db.runTransaction<bool>((transaction) async {
        final roomSnapshot = await transaction.get(roomRef);
        if (!roomSnapshot.exists) return false;

        final data = roomSnapshot.data();
        if (data == null) return false;

        // Kiểm tra xem đã có tài xế khác nhận chưa
        final currentDriver = data['MaTaiXe'] ?? data['maTaiXe'];
        if (currentDriver != null &&
            currentDriver.toString().trim().isNotEmpty &&
            currentDriver.toString().trim() != maTaiXe.trim()) {
          return false;
        }

        // Cập nhật tài xế cho phòng
        transaction.update(roomRef, {
          'MaTaiXe': maTaiXe,
          'maTaiXe': maTaiXe,
          'TenTaiXe': tenTaiXe,
          'tenTaiXe': tenTaiXe,
        });

        return true;
      });

      if (success) {
        // Cập nhật tài xế cho TẤT CẢ các đơn hàng thuộc phòng này (tìm cả MaPhong và maPhong)
        final snap1 = await _db
            .collection('orders')
            .where('MaPhong', isEqualTo: maPhong)
            .get();

        final snap2 = await _db
            .collection('orders')
            .where('maPhong', isEqualTo: maPhong)
            .get();

        final Map<String, DocumentSnapshot> docMap = {};
        for (var doc in snap1.docs) docMap[doc.id] = doc;
        for (var doc in snap2.docs) docMap[doc.id] = doc;

        if (docMap.isNotEmpty) {
          final batch = _db.batch();
          for (var doc in docMap.values) {
            batch.update(doc.reference, {
              'MaTaiXe': maTaiXe,
              'maTaiXe': maTaiXe,
              'TenTaiXe': tenTaiXe,
              'tenTaiXe': tenTaiXe,
            });
          }
          await batch.commit();
        }
        return true;
      }

      return false;
    } catch (e) {
      print('Error in nhanChuyen: $e');
      return false;
    }
  }
}
