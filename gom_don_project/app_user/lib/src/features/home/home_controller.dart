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

/// Controller cho HomeScreen — quản lý hub hiện tại, phòng gom đơn và logic đổi hub
class HomeController {
  static const String _hubKey = 'selected_hub_id';
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  static List<HubModel> _hubsCache = [];

  // ─────────────────────────────────────────────────────────────
  // HUB HIỆN TẠI
  // ─────────────────────────────────────────────────────────────

  /// Nạp danh sách Hub vào cache
  Future<void> _napCacheHubs() async {
    if (!FirebaseCoreService.isInitialized) {
      _hubsCache = List.from(MockData.mockHubs);
      return;
    }
    try {
      final snapshot = await _db.collection('hubs').get();
      _hubsCache = snapshot.docs
          .map((doc) => HubModel.fromJson({...doc.data(), 'MaHub': doc.id}))
          .toList();
    } catch (e) {
      print('❌ Lỗi _napCacheHubs: $e');
      _hubsCache = List.from(MockData.mockHubs);
    }
  }

  /// Lấy HubModel đang được chọn từ SharedPreferences
  /// Trả về null nếu chưa chọn hub
  Future<HubModel?> layHubHienTai() async {
    final prefs = await SharedPreferences.getInstance();
    final maHub = prefs.getString(_hubKey);
    
    if (_hubsCache.isEmpty) {
      await _napCacheHubs();
    }
    
    if (maHub == null) return null;
    try {
      return _hubsCache.firstWhere((h) => h.maHub == maHub);
    } catch (_) {
      if (!FirebaseCoreService.isInitialized) {
        return MockData.getHubById(maHub);
      }
      try {
        final doc = await _db.collection('hubs').doc(maHub).get();
        if (doc.exists) {
          final hub = HubModel.fromJson({...doc.data()!, 'MaHub': doc.id});
          _hubsCache.add(hub);
          return hub;
        }
      } catch (e) {
        print('❌ Lỗi layHubHienTai Firestore: $e');
      }
      return null;
    }
  }

