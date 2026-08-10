import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/hub_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';
import 'package:shared/test/mock_data.dart';

/// ============================================================
/// ROOM MERGER SERVICE — Logic Ban Kinh Dong & Gop Hub
/// ============================================================

class GopHubResult {
  /// Phong goc sau khi da duoc cap nhat (banKinh, danhSachHubGop)
  final RoomModel phongDaCapNhat;

  /// Danh sach Hub da duoc gop vao phong nay
  final List<HubModel> hubDaGop;

  /// Tong so thanh vien sau khi gop
  final int tongThanhVienSauGop;

  /// true neu co it nhat 1 Hub duoc gop
  bool get daGopDuocHub => hubDaGop.isNotEmpty;

  const GopHubResult({
    required this.phongDaCapNhat,
    required this.hubDaGop,
    required this.tongThanhVienSauGop,
  });
}

class RoomMergerService {
  // ─────────────────────────────────────────────────────────────
  // CONSTANTS — Quy tac nghiep vu
  // ─────────────────────────────────────────────────────────────

  /// Gio noi ban kinh: 9 gio 30 phut
  static const int _gioNoRong = 9;
  static const int _phutNoRong = 30;

  /// Ban kinh mo rong (met) sau 9h30
  static const int banKinhMoRong = 1000;

  /// Ban kinh mac dinh (met) truoc 9h30
  static const int banKinhMacDinh = 500;

  /// Nguong so thanh vien toi da de gop phong: phong co <= nguongGop nguoi → du dieu kien gop
  /// Yeu cau nghiep vu: phuong nam trong Hub <=5 nguoi thi duoc gop
  static const int nguongGop = 6; // < 6 tuc la <= 5

  // ─────────────────────────────────────────────────────────────
  // 1. KIEM TRA THOI GIAN
  // ─────────────────────────────────────────────────────────────

  /// Kiem tra gio hien tai da den 9h30 chua — dung TimeHelper de ho tro gio gia lap Dev
  static bool daDenoGioNoRong({bool giasLapNoRong = false}) {
    if (giasLapNoRong) return true;
    // Dung TimeHelper.now (ho tro mock time cua Dev) thay vi DateTime.now()
    final now = TimeHelper.now;
    if (now.hour > _gioNoRong) return true;
    if (now.hour == _gioNoRong && now.minute >= _phutNoRong) return true;
    return false;
  }

  /// Kiem tra phong co du dieu kien de chay logic gop Hub
  /// - Da qua 9h30 (dung TimeHelper de ho tro mock time)
  /// - Phong dang gom (chua bi huy hoac thanh cong)
  /// NOTE: Khong con chan boi daMoRongBanKinh — phong da mo rong ban kinh
  /// van co the tiep tuc gop Hub lan can neu chua gop.
  static bool canNoRong(RoomModel room, {bool giasLapNoRong = false}) {
    return daDenoGioNoRong(giasLapNoRong: giasLapNoRong) && room.dangGom;
  }

  // ─────────────────────────────────────────────────────────────
  // 2. NOI BAN KINH
  // ─────────────────────────────────────────────────────────────

  /// Noi ban kinh phong tu 500m → 1000m
  static RoomModel moRongBanKinh(RoomModel room) {
    final phongMoi = room.copyWith(
      banKinhHienTai: banKinhMoRong,
    );
    final idx = MockData.mockRooms.indexWhere((r) => r.maPhong == room.maPhong);
    if (idx != -1) MockData.mockRooms[idx] = phongMoi;
    return phongMoi;
  }

  // ─────────────────────────────────────────────────────────────
  // 3. TIM HUB LAN CAN
  // ─────────────────────────────────────────────────────────────

