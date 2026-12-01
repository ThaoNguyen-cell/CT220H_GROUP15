import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/hub_model.dart';
import 'package:shared/models/merchant_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared/services/time_helper.dart';
import '../../core/utils/room_merger_service.dart';

/// Controller cho HomeScreen — quản lý hub hiện tại, phòng gom đơn và logic đổi hub
class HomeController {
  static const String _hubKey = 'selected_hub_id';
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  static List<HubModel> _hubsCache = [];

  /// Lấy thông tin quán ăn theo mã từ Firestore (fallback MockData - CR-COR02)
  Future<MerchantModel?> layQuanTheoId(String maQuan) async {
    if (FirebaseCoreService.isInitialized) {
      try {
        final doc = await _db
            .collection('merchants')
            .doc(maQuan)
            .get()
            .timeout(const Duration(seconds: 4));
        if (doc.exists && doc.data() != null) {
          return MerchantModel.fromJson({...doc.data()!, 'MaQuan': doc.id});
        }
      } catch (e) {
        print('⚠️ Lỗi layQuanTheoId Firestore: $e');
      }
    }
    return MockData.getMerchantById(maQuan);
  }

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

  /// Ánh xạ đầy đủ các cặp Hub legacy & Hub chuẩn hóa (9 Hub - CR-COR03)
  static List<String> getHubAliases(String hubId) {
    const aliasGroups = <List<String>>[
      ['HUB001', 'HUB_CR01'],
      ['HUB002', 'HUB_CR02'],
      ['HUB003', 'HUB_CR03'],
      ['HUB004', 'HUB_CR04'],
      ['HUB005', 'HUB_CR05'],
      ['HUB006', 'HUB_CR_SUB1'],
    ];
    for (final group in aliasGroups) {
      if (group.contains(hubId)) return group;
    }
    return [hubId];
  }

  List<String> _getHubAliases(String hubId) => getHubAliases(hubId);

  /// Lấy danh sách các ngày cần quét khi tìm phòng gom đơn.
  /// Phiên hôm nay = từ 10h hôm qua đến 10h hôm nay.
  /// Dùng TimeHelper.layDanhSachNgayPhien() để tất cả các nơi trong hệ thống nhất quán.
  Set<String> _getNgayCanTimPhong() => TimeHelper.layDanhSachNgayPhien();

