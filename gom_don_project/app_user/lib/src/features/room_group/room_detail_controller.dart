import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/hub_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/utils/time_helper.dart';
import '../../core/utils/room_merger_service.dart';

/// Controller: Tìm hoặc tạo Phòng Gom Đơn + Quản lý bán kính động
class RoomDetailController {
  Timer? _mergerTimer;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Tạo mã phòng gom chuẩn hóa theo ngày phiên giao hàng (CR-COR03)
  static String taoMaPhongChuan(String maHub, String maQuan, {String? ngayGiao}) {
    final ngayPhien = ngayGiao ?? TimeHelper.tinhNgayGiao();
    return 'PHONG_${maHub}_${maQuan}_$ngayPhien';
  }

  /// Lấy maHub đã lưu trong SharedPreferences
  Future<String> layMaHubDaLuu() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('selected_hub_id') ?? 'HUB001';
  }

  /// Lấy thông tin Hub theo ID từ Firestore
  Future<HubModel?> layHubTheoId(String maHub) async {
    if (!FirebaseCoreService.isInitialized) {
      return MockData.getHubById(maHub);
    }
    try {
      final doc = await _db.collection('hubs').doc(maHub).get();
      if (doc.exists) {
        return HubModel.fromJson({...doc.data()!, 'MaHub': doc.id});
      }
    } catch (e) {
      print('❌ Lỗi layHubTheoId: $e');
    }
    return MockData.getHubById(maHub);
  }

  /// Tìm phòng đang gom cho Hub + ngày hôm nay (hoặc ngày mai nếu > 10h)
  /// Nếu không có → tự tạo phòng mới
  /// Tìm phòng đang gom cho (Hub + Quán) + ngày hôm nay (hoặc ngày mai nếu > 10h)
  /// Nguyên tắc GomĐơn: 1 Phòng = 1 Hub + 1 Quán
  /// Nếu không có → tự tạo phòng mới
  Future<RoomModel> timHoacTaoPhong(String maHub, {String maQuan = 'QA001', String? tenQuan}) async {
    // CR-COR03: Đồng bộ ngày phiên giao hàng theo mốc chốt 10:00 AM (trước 10h = hôm nay, sau 10h = ngày mai)
    final ngaySuDung = TimeHelper.tinhNgayGiao();
    final maPhongChuan = taoMaPhongChuan(maHub, maQuan, ngayGiao: ngaySuDung);

    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 250));
      try {
        return MockData.mockRooms.firstWhere(
          (r) => r.maHubGoc == maHub && r.maQuan == maQuan && r.ngayGiao == ngaySuDung && r.dangGom,
        );
      } catch (_) {
        final pinNgauNhien = (1000 + Random().nextInt(9000)).toString();
        final phongMoi = RoomModel(
          maPhong: maPhongChuan,
          maHubGoc: maHub,
          maQuan: maQuan,
          tenQuan: tenQuan ?? 'Quán ăn đối tác',
          thoiGianTao: TimeHelper.now.toIso8601String(),
          ngayGiao: ngaySuDung,
          banKinhHienTai: 500,
          trangThaiPhong: 'Đang gom',
          maPinChuyen: pinNgauNhien,
          soThanhVien: 0,
          tongSoMon: 0,
        );
        MockData.mockRooms.add(phongMoi);
        return phongMoi;
      }
    }

    try {
      final maPhong = maPhongChuan;
      final existingDoc = await _db.collection('rooms').doc(maPhong).get();
      if (existingDoc.exists) {
        return RoomModel.fromJson({...existingDoc.data()!, 'MaPhong': existingDoc.id});
      }

      final snapshot = await _db
          .collection('rooms')
          .where('MaHubGoc', isEqualTo: maHub)
          .where('MaQuan', isEqualTo: maQuan)
          .where('NgayGiao', isEqualTo: ngaySuDung)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        final doc = snapshot.docs.first;
        return RoomModel.fromJson({...doc.data(), 'MaPhong': doc.id});
      }

      final pinNgauNhien = (1000 + Random().nextInt(9000)).toString();
      final phongMoi = RoomModel(
        maPhong: maPhong,
        maHubGoc: maHub,
        maQuan: maQuan,
        tenQuan: tenQuan,
        thoiGianTao: TimeHelper.now.toIso8601String(),
        ngayGiao: ngaySuDung,
        banKinhHienTai: 500,
        trangThaiPhong: 'Đang gom',
        maPinChuyen: pinNgauNhien,
        soThanhVien: 0,
        tongSoMon: 0,
        danhSachHubGop: [],
      );

      await _db.collection('rooms').doc(maPhong).set(phongMoi.toJson());
      return phongMoi;
    } catch (e) {
      print('❌ Lỗi timHoacTaoPhong Firestore: $e');
      return RoomModel(
        maPhong: maPhongChuan,
        maHubGoc: maHub,
        maQuan: maQuan,
        tenQuan: tenQuan,
        thoiGianTao: TimeHelper.now.toIso8601String(),
        ngayGiao: ngaySuDung,
      );
    }
  }

  /// Lấy danh sách đơn hàng trong phòng (hỗ trợ cả Firestore & chế độ offline)
  Future<List<OrderModel>> layDanhSachDon(String maPhong) async {
    if (!FirebaseCoreService.isInitialized) {
      return MockData.getOrdersByRoom(maPhong);
    }
    try {
      final snapshot = await _db
          .collection('orders')
          .where('MaPhong', isEqualTo: maPhong)
          .get()
          .timeout(const Duration(seconds: 5));

      return snapshot.docs
          .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
          .toList();
    } catch (e) {
      print('❌ Lỗi layDanhSachDon Firestore: $e');
      return MockData.getOrdersByRoom(maPhong);
    }
  }

  // ─────────────────────────────────────────────────────────────
  // TIMER BÁN KÍNH ĐỘNG — Kiểm tra mỗi 60s
  // ─────────────────────────────────────────────────────────────

  /// Bắt đầu Timer kiểm tra giờ 9h30 mỗi phút.
  /// Khi đến giờ → tự động gọi pipeline gộp Hub.
  ///
  /// [onGopHubResult]: callback trả kết quả gộp về UI để cập nhật state
  /// [giasLapNoRong]: true để test không cần đợi 9h30 thật
  void batDauTimerNoRong({
    required RoomModel phongHienTai,
    required HubModel hubGoc,
    required void Function(GopHubResult result) onGopHubResult,
    bool giasLapNoRong = false,
  }) {
    _mergerTimer?.cancel();

    // Kiểm tra ngay lập tức khi bắt đầu
    _chayKiemTra(
      phongHienTai: phongHienTai,
      hubGoc: hubGoc,
      onGopHubResult: onGopHubResult,
      giasLapNoRong: giasLapNoRong,
    );

    // Sau đó kiểm tra mỗi 60 giây
    _mergerTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      _chayKiemTra(
        phongHienTai: phongHienTai,
        hubGoc: hubGoc,
        onGopHubResult: onGopHubResult,
        giasLapNoRong: giasLapNoRong,
      );
    });
  }

  Future<void> _chayKiemTra({
    required RoomModel phongHienTai,
    required HubModel hubGoc,
    required void Function(GopHubResult result) onGopHubResult,
    required bool giasLapNoRong,
  }) async {
    if (!RoomMergerService.canNoRong(
      phongHienTai,
      giasLapNoRong: giasLapNoRong,
    )) {
      return;
    }

    // Đến giờ → dừng timer và chạy pipeline
    _mergerTimer?.cancel();
    final result = await RoomMergerService.chayLogicGopHub(
      phongHienTai,
      hubGoc,
      giasLapNoRong: giasLapNoRong,
    );
    onGopHubResult(result);
  }

  /// Huỷ timer khi widget bị dispose
  void dispose() {
    _mergerTimer?.cancel();
  }
}

