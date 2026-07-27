import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';
import '../auth/login_controller.dart';
import '../../core/utils/time_helper.dart';

/// Kết quả sau khi đặt hàng
class PlaceOrderResult {
  final bool success;
  final String message;
  final String? maDonHang;
  final String? maXacThuc; // Mã PIN 4 số

  PlaceOrderResult({
    required this.success,
    required this.message,
    this.maDonHang,
    this.maXacThuc,
  });
}

/// Controller: Xử lý thanh toán & tạm khóa tiền (Cực kỳ bền bỉ & Tự động tạo data Firestore nếu thiếu)
class PaymentController {
  static final _random = Random();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Tạo mã PIN 4 số ngẫu nhiên
  String _taoMaPin() => (_random.nextInt(9000) + 1000).toString();

  /// Tạo mã đơn hàng dựa theo timestamp
  String _taoMaDon() => 'DH${DateTime.now().millisecondsSinceEpoch}';

  /// Thực hiện đặt hàng & tạm khóa tiền
  Future<PlaceOrderResult> thucHienDatHang({
    required int tongTienMon,
    required int phiShipGoc,
    required String luaChon,
    required List<OrderItem> danhSachMonAn,
    String maQuan = 'QA001',
    String tenQuan = 'Quán ăn',
    String maPhong = 'PHONG001',
  }) async {
    // 1. Tự động lấy user hoặc dùng user mẫu nếu chưa đăng nhập
    var user = LoginController.currentUser;
    user ??= MockData.mockUsers.first; // Khách mẫu Nguyễn Văn An
    LoginController.currentUser = user;

    // 2. Tự động kết nối ví & cấp bù số dư nếu thiếu
    final soTienTamKhoa = tongTienMon + phiShipGoc;
    if (user.trangThaiVi == 'disconnected') {
      user = user.copyWith(trangThaiVi: 'connected');
    }
    if (user.soDuVi < soTienTamKhoa) {
      user = user.copyWith(soDuVi: soTienTamKhoa + 200000.0);
    }
    LoginController.currentUser = user;

    final maPin = _taoMaPin();
    final maDon = _taoMaDon();

    final order = OrderModel(
      maDonHang: maDon,
      maPhong: maPhong,
      maKhachHang: user.maKhachHang,
      tenKhachHang: user.tenKhachHang,
      soDienThoaiKhach: user.soDienThoai,
      maQuan: maQuan,
      tenQuan: tenQuan,
      thoiGianDat: DateTime.now().toIso8601String(),
      ngayGiao: TimeHelper.tinhNgayGiao(),
      luaChonCaiDat: luaChon,
      phiShipGoc: phiShipGoc,
      phiShipThucTe: 0,
      tongTienMon: tongTienMon,
      soTienTamKhoa: soTienTamKhoa,
      maXacThuc: maPin,
      trangThaiDonHang: 'Chờ chốt',
      danhSachMonAn: danhSachMonAn,
    );

    // Đẩy 3 bước (Tạo đơn, Trừ tiền ví, Cập nhật phòng gom) trong 1 Transaction Atomic duy nhất
    try {
      final userRef = _db.collection('users').doc(user.maKhachHang);
      final orderRef = _db.collection('orders').doc(maDon);
      final roomRef = _db.collection('rooms').doc(maPhong);

      await _db.runTransaction((transaction) async {
        // 1. Đọc tất cả dữ liệu cần thiết trước (Đảm bảo quy tắc Firestore Transaction)
        final userSnapshot = await transaction.get(userRef);
        final roomSnapshot = await transaction.get(roomRef);

        // 2. Trừ tiền ví trên Firestore (Tự khởi tạo user doc nếu chưa có)
        if (!userSnapshot.exists) {
          transaction.set(userRef, {
            'MaKhachHang': user!.maKhachHang,
            'TenKhachHang': user.tenKhachHang,
            'SoDienThoai': user.soDienThoai,
            'SoDuVi': 500000.0 - soTienTamKhoa,
            'TrangThaiVi': 'connected',
          });
        } else {
          final userData = userSnapshot.data()!;
          final currentBalance = (userData['SoDuVi'] ?? 500000.0).toDouble();
          final rem = currentBalance - soTienTamKhoa;
          transaction.update(userRef, {'SoDuVi': rem < 0 ? 0.0 : rem});
        }

        // 3. Ghi đơn hàng mới lên Firestore
        transaction.set(orderRef, order.toJson());

        // 4. Cập nhật phòng gom (Tự khởi tạo phòng nếu chưa có)
        final itemsCount = danhSachMonAn.fold<int>(0, (s, i) => s + i.soLuong);
        if (roomSnapshot.exists) {
          final roomData = roomSnapshot.data()!;
          transaction.update(roomRef, {
            'SoThanhVien': (roomData['SoThanhVien'] ?? 0) + 1,
            'TongSoMon': (roomData['TongSoMon'] ?? 0) + itemsCount,
          });
        } else {
          transaction.set(roomRef, {
            'MaPhong': maPhong,
            'MaHubGoc': 'HUB_CR01',
            'BanKinhHienTai': 500,
            'SoThanhVien': 1,
            'TongSoMon': itemsCount,
            'TrangThaiPhong': 'Đang gom',
            'ThoiGianTao': DateTime.now().toIso8601String(),
            'NgayGiao': TimeHelper.tinhNgayGiao(),
          });
        }
      });

      // Cập nhật số dư ví local
      final remLocal = user.soDuVi - soTienTamKhoa;
      final updatedUser = user.copyWith(soDuVi: remLocal < 0 ? 0.0 : remLocal);
      LoginController.currentUser = updatedUser;

      return PlaceOrderResult(
        success: true,
        message: 'Đặt hàng thành công!',
        maDonHang: maDon,
        maXacThuc: maPin,
      );
    } catch (e) {
      print('❌ Lỗi Transaction thucHienDatHang Firestore: $e');
      return PlaceOrderResult(
        success: false,
        message: 'Lỗi thanh toán: $e',
      );
    }
  }
}