  /// Lấy danh sách phòng đang hoạt động của hub trong phiên hôm nay.
  /// Phiên hôm nay = từ 10h hôm qua đến 10h hôm nay.
  /// Tự động gộp các phòng lân cận nếu qua mốc 9h30 AM.
  Future<List<RoomModel>> layPhongHoatDong(String? maHub) async {
    final ngayPhien = _getNgayCanTimPhong(); // Set<String>
    final currentHub = await layHubHienTai();
    final isAfter9h30 = TimeHelper.daQua9h30;

    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 300));

      // Gộp phòng nếu qua 9h30 (CR-COR02: kiểm tra lại trạng thái mới nhất, tránh gộp lặp phòng phụ)
      if (isAfter9h30 && currentHub != null) {
        final mergedRoomIds = <String>{};
        final roomsToMerge = MockData.mockRooms
            .where((r) => r.dangGom && r.banKinhHienTai < 1000 && (r.maPhongChinh == null || r.maPhongChinh!.isEmpty))
            .toList();
        for (final room in roomsToMerge) {
          if (mergedRoomIds.contains(room.maPhong)) continue;
          final freshRoom = MockData.mockRooms.where((r) => r.maPhong == room.maPhong).firstOrNull;
          if (freshRoom == null || !RoomMergerService.canNoRong(freshRoom)) continue;
          final res = await RoomMergerService.chayLogicGopHub(freshRoom, currentHub);
          mergedRoomIds.addAll(res.maPhongPhuDaGop);
        }
      }

      final aliases = maHub != null ? _getHubAliases(maHub) : <String>[];
      final nearbyHubIds = <String>{...aliases};
      if (isAfter9h30 && currentHub != null) {
        final nearby = RoomMergerService.timHubTrongBanKinh(currentHub, 1000.0);
        nearbyHubIds.addAll(nearby.map((h) => h.maHub));
      }

      return MockData.mockRooms.where((r) {
        // Filter 1: Trạng thái đang gom
        if (!r.dangGom) return false;
        // Filter 2: Ngày thuộc phiên hôm nay
        if (r.ngayGiao.isNotEmpty && !ngayPhien.contains(r.ngayGiao)) return false;
        // Filter 3: Hub hợp lệ (nếu có Hub filter)
        if (nearbyHubIds.isEmpty) return true;
        return nearbyHubIds.contains(r.maHubGoc) ||
               r.danhSachHubGop.any((h) => nearbyHubIds.contains(h));
      }).toList();
    }

    try {
      if (_hubsCache.isEmpty) await _napCacheHubs();
      final allHubs = _hubsCache;

      // Bước 1: Chỉ truy vấn các phòng có TrangThaiPhong == 'Đang gom' (CR-COR03: tránh full-collection scan)
      final activeDocs1 = await _db
          .collection('rooms')
          .where('TrangThaiPhong', isEqualTo: 'Đang gom')
          .get();
      final activeDocs2 = await _db
          .collection('rooms')
          .where('trangThaiPhong', isEqualTo: 'Đang gom')
          .get();
      final Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> uniqueDocs = {};
      for (final doc in activeDocs1.docs) {
        uniqueDocs[doc.id] = doc;
      }
      for (final doc in activeDocs2.docs) {
        uniqueDocs[doc.id] = doc;
      }
      print('📂 Phòng đang gom tải từ Firestore (indexed): ${uniqueDocs.length}');

      final List<RoomModel> allActive = [];
      for (var doc in uniqueDocs.values) {
        try {
          final data = doc.data();
          final rNgayGiao = (data['NgayGiao'] ?? data['ngayGiao'] ?? '').toString().trim();

          // Kiểm tra ngày thuộc phiên hiện tại
          final isHopLe = rNgayGiao.isEmpty || ngayPhien.contains(rNgayGiao);

          if (isHopLe) {
            allActive.add(RoomModel.fromJson({...data, 'MaPhong': doc.id}));
          }
        } catch (parseErr) {
          print('⚠️ Bỏ qua doc ${doc.id} do lỗi parse: $parseErr');
        }
      }

      print('🔍 Tìm thấy ${allActive.length} phòng Đang gom trong phiên hôm nay từ Firestore');

      // Bước 2: Gộp phòng nếu qua 9h30 (CR-COR02: bỏ qua phòng đã bị gộp thành phòng phụ trong cùng lượt)
      if (isAfter9h30 && currentHub != null && allActive.isNotEmpty) {
        bool hasMergedAny = false;
        final absorbedRoomIds = <String>{};
        for (final room in List<RoomModel>.from(allActive)) {
          if (absorbedRoomIds.contains(room.maPhong)) continue;
          // Bỏ qua phòng đã đủ 6 người
          if (room.soThanhVien >= RoomMergerService.nguongGop) continue;

          final canMerge = RoomMergerService.canNoRong(room);
          if (canMerge) {
            final hubGocRoom = _hubsCache.firstWhere(
              (h) => h.maHub == room.maHubGoc,
              orElse: () => currentHub,
            );
            print('  ➡️ Đang chạy chayLogicGopHub cho phòng ${room.maPhong} (hub=${hubGocRoom.maHub})');
            final result = await RoomMergerService.chayLogicGopHub(room, hubGocRoom);
            print('  ✅ Kết quả: daGopDuocHub=${result.daGopDuocHub} soTV=${result.tongThanhVienSauGop}');
            if (result.daGopDuocHub) {
              hasMergedAny = true;
              absorbedRoomIds.addAll(result.maPhongPhuDaGop);
            }
          }
        }

        // Nếu có phòng được gộp, nạp lại danh sách mới nhất (indexed)
        if (hasMergedAny) {
          final updatedDocs = await _db
              .collection('rooms')
              .where('TrangThaiPhong', isEqualTo: 'Đang gom')
              .get();
          allActive.clear();
          for (var doc in updatedDocs.docs) {
            final data = doc.data();
            final rNgayGiao = (data['NgayGiao'] ?? data['ngayGiao'] ?? '').toString().trim();
            final isHopLe = rNgayGiao.isEmpty || ngayPhien.contains(rNgayGiao);
            if (isHopLe) {
              allActive.add(RoomModel.fromJson({...data, 'MaPhong': doc.id}));
            }
          }
        }
      }

      if (allActive.isEmpty) return [];

      // Bước 3: Filter theo Hub hiện tại + Hub lân cận
      final aliases = maHub != null ? _getHubAliases(maHub) : <String>[];
      final nearbyHubIds = <String>{...aliases};
      if (isAfter9h30 && currentHub != null) {
        final nearby = RoomMergerService.timHubTrongBanKinh(currentHub, 1000.0, allHubs: allHubs);
        nearbyHubIds.addAll(nearby.map((h) => h.maHub));
      }

      if (nearbyHubIds.isEmpty) {
        // Không có Hub filter: trả về tất cả phòng trong phiên
        print('✅ Trả về ${allActive.length} phòng (không có Hub filter)');
        return allActive;
      }

      // Filter theo Hub gốc hoặc Hub lân cận hoặc Hub trong DanhSachHubGop
      final hubRooms = allActive.where((r) =>
          nearbyHubIds.contains(r.maHubGoc) ||
          r.danhSachHubGop.any((h) => nearbyHubIds.contains(h)) ||
          nearbyHubIds.any((a) => r.maPhong.contains(a))
      ).toList();

      print('✅ Trả về ${hubRooms.length} phòng của Hub $maHub (bao gồm Hub lân cận) trong phiên hôm nay');
      return hubRooms;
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
