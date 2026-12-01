import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/wallet_transaction_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';
import 'package:shared/test/mock_data.dart';
import '../auth/login_controller.dart';
import '../checkout/payment_controller.dart';

/// Kết quả hủy đơn hàng chủ động trước giờ chốt 10:00 AM (CR-PER03)
class CancelOrderResult {
  final bool success;
  final String message;
  final int soTienHoan;

  const CancelOrderResult({
    required this.success,
    required this.message,
    this.soTienHoan = 0,
  });
}

/// Controller: Lấy lịch sử đơn hàng & Hủy đơn chủ động trước giờ chốt (CR-COR02, CR-PER03)
class OrderHistoryController {
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  bool isUsingOfflineFallback = false;

  /// Lấy tất cả đơn hàng của user hiện tại (Firestore + fallback ngoại tuyến - CR-COR02)
  Future<List<OrderModel>> layLichSuDonHang() async {
    final user = LoginController.currentUser;
    if (user == null) return [];

    if (!FirebaseCoreService.isInitialized) {
      isUsingOfflineFallback = true;
      final offlineOrders = List<OrderModel>.from(
        MockData.getOrdersByUser(user.maKhachHang),
      );
      offlineOrders.sort((a, b) => b.thoiGianDat.compareTo(a.thoiGianDat));
      return offlineOrders;
    }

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

      isUsingOfflineFallback = false;
      final orders = docMap.values
          .map((doc) => OrderModel.fromJson({...doc.data() as Map<String, dynamic>, 'MaDonHang': doc.id}))
          .toList();

      orders.sort((a, b) => b.thoiGianDat.compareTo(a.thoiGianDat));
      return orders;
    } catch (e) {
      print('❌ Lỗi layLichSuDonHang Firestore (chuyển sang fallback): $e');
      isUsingOfflineFallback = true;
      final offlineOrders = List<OrderModel>.from(
        MockData.getOrdersByUser(user.maKhachHang),
      );
      offlineOrders.sort((a, b) => b.thoiGianDat.compareTo(a.thoiGianDat));
      return offlineOrders;
    }
  }

  /// Lọc đơn theo trạng thái (hỗ trợ tab Đã hủy gồm hủy tự động & hủy bởi khách - CR-COR02/CR-PER03)
  List<OrderModel> locTheoTrangThai(
      List<OrderModel> orders, String trangThai) {
    if (trangThai == 'Tất cả') return orders;
    if (trangThai == 'Thành công') {
      return orders
          .where((o) =>
              o.trangThaiDonHang == 'Thành công' ||
              o.trangThaiDonHang == 'Đã giao')
          .toList();
    }
    if (trangThai == 'Đã hủy') {
      return orders
          .where((o) =>
              o.trangThaiDonHang == 'Đã hủy tự động' ||
              o.trangThaiDonHang == 'Đã hủy bởi khách')
          .toList();
    }
    return orders.where((o) => o.trangThaiDonHang == trangThai).toList();
  }

  /// Kiểm tra một đơn có đủ điều kiện hủy chủ động hay không (CR-PER03)
  static bool coTheHuyDon(OrderModel order) {
    return order.trangThaiDonHang == 'Chờ chốt' && TimeHelper.truocGioChot;
  }

  /// Hủy đơn hàng chủ động trước 10:00 AM, hoàn 100% tiền tạm khóa vào ví và cập nhật lại phòng gom (CR-PER03)
  Future<CancelOrderResult> huyDonTruocGioChot(OrderModel order) async {
    if (order.trangThaiDonHang != 'Chờ chốt') {
      return const CancelOrderResult(
        success: false,
        message: 'Chỉ có thể hủy đơn hàng đang ở trạng thái "Chờ chốt".',
      );
    }
    if (!TimeHelper.truocGioChot) {
      return const CancelOrderResult(
        success: false,
        message: 'Đã quá giờ chốt đơn 10:00 sáng, không thể hủy đơn!',
      );
    }

    final user = LoginController.currentUser;
    if (user == null || user.maKhachHang != order.maKhachHang) {
      return const CancelOrderResult(
        success: false,
        message: 'Không xác thực được chủ sở hữu đơn hàng.',
      );
    }

    final now = TimeHelper.now;
    final nowStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')} - '
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
    final itemsCount = order.danhSachMonAn.fold<int>(0, (s, i) => s + i.soLuong);

    // Chế độ Offline / Mock
    if (!FirebaseCoreService.isInitialized) {
      final orderIdx = MockData.mockOrders.indexWhere((o) => o.maDonHang == order.maDonHang);
      if (orderIdx < 0) {
        return const CancelOrderResult(
          success: false,
          message: 'Không tìm thấy đơn hàng để hủy.',
        );
      }

      MockData.mockOrders[orderIdx] = order.copyWith(trangThaiDonHang: 'Đã hủy bởi khách');

      // Cập nhật phòng gom & tính lại phí ship cho đơn còn lại
      final roomIdx = MockData.mockRooms.indexWhere((r) => r.maPhong == order.maPhong);
      int remainingMembers = 0;
      if (roomIdx >= 0) {
        final room = MockData.mockRooms[roomIdx];
        remainingMembers = (room.soThanhVien - 1).clamp(0, 999);
        final newItems = (room.tongSoMon - itemsCount).clamp(0, 9999);
        MockData.mockRooms[roomIdx] = room.copyWith(
          soThanhVien: remainingMembers,
          tongSoMon: newItems,
        );
      }
      if (remainingMembers > 0) {
        final newShip = PaymentController.tinhPhiShipThucTe(order.phiShipGoc, remainingMembers);
        for (int i = 0; i < MockData.mockOrders.length; i++) {
          if (MockData.mockOrders[i].maPhong == order.maPhong &&
              MockData.mockOrders[i].trangThaiDonHang == 'Chờ chốt') {
            MockData.mockOrders[i] = MockData.mockOrders[i].copyWith(phiShipThucTe: newShip);
          }
        }
      }

      // Hoàn tiền 100% vào ví
      final updatedUser = user.copyWith(soDuVi: user.soDuVi + order.soTienTamKhoa);
      LoginController.currentUser = updatedUser;
      final uIdx = MockData.mockUsers.indexWhere((u) => u.maKhachHang == user.maKhachHang);
      if (uIdx >= 0) MockData.mockUsers[uIdx] = updatedUser;

      MockData.mockWalletTransactions.insert(
        0,
        WalletTransactionModel(
          maGiaoDich: 'TX_CANCEL_${DateTime.now().millisecondsSinceEpoch}',
          maKhachHang: user.maKhachHang,
          loaiGiaoDich: 'hoan_tien_huy_don',
          soTien: order.soTienTamKhoa.toDouble(),
          noiDung: 'Hoàn tiền hủy đơn chủ động (${order.tenQuan})',
          thoiGian: nowStr,
          maDonHang: order.maDonHang,
        ),
      );

      return CancelOrderResult(
        success: true,
        message: 'Đã hủy đơn và hoàn ${TimeHelper.formatVND(order.soTienTamKhoa)} vào ví!',
        soTienHoan: order.soTienTamKhoa,
      );
    }

    // Chế độ Online Firestore Atomic Transaction
    try {
      final orderRef = _db.collection('orders').doc(order.maDonHang);
      final userRef = _db.collection('users').doc(user.maKhachHang);
      final roomRef = _db.collection('rooms').doc(order.maPhong);
      int remainingMembers = 0;

      await _db.runTransaction((tx) async {
        final orderSnap = await tx.get(orderRef);
        final userSnap = await tx.get(userRef);
        final roomSnap = await tx.get(roomRef);

        if (!orderSnap.exists) {
          throw Exception('Đơn hàng không tồn tại trên hệ thống.');
        }
        final currentStatus =
            (orderSnap.data()?['TrangThaiDonHang'] ?? orderSnap.data()?['trangThaiDonHang'] ?? '')
                .toString();
        if (currentStatus != 'Chờ chốt') {
          throw Exception('Đơn hàng đã chuyển trạng thái ($currentStatus), không thể hủy.');
        }

        // 1. Đổi trạng thái đơn
        tx.update(orderRef, {
          'TrangThaiDonHang': 'Đã hủy bởi khách',
          'trangThaiDonHang': 'Đã hủy bởi khách',
          'ThoiGianHuy': now.toIso8601String(),
        });

        // 2. Hoàn 100% số tiền tạm khóa vào ví khách hàng
        if (userSnap.exists) {
          final currBal = ((userSnap.data()?['SoDuVi'] ?? 0.0) as num).toDouble();
          tx.update(userRef, {'SoDuVi': currBal + order.soTienTamKhoa});
        }

        // 3. Giảm số thành viên và tổng món của phòng gom
        if (roomSnap.exists) {
          final rData = roomSnap.data()!;
          final currMem = (rData['SoThanhVien'] ?? rData['soThanhVien'] ?? 1) as int;
          final currMon = (rData['TongSoMon'] ?? rData['tongSoMon'] ?? itemsCount) as int;
          remainingMembers = (currMem - 1).clamp(0, 999);
          final newMon = (currMon - itemsCount).clamp(0, 9999);
          tx.update(roomRef, {
            'SoThanhVien': remainingMembers,
            'soThanhVien': remainingMembers,
            'TongSoMon': newMon,
            'tongSoMon': newMon,
          });
        }
      });

      // Tính lại phí ship cho các đơn còn lại trong phòng (chia lô ≤ 450)
      if (remainingMembers > 0) {
        final newShip = PaymentController.tinhPhiShipThucTe(order.phiShipGoc, remainingMembers);
        final snap = await _db
            .collection('orders')
            .where('MaPhong', isEqualTo: order.maPhong)
            .where('TrangThaiDonHang', isEqualTo: 'Chờ chốt')
            .get();
        for (final chunk in PaymentController.chiaLoCapNhat(snap.docs)) {
          final batch = _db.batch();
          for (final d in chunk) {
            batch.update(d.reference, {
              'PhiShipThucTe': newShip,
              'phiShipThucTe': newShip,
            });
          }
          await batch.commit();
        }
      }

      // Ghi nhật ký giao dịch hoàn tiền ví
      final txRef = _db
          .collection('wallet_transactions')
          .doc('TX_CANCEL_${DateTime.now().millisecondsSinceEpoch}');
      await txRef.set({
        'maGiaoDich': txRef.id,
        'maKhachHang': user.maKhachHang,
        'loaiGiaoDich': 'hoan_tien_huy_don',
        'soTien': order.soTienTamKhoa,
        'noiDung': 'Hoàn tiền hủy đơn chủ động (${order.tenQuan})',
        'thoiGian': nowStr,
        'maDonHang': order.maDonHang,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Đồng bộ trạng thái local & MockData
      final updatedUser = user.copyWith(soDuVi: user.soDuVi + order.soTienTamKhoa);
      LoginController.currentUser = updatedUser;
      MockData.mockWalletTransactions.insert(
        0,
        WalletTransactionModel(
          maGiaoDich: txRef.id,
          maKhachHang: user.maKhachHang,
          loaiGiaoDich: 'hoan_tien_huy_don',
          soTien: order.soTienTamKhoa.toDouble(),
          noiDung: 'Hoàn tiền hủy đơn chủ động (${order.tenQuan})',
          thoiGian: nowStr,
          maDonHang: order.maDonHang,
        ),
      );

      return CancelOrderResult(
        success: true,
        message: 'Đã hủy đơn và hoàn ${TimeHelper.formatVND(order.soTienTamKhoa)} vào ví!',
        soTienHoan: order.soTienTamKhoa,
      );
    } catch (e) {
      print('❌ Lỗi huyDonTruocGioChot Firestore: $e');
      return CancelOrderResult(
        success: false,
        message: 'Không thể hủy đơn: $e',
      );
    }
  }
}