  /// Lưu hub mới được chọn
  Future<void> doiHub(String maHub) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_hubKey, maHub);
  }

  // ─────────────────────────────────────────────────────────────
  // PHÒNG GOM ĐƠN
  // ─────────────────────────────────────────────────────────────

  List<String> _getHubAliases(String hubId) {
    if (hubId == 'HUB001' || hubId == 'HUB_CR01') return ['HUB001', 'HUB_CR01'];
    if (hubId == 'HUB002' || hubId == 'HUB_CR02') return ['HUB002', 'HUB_CR02'];
    if (hubId == 'HUB003' || hubId == 'HUB_CR03') return ['HUB003', 'HUB_CR03'];
    return [hubId];
  }

  /// Lấy 2 ngày cần tìm phòng: ngày hôm nay thực tế + ngày giao (có thể là ngày mai)
  List<String> _getNgayCanTimPhong() {
    final realNow = DateTime.now();
    final today = '${realNow.year}-${realNow.month.toString().padLeft(2, '0')}-${realNow.day.toString().padLeft(2, '0')}';
    final ngayGiao = TimeHelper.tinhNgayGiao();
    // Trả về cả 2 để không bỏ sót phòng nào dù giờ thực hay giờ giả lập
    return {today, ngayGiao}.toList();
  }

  /// Lấy danh sách phòng đang hoạt động của hub hôm nay
  /// Trả về list rỗng nếu chưa có phòng nào
  Future<List<RoomModel>> layPhongHoatDong(String? maHub) async {
    final ngayList = _getNgayCanTimPhong();
    final aliases = maHub != null ? _getHubAliases(maHub) : <String>[];

    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 300));
      return MockData.mockRooms
          .where((r) =>
              (aliases.isEmpty ||
               aliases.contains(r.maHubGoc) ||
               r.danhSachHubGop.any((h) => aliases.contains(h))) &&
              r.dangGom)
          .toList();
    }

    try {
      // Quét TOÀN BỘ collection rooms, không dùng indexed query
      // để tránh lỗi "no index" trên Firestore
      final allDocs = await _db.collection('rooms').get();

      final List<RoomModel> allActive = [];
      for (var doc in allDocs.docs) {
        try {
          final data = doc.data();
          final rTrangThai = (data['TrangThaiPhong'] ?? data['trangThaiPhong'] ?? '').toString().trim();
          // So sánh robust: cả exact match và contains 'gom' (tránh vấn đề encoding Unicode)
          final isDangGom = rTrangThai == 'Đang gom' ||
              rTrangThai.toLowerCase().contains('ang gom') ||
              rTrangThai.toLowerCase().contains('dang gom');
          if (isDangGom) {
            final room = RoomModel.fromJson({...data, 'MaPhong': doc.id});
            allActive.add(room);
          }
        } catch (parseErr) {
          print('⚠️ Bỏ qua doc ${doc.id} do lỗi parse: $parseErr');
        }
      }

      print('🔍 Tìm thấy ${allActive.length} phòng Đang gom từ Firestore');

      if (allActive.isEmpty) return [];

      // Ưu tiên 1: Lấy phòng đúng Hub đã chọn
      if (aliases.isNotEmpty) {
        final hubRooms = allActive.where((r) =>
            aliases.contains(r.maHubGoc) ||
            r.danhSachHubGop.any((h) => aliases.contains(h)) ||
            aliases.any((a) => r.maPhong.contains(a))).toList();
        if (hubRooms.isNotEmpty) {
          print('✅ Trả về ${hubRooms.length} phòng của Hub $maHub');
          return hubRooms;
        }
      }

      // Ưu tiên 2: Filter theo ngày giao hợp lệ
      final filtered = allActive.where((r) =>
          ngayList.contains(r.ngayGiao) || r.ngayGiao.isEmpty).toList();

      print('✅ Trả về ${(filtered.isNotEmpty ? filtered : allActive).length} phòng (fallback)');
      return filtered.isNotEmpty ? filtered : allActive;
    } catch (e) {
      print('❌ Lỗi layPhongHoatDong Firestore: $e');
      return [];
    }
  }

  /// Lấy danh sách đơn hàng của một phòng
  /// CHỈ trả về thông tin món ăn (ẩn danh), không có tên khách hàng
  Future<List<AnonOrderItem>> layDanhSachMonAnonyme(String maPhong) async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 200));
      final orders = MockData.getOrdersByRoom(maPhong);
      return _groupOrders(orders);
    }

    try {
      final snapshot = await _db
          .collection('orders')
          .where('MaPhong', isEqualTo: maPhong)
          .get();

      final orders = snapshot.docs
          .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
          .toList();

      return _groupOrders(orders);
    } catch (e) {
      print('❌ Lỗi layDanhSachMonAnonyme: $e');
      return [];
    }
  }

  List<AnonOrderItem> _groupOrders(List<OrderModel> orders) {
    final Map<String, AnonOrderItem> grouped = {};
    for (final order in orders) {
      for (final item in order.danhSachMonAn) {
        final key = '${item.maMon}_${item.ghiChuMon ?? ""}';
        if (grouped.containsKey(key)) {
          grouped[key] = AnonOrderItem(
            tenMon: item.tenMon,
            soLuong: grouped[key]!.soLuong + item.soLuong,
            ghiChu: item.ghiChuMon,
            giaTien: item.giaTien,
          );
        } else {
          grouped[key] = AnonOrderItem(
            tenMon: item.tenMon,
            soLuong: item.soLuong,
            ghiChu: item.ghiChuMon,
            giaTien: item.giaTien,
          );
        }
      }
    }
    return grouped.values.toList();
  }

  /// Lấy tổng số loại món và tổng số lượng trong một phòng
  Future<({int soLoaiMon, int tongSoLuong})> layThongKePhong(
      String maPhong) async {
    final items = await layDanhSachMonAnonyme(maPhong);
    final tongSoLuong = items.fold(0, (s, i) => s + i.soLuong);
    return (soLoaiMon: items.length, tongSoLuong: tongSoLuong);
  }

  // ─────────────────────────────────────────────────────────────
  // GỘP HUB & BÁN KÍNH ĐỘNG
  // ─────────────────────────────────────────────────────────────

  /// Kiểm tra và chạy logic gộp Hub cho phòng hiện tại.
  Future<GopHubResult?> kiemTraVaGopHub(
    RoomModel phong,
    HubModel hubGoc, {
    bool giasLapNoRong = false,
  }) async {
    if (!RoomMergerService.canNoRong(phong, giasLapNoRong: giasLapNoRong)) {
      return null;
    }
    return RoomMergerService.chayLogicGopHub(
      phong,
      hubGoc,
      giasLapNoRong: giasLapNoRong,
    );
  }

  // ─────────────────────────────────────────────────────────────
  // LOGIC ĐỔI HUB — HUB CÙNG TUYẾN
  // ─────────────────────────────────────────────────────────────

  /// Lấy danh sách hub cùng tuyến với hub hiện tại
  List<HubModel> layHubCungTuyen(HubModel hubHienTai) {
    const double nguongKmCungTuyen = 1000.0;
    final list = _hubsCache.isNotEmpty ? _hubsCache : MockData.mockHubs;

    return list
        .where((hub) {
          if (hub.maHub == hubHienTai.maHub) return false;
          if (!hub.dangHoatDong) return false;
          final dist = _tinhKhoangCach(
            hubHienTai.viDo,
            hubHienTai.kinhDo,
            hub.viDo,
            hub.kinhDo,
          );
          return dist <= nguongKmCungTuyen;
        })
        .toList()
      ..sort((a, b) {
        final dA = _tinhKhoangCach(
            hubHienTai.viDo, hubHienTai.kinhDo, a.viDo, a.kinhDo);
        final dB = _tinhKhoangCach(
            hubHienTai.viDo, hubHienTai.kinhDo, b.viDo, b.kinhDo);
        return dA.compareTo(dB);
      });
  }

  /// Tính khoảng cách (mét) giữa 2 toạ độ GPS bằng công thức Haversine
  double _tinhKhoangCach(
      double lat1, double lng1, double lat2, double lng2) {
    const double R = 6371000;
    final dLat = _toRad(lat2 - lat1);
    final dLng = _toRad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) *
            cos(_toRad(lat2)) *
            sin(dLng / 2) *
            sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  double _toRad(double deg) => deg * pi / 180;

  /// Tính khoảng cách (mét) từ hub hiện tại đến một hub khác
  double khoangCachGiuaHai(HubModel a, HubModel b) =>
      _tinhKhoangCach(a.viDo, a.kinhDo, b.viDo, b.kinhDo);
}

// ─────────────────────────────────────────────────────────────────────
// MODEL PHỤ: Món ăn ẩn danh (không có thông tin người đặt)
// ─────────────────────────────────────────────────────────────────────

/// Dữ liệu món ăn được hiển thị trong phòng — hoàn toàn ẩn danh
class AnonOrderItem {
  final String tenMon;
  final int soLuong;
  final String? ghiChu;
  final int giaTien;

  const AnonOrderItem({
    required this.tenMon,
    required this.soLuong,
    this.ghiChu,
    required this.giaTien,
  });
}