  /// Tim cac Hub nam trong ban kinh [banKinhMet] tu Hub goc
  /// [allHubs]: danh sach Hub de quet (tu MockData hoac Firestore)
  static List<HubModel> timHubTrongBanKinh(
    HubModel hubGoc,
    double banKinhMet, {
    List<HubModel>? allHubs,
  }) {
    final sourceHubs = allHubs ?? MockData.mockHubs;
    return sourceHubs.where((hub) {
      if (hub.maHub == hubGoc.maHub) return false;
      if (!hub.dangHoatDong) return false;
      final dist = _haversine(hubGoc.viDo, hubGoc.kinhDo, hub.viDo, hub.kinhDo);
      return dist <= banKinhMet;
    }).toList()
      ..sort((a, b) {
        final dA = _haversine(hubGoc.viDo, hubGoc.kinhDo, a.viDo, a.kinhDo);
        final dB = _haversine(hubGoc.viDo, hubGoc.kinhDo, b.viDo, b.kinhDo);
        return dA.compareTo(dB);
      });
  }

  // ─────────────────────────────────────────────────────────────
  // 4. KIEM TRA & QUY TAC UU TIEN PHONG CHINH
  // ─────────────────────────────────────────────────────────────

  /// Kiểm tra phòng A có ưu tiên hơn phòng B để làm PHÒNG CHÍNH hay không:
  /// 1. Số người / số món đông hơn làm phòng chính (để giảm bớt số lượng đơn cần di chuyển).
  /// 2. Nếu bằng số lượng -> Ưu tiên phòng được tạo trước (thời gian tạo sớm hơn).
  static bool laPhongUuTienHon(RoomModel a, RoomModel b) {
    if (a.soThanhVien != b.soThanhVien) {
      return a.soThanhVien > b.soThanhVien;
    }
    if (a.tongSoMon != b.tongSoMon) {
      return a.tongSoMon > b.tongSoMon;
    }
    if (a.thoiGianTao.isNotEmpty && b.thoiGianTao.isNotEmpty) {
      return a.thoiGianTao.compareTo(b.thoiGianTao) < 0;
    }
    return false;
  }

  /// Lay phong "dang gom" cua Hub lan can (neu co) va du dieu kien gop
  /// So sanh them maQuan: chi gop khi cung qua an!
  static RoomModel? timPhongCanGop(
    HubModel hubLanCan,
    String ngayGiao,
    String maQuan, // Chi gop phong cung quan an moi duoc gop
  ) {
    try {
      return MockData.mockRooms.firstWhere(
        (r) =>
            r.maHubGoc == hubLanCan.maHub &&
            r.ngayGiao == ngayGiao &&
            r.dangGom &&
            r.maQuan == maQuan && // <<< Quan trong: phai cung ma quan
            r.soThanhVien < nguongGop,
      );
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // 5. GOP PHONG
  // ─────────────────────────────────────────────────────────────

  /// Gop phong Hub lan can vao phong Hub goc:
  static RoomModel gopVaoPhong({
    required RoomModel phongNguon,
    required RoomModel phongNhanHang,
  }) {
    final soDonChuyen = MockData.moveOrdersBetweenRooms(
      maPhongNguon: phongNguon.maPhong,
      maPhongDich: phongNhanHang.maPhong,
    );

    final donMoi = MockData.getOrdersByRoom(phongNhanHang.maPhong);
    final soMonGop = donMoi
        .fold<int>(0, (s, o) => s + o.danhSachMonAn.length);

    final idxNguon = MockData.mockRooms
        .indexWhere((r) => r.maPhong == phongNguon.maPhong);
    if (idxNguon != -1) {
      MockData.mockRooms[idxNguon] = phongNguon.copyWith(
        trangThaiPhong: 'Thành công',
        maPhongChinh: phongNhanHang.maPhong,  // đánh dấu là phòng phụ
      );
    }

    final hubGopMoi = [...phongNhanHang.danhSachHubGop, phongNguon.maHubGoc];
    final phongCapNhat = phongNhanHang.copyWith(
      soThanhVien: phongNhanHang.soThanhVien + soDonChuyen,
      tongSoMon: soMonGop,
      danhSachHubGop: hubGopMoi,
    );

    final idxNhan = MockData.mockRooms
        .indexWhere((r) => r.maPhong == phongNhanHang.maPhong);
    if (idxNhan != -1) MockData.mockRooms[idxNhan] = phongCapNhat;

    return phongCapNhat;
  }

  // ─────────────────────────────────────────────────────────────
  // 6. HAM CHINH — PIPELINE GOP HUB
  // ─────────────────────────────────────────────────────────────

  /// Chay toan bo pipeline gop Hub cho mot phong cu the.
  static Future<GopHubResult> chayLogicGopHub(
    RoomModel phong,
    HubModel hubGoc, {
    bool giasLapNoRong = false,
  }) async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 400));
      if (!canNoRong(phong, giasLapNoRong: giasLapNoRong)) {
        return GopHubResult(
          phongDaCapNhat: phong,
          hubDaGop: [],
          tongThanhVienSauGop: phong.soThanhVien,
        );
      }

