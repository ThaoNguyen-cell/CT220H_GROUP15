import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/wallet_transaction_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';
import '../auth/login_controller.dart';
import 'package:shared/services/time_helper.dart';
import '../../core/utils/room_merger_service.dart';
import '../home/home_controller.dart';

/// Dự toán phí ship & khoản tiết kiệm theo bậc thành viên phòng gom (CR-PER02)
class ShippingEstimate {
  static const int nguongFreeship = 6;

  final int phiShipGoc;
  final int soThanhVienHienTai;
  final int soThanhVienSauKhiThamGia;
  final int phiShipDuKien;
  final int tienTietKiemDuKien;
  final int conThieuDeFreeship;

  const ShippingEstimate({
    required this.phiShipGoc,
    required this.soThanhVienHienTai,
    required this.soThanhVienSauKhiThamGia,
    required this.phiShipDuKien,
    required this.tienTietKiemDuKien,
    required this.conThieuDeFreeship,
  });

  bool get daDatFreeship => phiShipDuKien == 0;
  double get tyLeLapDay => (soThanhVienSauKhiThamGia / nguongFreeship).clamp(0.0, 1.0);
}

/// Kết quả sau khi đặt hàng (mở rộng thông tin phí ship thực tế - CR-PER02)
class PlaceOrderResult {
  final bool success;
  final String message;
  final String? maDonHang;
  final String? maXacThuc; // Mã PIN 4 số
  final String? maPhong;
  final String? ngayGiao;
  final int? soTienTamKhoa;
  final int? phiShipThucTe;
  final int? soThanhVienPhong;
  final int? tienTietKiemDuKien;

  PlaceOrderResult({
    required this.success,
    required this.message,
    this.maDonHang,
    this.maXacThuc,
    this.maPhong,
    this.ngayGiao,
    this.soTienTamKhoa,
    this.phiShipThucTe,
    this.soThanhVienPhong,
    this.tienTietKiemDuKien,
  });
}

/// Controller: Xử lý thanh toán & tạm khóa tiền
class PaymentController {
  static final _random = Random();
  static const int maxFirestoreBatchOps = 450;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// CR-COR03: Đọc số dư ví an toàn từ document Firestore (thiếu trường coi như 0đ, KHÔNG fallback 500.000đ)
  static double docSoDuViAnToan(Map<String, dynamic> userData) {
    final raw = userData['SoDuVi'] ?? userData['soDuVi'];
    return raw is num ? raw.toDouble() : 0.0;
  }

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

  /// Dự toán chi phí ship & khoản tiết kiệm cho khách trước khi xác nhận đặt đơn (CR-PER02)
  static ShippingEstimate uocTinhPhiShipGom({
    required int phiShipGoc,
    required int soThanhVienHienTai,
  }) {
    final safeCurrent = soThanhVienHienTai < 0 ? 0 : soThanhVienHienTai;
    final afterJoin = safeCurrent + 1;
    final phiShipDuKien = tinhPhiShipThucTe(phiShipGoc, afterJoin);
    final tietKiem = (phiShipGoc - phiShipDuKien).clamp(0, phiShipGoc);
    final conThieu = (ShippingEstimate.nguongFreeship - afterJoin)
        .clamp(0, ShippingEstimate.nguongFreeship);
    return ShippingEstimate(
      phiShipGoc: phiShipGoc,
      soThanhVienHienTai: safeCurrent,
      soThanhVienSauKhiThamGia: afterJoin,
      phiShipDuKien: phiShipDuKien,
      tienTietKiemDuKien: tietKiem,
      conThieuDeFreeship: conThieu,
    );
  }

  /// Chia danh sách bản ghi cập nhật thành nhiều lô ≤ 450 phần tử (CR-COR03)
  static List<List<T>> chiaLoCapNhat<T>(List<T> items, {int batchSize = maxFirestoreBatchOps}) {
    if (items.isEmpty) return [];
    final chunks = <List<T>>[];
    for (int i = 0; i < items.length; i += batchSize) {
      final end = (i + batchSize < items.length) ? i + batchSize : items.length;
      chunks.add(items.sublist(i, end));
    }
    return chunks;
  }

