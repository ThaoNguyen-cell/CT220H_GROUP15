import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/order_model.dart';
import '../auth/login_controller.dart';

/// Controller: Lấy lịch sử đơn hàng của user đang đăng nhập
class OrderHistoryController {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Lấy tất cả đơn hàng của user hiện tại thuần Firestore
  Future<List<OrderModel>> layLichSuDonHang() async {
    final user = LoginController.currentUser;
    if (user == null) return [];

    try {
      final snap1 = await _db
          .collection('orders')
          .where('MaKhachHang', isEqualTo: user.maKhachHang)
          .get()
          .timeout(const Duration(seconds: 5));

      final snap2 = await _db
          .collection('orders')
          .where('maKhachHang', isEqualTo: user.maKhachHang)
          .get()
          .timeout(const Duration(seconds: 5));

      final Map<String, QueryDocumentSnapshot> docMap = {};
      for (var d in snap1.docs) {
        docMap[d.id] = d;
      }
      for (var d in snap2.docs) {
        docMap[d.id] = d;
      }

      final orders = docMap.values
          .map((doc) => OrderModel.fromJson({...doc.data() as Map<String, dynamic>, 'MaDonHang': doc.id}))
          .toList();

      orders.sort((a, b) => b.thoiGianDat.compareTo(a.thoiGianDat));
      return orders;
    } catch (e) {
      print('❌ Lỗi layLichSuDonHang Firestore: $e');
      return [];
    }
  }

  /// Lọc đơn theo trạng thái
  List<OrderModel> locTheoTrangThai(
      List<OrderModel> orders, String trangThai) {
    if (trangThai == 'Tất cả') return orders;
    if (trangThai == 'Thành công') {
      return orders.where((o) => o.trangThaiDonHang == 'Thành công' || o.trangThaiDonHang == 'Đã giao').toList();
    }
    return orders.where((o) => o.trangThaiDonHang == trangThai).toList();
  }
}