      RoomModel phongHienTai = moRongBanKinh(phong);
      final hubLanCan = timHubTrongBanKinh(hubGoc, banKinhMoRong.toDouble());

      if (hubLanCan.isEmpty) {
        return GopHubResult(
          phongDaCapNhat: phongHienTai,
          hubDaGop: [],
          tongThanhVienSauGop: phongHienTai.soThanhVien,
        );
      }

      final candidateRooms = <RoomModel>[phongHienTai];
      final ngayGiao = phong.ngayGiao;
      final maQuan = phong.maQuan; // Chi gop cung ma quan

      for (final hub in hubLanCan) {
        final phongNguon = timPhongCanGop(hub, ngayGiao, maQuan);
        if (phongNguon != null) {
          candidateRooms.add(phongNguon);
        }
      }

      if (candidateRooms.length == 1) {
        return GopHubResult(
          phongDaCapNhat: phongHienTai,
          hubDaGop: [],
          tongThanhVienSauGop: phongHienTai.soThanhVien,
        );
      }

      // Sắp xếp chọn PHÒNG CHÍNH theo quy tắc:
      // 1. Phòng đông người/món hơn
      // 2. Nếu bằng nhau -> Phòng tạo trước
      candidateRooms.sort((a, b) => laPhongUuTienHon(a, b) ? -1 : 1);

      final phongChinh = candidateRooms.first;
      final phongPhuList = candidateRooms.sublist(1);

      RoomModel phongKetQua = phongChinh;
      final List<HubModel> hubDaGop = [];

      for (final pr in phongPhuList) {
        phongKetQua = gopVaoPhong(
          phongNguon: pr,
          phongNhanHang: phongKetQua,
        );
        final hub = MockData.mockHubs.firstWhere((h) => h.maHub == pr.maHubGoc, orElse: () => hubGoc);
        hubDaGop.add(hub);
      }

