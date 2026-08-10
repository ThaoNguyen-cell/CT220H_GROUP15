import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/services/cutoff_service.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';
import 'package:shared/test/mock_data.dart';

/// Controller: Xử lý danh sách chuyến và nhận chuyến từ Firestore
class TripPoolController {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Lấy danh sách phòng thành công chưa có tài xế nhận (chỉ hiển thị SAU MỐC 10:00 AM)
  Future<List<RoomModel>> layDanhSachPhongThanhCong() async {
    // 🛑 QUY TẮC GÔM ĐƠN: Trước 10:00 sáng (Chưa đến giờ chốt đơn)
    // → Tuyệt đối KHÔNG hiển thị bất kỳ chuyến xe nào trên Driver App
    if (!TimeHelper.daQua10h) {
      return [];
    }

    if (!FirebaseCoreService.isInitialized) {
      return MockData.mockRooms
          .where((r) => r.trangThaiPhong == 'Thành công' && (r.maTaiXe == null || r.maTaiXe!.isEmpty) && !r.laPhongPhu)
          .toList();
    }

    try {
      // 1. Tự động kích hoạt CutOffService để chốt tất cả phòng đang gom trên Firestore
      await CutOffService.kiemTraVaChotDonFirestore();

      // 2. Lấy tất cả phòng chốt Thành công chưa có tài xế nhận (tìm cả TrangThaiPhong và trangThaiPhong)
      final snap1 = await _db
          .collection('rooms')
          .where('TrangThaiPhong', isEqualTo: 'Thành công')
          .get();

      final snap2 = await _db
          .collection('rooms')
          .where('trangThaiPhong', isEqualTo: 'Thành công')
          .get();

      final Map<String, DocumentSnapshot> docMap = {};
      for (var d in snap1.docs) docMap[d.id] = d;
      for (var d in snap2.docs) docMap[d.id] = d;

      final allRooms = docMap.values
          .map((doc) => RoomModel.fromJson({...doc.data() as Map<String, dynamic>, 'MaPhong': doc.id}))
          .toList();

      // Lọc các phòng chưa có tài xế VÀ KHÔNG PHẢI là phòng phụ (có maPhongChinh / laPhongPhu)
      return allRooms.where((room) {
        final hasDriver = room.maTaiXe != null && room.maTaiXe!.trim().isNotEmpty;
        final isSecondaryRoom = room.laPhongPhu ||
            (room.maPhongChinh != null && room.maPhongChinh!.trim().isNotEmpty);
        return !hasDriver && !isSecondaryRoom;
      }).toList();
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

        // Cập nhật tài xế + đổi trạng thái phòng sang "Đang giao"
        transaction.update(roomRef, {
          'MaTaiXe': maTaiXe,
          'maTaiXe': maTaiXe,
          'TenTaiXe': tenTaiXe,
          'tenTaiXe': tenTaiXe,
          'TrangThaiPhong': 'Đang giao',
          'trangThaiPhong': 'Đang giao',
          'ThoiGianNhanChuyen': DateTime.now().toIso8601String(),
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
            final data = doc.data() as Map<String, dynamic>;
            final curStatus = (data['TrangThaiDonHang'] ?? data['trangThaiDonHang'] ?? '').toString();
            // Chỉ chuyển sang "Đang giao" nếu đơn chưa ở trạng thái cuối (Thành công / Đã hủy)
            if (curStatus != 'Thành công' && curStatus != 'Đã hủy tự động') {
              batch.update(doc.reference, {
                'MaTaiXe': maTaiXe,
                'maTaiXe': maTaiXe,
                'TenTaiXe': tenTaiXe,
                'tenTaiXe': tenTaiXe,
                'TrangThaiDonHang': 'Đang giao',
                'trangThaiDonHang': 'Đang giao',
              });
            }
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
