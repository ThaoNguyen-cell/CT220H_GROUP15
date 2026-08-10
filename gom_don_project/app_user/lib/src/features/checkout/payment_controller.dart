import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/wallet_transaction_model.dart';
import 'package:shared/test/mock_data.dart';
import '../auth/login_controller.dart';
import 'package:shared/services/time_helper.dart';
import '../../core/utils/room_merger_service.dart';
import '../home/home_controller.dart';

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

  /// Tính phí ship thực tế của mỗi đơn hàng dựa trên số lượng thành viên trong phòng gom:
  /// - Nếu >= 6 người (6-10 người) ➔ FREESHIP (Phí ship thực tế = 0đ)
  /// - Nếu 1 người ➔ Phí ship gốc (30,000đ)
  /// - Nếu 2-5 người ➔ Phí ship chia đều = round(phiShipGoc / soThanhVien)
  static int tinhPhiShipThucTe(int phiShipGoc, int soThanhVien) {
    if (soThanhVien >= 6) {
      return 0; // Freeship
    }
    if (soThanhVien <= 1) {
      return phiShipGoc; // 1 người trả đủ phí ship gốc
    }
    return (phiShipGoc / soThanhVien).round();
  }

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
    String maHub = 'HUB_CR01',
    String diaChiChiTiet = 'Số 154 Đường 3/2, Ninh Kiều, Cần Thơ',
  }) async {
    // 1. Tự động lấy user hoặc dùng user mẫu nếu chưa đăng nhập
    var user = LoginController.currentUser;
    user ??= MockData.mockUsers.first; // Khách mẫu Nguyễn Văn An
    LoginController.currentUser = user;

    final soTienTamKhoa = tongTienMon + phiShipGoc;

    // 2. Kiểm tra trạng thái ví & số dư thực tế (Không tự động nạp bù thêm)
    if (user.trangThaiVi == 'disconnected') {
      return PlaceOrderResult(
        success: false,
        message: 'Ví dịch vụ chưa được kết nối. Vui lòng vào mục Hồ sơ để kết nối ví!',
      );
    }

    if (user.soDuVi < soTienTamKhoa) {
      return PlaceOrderResult(
        success: false,
        message: 'Số dư ví không đủ để tạm khóa (${TimeHelper.formatVND(soTienTamKhoa)}). Số dư hiện tại: ${TimeHelper.formatVND(user.soDuVi.toInt())}.',
      );
    }

    final maPin = _taoMaPin();
    final maDon = _taoMaDon();

    final currentOperationalTime = TimeHelper.now;
    // Nếu thời gian vận hành >= 10h00, tự động gán thời gian đặt đơn hợp lý lúc 09:45 trước giờ chốt đơn của GomĐơn
    final orderTime = currentOperationalTime.hour >= 10
        ? DateTime(currentOperationalTime.year, currentOperationalTime.month, currentOperationalTime.day, 9, 45)
        : currentOperationalTime;

    final thoiGianDatStr = orderTime.toIso8601String();

    final order = OrderModel(
      maDonHang: maDon,
      maPhong: maPhong,
      maKhachHang: user.maKhachHang,
      tenKhachHang: user.tenKhachHang,
      soDienThoaiKhach: user.soDienThoai,
      diaChiChiTiet: diaChiChiTiet,
      maQuan: maQuan,
      tenQuan: tenQuan,
      thoiGianDat: thoiGianDatStr,
      ngayGiao: TimeHelper.tinhNgayGiao(),
      luaChonCaiDat: luaChon,
      phiShipGoc: phiShipGoc,
      phiShipThucTe: phiShipGoc, // Mặc định khi 1 người là full phiShipGoc
      tongTienMon: tongTienMon,
      soTienTamKhoa: soTienTamKhoa,
      maXacThuc: maPin,
      trangThaiDonHang: 'Chờ chốt',
      danhSachMonAn: danhSachMonAn,
    );

    int updatedMemberCount = 1;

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
            'SoDuVi': user.soDuVi - soTienTamKhoa,
            'TrangThaiVi': 'connected',
          });
        } else {
          final userData = userSnapshot.data()!;
          final currentBalance = (userData['SoDuVi'] ?? 500000.0).toDouble();
          final rem = currentBalance - soTienTamKhoa;
          if (rem < 0) {
            throw Exception('Số dư ví không đủ để thực hiện giao dịch này!');
          }
          transaction.update(userRef, {'SoDuVi': rem});
        }

        // 3. Cập nhật phòng gom (Tự khởi tạo phòng nếu chưa có)
        final itemsCount = danhSachMonAn.fold<int>(0, (s, i) => s + i.soLuong);
        if (roomSnapshot.exists) {
          final roomData = roomSnapshot.data()!;
          updatedMemberCount = (roomData['SoThanhVien'] ?? roomData['soThanhVien'] ?? 0) + 1;
          transaction.update(roomRef, {
            'MaQuan': maQuan,
            'maQuan': maQuan,
            'TenQuan': tenQuan,
            'tenQuan': tenQuan,
            'MaHubGoc': maHub,
            'maHubGoc': maHub,
            'SoThanhVien': updatedMemberCount,
            'soThanhVien': updatedMemberCount,
            'TongSoMon': (roomData['TongSoMon'] ?? roomData['tongSoMon'] ?? 0) + itemsCount,
            'tongSoMon': (roomData['TongSoMon'] ?? roomData['tongSoMon'] ?? 0) + itemsCount,
          });
        } else {
          updatedMemberCount = 1;
          transaction.set(roomRef, {
            'MaPhong': maPhong,
            'maPhong': maPhong,
            'MaHubGoc': maHub,
            'maHubGoc': maHub,
            'MaQuan': maQuan,
            'maQuan': maQuan,
            'TenQuan': tenQuan,
            'tenQuan': tenQuan,
            'BanKinhHienTai': 500,
            'banKinhHienTai': 500,
            'SoThanhVien': 1,
            'soThanhVien': 1,
            'TongSoMon': itemsCount,
            'tongSoMon': itemsCount,
            'TrangThaiPhong': 'Đang gom',
            'trangThaiPhong': 'Đang gom',
            'ThoiGianTao': DateTime.now().toIso8601String(),
            'thoiGianTao': DateTime.now().toIso8601String(),
            'NgayGiao': TimeHelper.tinhNgayGiao(),
            'ngayGiao': TimeHelper.tinhNgayGiao(),
          });
        }

        // 4. Tính phí ship thực tế theo số lượng thành viên thực tế (6+ người = Freeship = 0đ)
        final phiShipThucTe = tinhPhiShipThucTe(phiShipGoc, updatedMemberCount);
        final initialOrderMap = order.copyWith(phiShipThucTe: phiShipThucTe).toJson();
        initialOrderMap['PhiShipThucTe'] = phiShipThucTe;
        initialOrderMap['phiShipThucTe'] = phiShipThucTe;

        transaction.set(orderRef, initialOrderMap);
      });

      // Cập nhật lại phiShipThucTe cho toàn bộ đơn thuộc phòng này
      final phiShipCapNhat = tinhPhiShipThucTe(phiShipGoc, updatedMemberCount);
      final snap1 = await _db.collection('orders').where('MaPhong', isEqualTo: maPhong).get();
      final snap2 = await _db.collection('orders').where('maPhong', isEqualTo: maPhong).get();
      final Map<String, DocumentSnapshot> docMap = {};
      for (var d in snap1.docs) {
        docMap[d.id] = d;
      }
      for (var d in snap2.docs) {
        docMap[d.id] = d;
      }

      if (docMap.isNotEmpty) {
        final batch = _db.batch();
        for (var doc in docMap.values) {
          batch.update(doc.reference, {
            'PhiShipThucTe': phiShipCapNhat,
            'phiShipThucTe': phiShipCapNhat,
          });
        }
        await batch.commit();
      }

      // Ghi nhật ký giao dịch ví tạm khóa (wallet_transactions)
      final hh = orderTime.hour.toString().padLeft(2, '0');
      final mm = orderTime.minute.toString().padLeft(2, '0');
      final dd = orderTime.day.toString().padLeft(2, '0');
      final mo = orderTime.month.toString().padLeft(2, '0');
      final yyyy = orderTime.year;
      final nowStr = '$hh:$mm - $dd/$mo/$yyyy';
      final lockTxRef = _db.collection('wallet_transactions').doc('TX_LOCK_${DateTime.now().millisecondsSinceEpoch}');
      await lockTxRef.set({
        'maGiaoDich': lockTxRef.id,
        'maKhachHang': user.maKhachHang,
        'loaiGiaoDich': 'tam_khoa',
        'soTien': soTienTamKhoa,
        'noiDung': 'Tạm khóa tiền đặt hàng $tenQuan',
        'thoiGian': nowStr,
        'maDonHang': maDon,
        'createdAt': FieldValue.serverTimestamp(),
      });

      MockData.mockWalletTransactions.insert(
        0,
        WalletTransactionModel(
          maGiaoDich: lockTxRef.id,
          maKhachHang: user.maKhachHang,
          loaiGiaoDich: 'tam_khoa',
          soTien: soTienTamKhoa.toDouble(),
          noiDung: 'Tạm khóa tiền đặt hàng $tenQuan',
          thoiGian: nowStr,
          maDonHang: maDon,
        ),
      );

      // Đồng bộ vào MockData cho cả offline lẫn dev test
      MockData.addOrder(order.copyWith(phiShipThucTe: phiShipCapNhat));

      // Cập nhật số dư ví local & MockData
      final remLocal = user.soDuVi - soTienTamKhoa;
      final updatedUser = user.copyWith(soDuVi: remLocal < 0 ? 0.0 : remLocal);
      LoginController.currentUser = updatedUser;

      final idx = MockData.mockUsers.indexWhere((u) => u.maKhachHang == user!.maKhachHang);
      if (idx >= 0) {
        MockData.mockUsers[idx] = updatedUser;
      }

      // Tự động kích hoạt gộp Hub nếu đặt đơn sau 9h30 và phòng < 6 người
      if (TimeHelper.daQua9h30) {
        try {
          final hubModel = await HomeController().layHubHienTai();
          if (hubModel != null) {
            final roomSnap = await _db.collection('rooms').doc(maPhong).get();
            if (roomSnap.exists) {
              final roomModel = RoomModel.fromJson({...roomSnap.data()!, 'MaPhong': maPhong});
              if (roomModel.soThanhVien < 6) {
                await RoomMergerService.chayLogicGopHub(roomModel, hubModel);
              }
            }
          }
        } catch (e) {
          print('⚠️ Lỗi tự động gộp Hub sau thanh toán: $e');
        }
      }

      return PlaceOrderResult(
        success: true,
        message: 'Đặt hàng thành công! Đã tạm khóa ${TimeHelper.formatVND(soTienTamKhoa)}.',
        maDonHang: maDon,
        maXacThuc: maPin,
      );
    } catch (e) {
      print('❌ Lỗi Transaction thucHienDatHang Firestore: $e');
      return PlaceOrderResult(
        success: false,
        message: 'Không thể thực hiện giao dịch: $e',
      );
    }
  }
}