      return GopHubResult(
        phongDaCapNhat: phongKetQua,
        hubDaGop: hubDaGop,
        tongThanhVienSauGop: phongKetQua.soThanhVien,
      );
    }

    try {
      final db = FirebaseFirestore.instance;

      // 1. Lấy toàn bộ Hub từ Firestore để tìm Hub lân cận
      final allHubsSnapshot = await db.collection('hubs').get();
      final allHubs = allHubsSnapshot.docs
          .map((doc) => HubModel.fromJson({...doc.data(), 'MaHub': doc.id}))
          .toList();

      print('📡 Tổng Hubs từ Firestore: ${allHubs.length}');
      print('📍 Hub gốc: ${hubGoc.maHub} (${hubGoc.tenHub}) lat=${hubGoc.viDo} lng=${hubGoc.kinhDo}');

      final nearbyHubs = allHubs.where((hub) {
        if (hub.maHub == hubGoc.maHub) return false;
        if (!hub.dangHoatDong) return false;
        final dist = _haversine(hubGoc.viDo, hubGoc.kinhDo, hub.viDo, hub.kinhDo);
        print('  ↔️ Khoảng cách tới ${hub.maHub}: ${dist.toStringAsFixed(0)}m (giới hạn: ${banKinhMoRong}m)');
        return dist <= banKinhMoRong;
      }).toList();

      print('🗺️ Hub lân cận đủ điều kiện: ${nearbyHubs.map((h) => h.maHub).toList()}');

      if (nearbyHubs.isEmpty) {
        print('⚠️ Không có Hub lân cận → chỉ mở rộng bán kính');
        // Chỉ mở rộng bán kính phòng hiện tại
        final roomRef = db.collection('rooms').doc(phong.maPhong);
        final updatedRoom = phong.copyWith(
          banKinhHienTai: banKinhMoRong,
        );
        await roomRef.update({
          'BanKinhHienTai': banKinhMoRong,
        });
        return GopHubResult(
          phongDaCapNhat: updatedRoom,
          hubDaGop: [],
          tongThanhVienSauGop: updatedRoom.soThanhVien,
        );
      }

      // 2. Lấy tất cả phòng đang gom — chỉ filter 1 field để tránh Firestore composite index lỗi
      final nearbyHubIds = nearbyHubs.map((h) => h.maHub).toList();
      final roomsSnapshot = await db.collection('rooms')
          .where('TrangThaiPhong', isEqualTo: 'Đang gom')
          .get();

      print('📦 Tổng phòng "Đang gom": ${roomsSnapshot.docs.length}');

      final phongNguonList = roomsSnapshot.docs
          .map((doc) => RoomModel.fromJson({...doc.data(), 'MaPhong': doc.id}))
          .where((r) {
            final isNearby = nearbyHubIds.contains(r.maHubGoc);
            final isSmall = r.soThanhVien < nguongGop;
            final isSameQuan = r.maQuan == phong.maQuan;
            final isSameDay = r.ngayGiao == phong.ngayGiao || r.ngayGiao.isEmpty || phong.ngayGiao.isEmpty;
            final isNotSelf = r.maPhong != phong.maPhong;
            print('  🔍 ${r.maPhong}: hub=${r.maHubGoc} nearby=$isNearby thanhVien=${r.soThanhVien}<$nguongGop=$isSmall quan=${r.maQuan}==${phong.maQuan}=$isSameQuan ngay=${r.ngayGiao}==${phong.ngayGiao}=$isSameDay');
            return isNearby && isSmall && isSameQuan && isSameDay && isNotSelf;
          })
          .toList();

      print('✅ Phòng nguồn đủ điều kiện gộp: ${phongNguonList.map((r) => r.maPhong).toList()}');

      if (phongNguonList.isEmpty) {
        // Chỉ mở rộng bán kính phòng hiện tại
        final roomRef = db.collection('rooms').doc(phong.maPhong);
        final updatedRoom = phong.copyWith(
          banKinhHienTai: banKinhMoRong,
        );
        await roomRef.update({
          'BanKinhHienTai': banKinhMoRong,
        });
        return GopHubResult(
          phongDaCapNhat: updatedRoom,
          hubDaGop: [],
          tongThanhVienSauGop: updatedRoom.soThanhVien,
        );
      }

      // Chọn PHÒNG CHÍNH trong tất cả ứng viên:
      // Quy tắc: 1. Số người/món đông hơn  2. Bằng nhau -> Phòng tạo trước
      final candidateRooms = [phong, ...phongNguonList];
      candidateRooms.sort((a, b) => laPhongUuTienHon(a, b) ? -1 : 1);

      final phongChinh = candidateRooms.first;
      final actualSourceRooms = candidateRooms.where((r) => r.maPhong != phongChinh.maPhong).toList();

      // 3. Lấy tất cả đơn hàng của các phòng nguồn
      final phongNguonIds = actualSourceRooms.map((r) => r.maPhong).toList();
      final List<OrderModel> sourceOrders = [];
      QuerySnapshot<Map<String, dynamic>>? ordersSnapshot;

      if (phongNguonIds.isNotEmpty) {
        ordersSnapshot = await db.collection('orders')
            .where('MaPhong', whereIn: phongNguonIds)
            .get();
        sourceOrders.addAll(ordersSnapshot.docs
            .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id})));
      }

      // 4. Lấy tất cả đơn hàng của phòng chính hiện tại để tính tổng số món ăn
      final destOrdersSnapshot = await db.collection('orders')
          .where('MaPhong', isEqualTo: phongChinh.maPhong)
          .get();
      final destOrders = destOrdersSnapshot.docs
          .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
          .toList();

      // 5. Thực hiện Batch write cập nhật
      final batch = db.batch();

      // Đổi phòng cho các đơn hàng nguồn -> sang phòng chính
      if (ordersSnapshot != null) {
        for (final doc in ordersSnapshot.docs) {
          batch.update(doc.reference, {'MaPhong': phongChinh.maPhong});
        }
      }

      // Đánh dấu các phòng nguồn là phòng PHỤ, set maPhongChinh để tài xế không thấy
      for (final pr in actualSourceRooms) {
        batch.update(db.collection('rooms').doc(pr.maPhong), {
          'TrangThaiPhong': 'Thành công',
          'trangThaiPhong': 'Thành công',
          'MaPhongChinh': phongChinh.maPhong,
          'maPhongChinh': phongChinh.maPhong,
        });
      }

      // Tính toán thông tin phòng chính mới
      final hubDaGop = nearbyHubs.where((h) => actualSourceRooms.any((pr) => pr.maHubGoc == h.maHub)).toList();
      final hubGopMoiIds = {...phongChinh.danhSachHubGop, ...hubDaGop.map((h) => h.maHub)}.toList();

      final destCount = destOrders.isNotEmpty ? destOrders.length : phongChinh.soThanhVien;
      final sourceCount = sourceOrders.isNotEmpty ? sourceOrders.length : actualSourceRooms.fold<int>(0, (s, r) => s + r.soThanhVien);
      final soThanhVienMoi = (destCount + sourceCount).clamp(1, 999);

      final totalItems = [...destOrders, ...sourceOrders]
          .fold<int>(0, (total, o) => total + o.danhSachMonAn.fold<int>(0, (s, i) => s + i.soLuong));

      final updatedRoom = phongChinh.copyWith(
        banKinhHienTai: banKinhMoRong,
        soThanhVien: soThanhVienMoi,
        tongSoMon: totalItems,
        danhSachHubGop: hubGopMoiIds,
      );

      batch.update(db.collection('rooms').doc(phongChinh.maPhong), {
        'BanKinhHienTai': banKinhMoRong,
        'SoThanhVien': soThanhVienMoi,
        'TongSoMon': totalItems,
        'DanhSachHubGop': hubGopMoiIds,
      });

      await batch.commit();

      return GopHubResult(
        phongDaCapNhat: updatedRoom,
        hubDaGop: hubDaGop,
        tongThanhVienSauGop: soThanhVienMoi,
      );
    } catch (e) {
      print('❌ Lỗi chayLogicGopHub Firestore: $e');
      return GopHubResult(
        phongDaCapNhat: phong,
        hubDaGop: [],
        tongThanhVienSauGop: phong.soThanhVien,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────
  // UTILS — Haversine
  // ─────────────────────────────────────────────────────────────

  /// Tinh khoang cach (met) giua 2 toa do GPS bang cong thuc Haversine
  static double _haversine(
      double lat1, double lng1, double lat2, double lng2) {
    const double R = 6371000;
    final dLat = _toRad(lat2 - lat1);
    final dLng = _toRad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) * cos(_toRad(lat2)) *
            sin(dLng / 2) * sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  static double _toRad(double deg) => deg * pi / 180;

  /// Khoang cach (met) giua 2 Hub — tien ich public cho UI
  static double khoangCachGiuaHub(HubModel a, HubModel b) =>
      _haversine(a.viDo, a.kinhDo, b.viDo, b.kinhDo);
}