  /// Lấy số thành viên hiện tại của phòng gom để dự toán phí ship (CR-PER02)
  Future<int> laySoThanhVienPhong(String maPhong) async {
    if (!FirebaseCoreService.isInitialized) {
      final matched = MockData.mockRooms.where((r) => r.maPhong == maPhong);
      if (matched.isNotEmpty) return matched.first.soThanhVien;
      return MockData.getOrdersByRoom(maPhong)
          .where((o) => o.trangThaiDonHang == 'Chờ chốt')
          .length;
    }
    try {
      final doc = await _db
          .collection('rooms')
          .doc(maPhong)
          .get()
          .timeout(const Duration(seconds: 4));
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        return (data['SoThanhVien'] ?? data['soThanhVien'] ?? 0) as int;
      }
    } catch (e) {
      print('⚠️ Lỗi laySoThanhVienPhong: $e');
    }
    return 0;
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
    // 1. Lấy user an toàn (tránh crash StateError khi mockUsers rỗng - CR-COR01)
    var user = LoginController.currentUser;
    if (user == null && MockData.mockUsers.isNotEmpty) {
      user = MockData.mockUsers.first;
      LoginController.currentUser = user;
    }
    if (user == null) {
      return PlaceOrderResult(
        success: false,
        message: 'Vui lòng đăng nhập tài khoản trước khi đặt hàng!',
      );
    }

    final soTienTamKhoa = tongTienMon + phiShipGoc;

    // 2. Kiểm tra trạng thái ví & số dư thực tế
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

    // CR-COR03: Ghi nhận chính xác thời gian đặt thực tế (không giả mạo thành 09:45 sau 10h)
    final orderTime = TimeHelper.now;
    final ngayGiao = TimeHelper.tinhNgayGiao();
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
      ngayGiao: ngayGiao,
      luaChonCaiDat: luaChon,
      phiShipGoc: phiShipGoc,
      phiShipThucTe: phiShipGoc,
      tongTienMon: tongTienMon,
      soTienTamKhoa: soTienTamKhoa,
      maXacThuc: maPin,
      trangThaiDonHang: 'Chờ chốt',
      danhSachMonAn: danhSachMonAn,
    );

    final hh = orderTime.hour.toString().padLeft(2, '0');
    final mm = orderTime.minute.toString().padLeft(2, '0');
    final dd = orderTime.day.toString().padLeft(2, '0');
    final mo = orderTime.month.toString().padLeft(2, '0');
    final yyyy = orderTime.year;
    final nowStr = '$hh:$mm - $dd/$mo/$yyyy';

    // Chế độ Offline / Mock Mode hoàn chỉnh (phục vụ kiểm thử & mất mạng - CR-COR01/CR-COR03)
    if (!FirebaseCoreService.isInitialized) {
      final existingRoomIdx = MockData.mockRooms.indexWhere((r) => r.maPhong == maPhong);
      final updatedMemberCount = existingRoomIdx >= 0
          ? MockData.mockRooms[existingRoomIdx].soThanhVien + 1
          : 1;
      final phiShipCapNhat = tinhPhiShipThucTe(phiShipGoc, updatedMemberCount);

      MockData.addOrder(order.copyWith(phiShipThucTe: phiShipCapNhat));
      // Cập nhật lại phiShipThucTe cho tất cả đơn cùng phòng trong MockData
      for (int i = 0; i < MockData.mockOrders.length; i++) {
        if (MockData.mockOrders[i].maPhong == maPhong &&
            MockData.mockOrders[i].trangThaiDonHang == 'Chờ chốt') {
          MockData.mockOrders[i] =
              MockData.mockOrders[i].copyWith(phiShipThucTe: phiShipCapNhat);
        }
      }

      final remLocal = (user.soDuVi - soTienTamKhoa).clamp(0.0, double.infinity);
      final updatedUser = user.copyWith(soDuVi: remLocal);
      LoginController.currentUser = updatedUser;
      final idx = MockData.mockUsers.indexWhere((u) => u.maKhachHang == user!.maKhachHang);
      if (idx >= 0) MockData.mockUsers[idx] = updatedUser;

      MockData.mockWalletTransactions.insert(
        0,
        WalletTransactionModel(
          maGiaoDich: 'TX_LOCK_${DateTime.now().millisecondsSinceEpoch}',
          maKhachHang: user.maKhachHang,
          loaiGiaoDich: 'tam_khoa',
          soTien: soTienTamKhoa.toDouble(),
          noiDung: 'Tạm khóa tiền đặt hàng $tenQuan',
          thoiGian: nowStr,
          maDonHang: maDon,
        ),
      );

      final tietKiem = (phiShipGoc - phiShipCapNhat).clamp(0, phiShipGoc);
      return PlaceOrderResult(
        success: true,
        message: 'Đặt hàng thành công! Đã tạm khóa ${TimeHelper.formatVND(soTienTamKhoa)}.',
        maDonHang: maDon,
        maXacThuc: maPin,
        maPhong: maPhong,
        ngayGiao: ngayGiao,
        soTienTamKhoa: soTienTamKhoa,
        phiShipThucTe: phiShipCapNhat,
        soThanhVienPhong: updatedMemberCount,
        tienTietKiemDuKien: tietKiem,
      );
    }

    int updatedMemberCount = 1;

    // Đẩy 3 bước (Tạo đơn, Trừ tiền ví, Cập nhật phòng gom) trong 1 Transaction Atomic duy nhất
    try {
      final userRef = _db.collection('users').doc(user.maKhachHang);
      final orderRef = _db.collection('orders').doc(maDon);
      final roomRef = _db.collection('rooms').doc(maPhong);

      await _db.runTransaction((transaction) async {
        // 1. Đọc tất cả dữ liệu cần thiết trước
        final userSnapshot = await transaction.get(userRef);
        final roomSnapshot = await transaction.get(roomRef);

        // 2. Trừ tiền ví trên Firestore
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
          final currentBalance = docSoDuViAnToan(userData);
          final rem = currentBalance - soTienTamKhoa;
          if (rem < 0) {
            throw Exception('Số dư ví không đủ để thực hiện giao dịch này!');
          }
          transaction.update(userRef, {'SoDuVi': rem, 'soDuVi': rem});
        }

        // 3. Cập nhật phòng gom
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
            'ThoiGianTao': orderTime.toIso8601String(),
            'thoiGianTao': orderTime.toIso8601String(),
            'NgayGiao': ngayGiao,
            'ngayGiao': ngayGiao,
          });
        }

        // 4. Tính phí ship thực tế theo số lượng thành viên thực tế
        final phiShipThucTe = tinhPhiShipThucTe(phiShipGoc, updatedMemberCount);
        final initialOrderMap = order.copyWith(phiShipThucTe: phiShipThucTe).toJson();
        initialOrderMap['PhiShipThucTe'] = phiShipThucTe;
        initialOrderMap['phiShipThucTe'] = phiShipThucTe;

        transaction.set(orderRef, initialOrderMap);
      });

      // Cập nhật lại phiShipThucTe cho toàn bộ đơn thuộc phòng này (chia lô ≤ 450 ops - CR-COR03)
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
        final chunks = chiaLoCapNhat(docMap.values.toList());
        for (final chunk in chunks) {
          final batch = _db.batch();
          for (var doc in chunk) {
            batch.update(doc.reference, {
              'PhiShipThucTe': phiShipCapNhat,
              'phiShipThucTe': phiShipCapNhat,
            });
          }
          await batch.commit();
        }
      }

      // Ghi nhật ký giao dịch ví tạm khóa (wallet_transactions)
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

      // Đồng bộ vào MockData
      MockData.addOrder(order.copyWith(phiShipThucTe: phiShipCapNhat));

      // Cập nhật số dư ví local & MockData
      final remLocal = user.soDuVi - soTienTamKhoa;
      final updatedUser = user.copyWith(soDuVi: remLocal < 0 ? 0.0 : remLocal);
      LoginController.currentUser = updatedUser;

      final idx = MockData.mockUsers.indexWhere((u) => u.maKhachHang == user!.maKhachHang);
      if (idx >= 0) {
        MockData.mockUsers[idx] = updatedUser;
      }

      // Tự động kích hoạt gộp Hub nếu đặt đơn sau 9h30 (và trước 10h) và phòng < 6 người
      if (TimeHelper.daQua9h30 && TimeHelper.truocGioChot) {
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

      final tietKiem = (phiShipGoc - phiShipCapNhat).clamp(0, phiShipGoc);
      return PlaceOrderResult(
        success: true,
        message: 'Đặt hàng thành công! Đã tạm khóa ${TimeHelper.formatVND(soTienTamKhoa)}.',
        maDonHang: maDon,
        maXacThuc: maPin,
        maPhong: maPhong,
        ngayGiao: ngayGiao,
        soTienTamKhoa: soTienTamKhoa,
        phiShipThucTe: phiShipCapNhat,
        soThanhVienPhong: updatedMemberCount,
        tienTietKiemDuKien: tietKiem,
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
