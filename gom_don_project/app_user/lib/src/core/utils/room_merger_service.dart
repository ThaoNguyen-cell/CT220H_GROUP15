import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/hub_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/services/cutoff_policy.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';
import 'package:shared/test/mock_data.dart';

/// ============================================================
/// ROOM MERGER SERVICE — Logic Bán Kính Động & Gộp Hub (CR-COR02)
/// ============================================================

class GopHubResult {
  /// Phòng chính sau khi đã được cập nhật (banKinh, danhSachHubGop, soThanhVien)
  final RoomModel phongDaCapNhat;

  /// Danh sách Hub đã được gộp vào phòng này
  final List<HubModel> hubDaGop;

  /// Tổng số thành viên sau khi gộp
  final int tongThanhVienSauGop;

  /// Danh sách mã phòng phụ đã bị hấp thụ (dùng để chống gộp lặp ở HomeController)
  final List<String> maPhongPhuDaGop;

  /// true nếu có ít nhất 1 Hub được gộp
  bool get daGopDuocHub => hubDaGop.isNotEmpty;

  const GopHubResult({
    required this.phongDaCapNhat,
    required this.hubDaGop,
    required this.tongThanhVienSauGop,
    this.maPhongPhuDaGop = const [],
  });
}

class RoomMergerService {
  // ─────────────────────────────────────────────────────────────
  // CONSTANTS — Quy tắc nghiệp vụ
  // ─────────────────────────────────────────────────────────────

  /// Giờ nới bán kính: 9 giờ 30 phút
  static const int _gioNoRong = 9;
  static const int _phutNoRong = 30;

  /// Bán kính mở rộng (mét) sau 9h30
  static const int banKinhMoRong = 1000;

  /// Bán kính mặc định (mét) trước 9h30
  static const int banKinhMacDinh = 500;

  /// Ngưỡng số thành viên tối đa để gộp phòng (< 6 tức là <= 5)
  static const int nguongGop = 6;

  /// Giới hạn cứng mảng whereIn của Cloud Firestore (tối đa 30 phần tử)
  static const int maxWhereIn = 30;

  // ─────────────────────────────────────────────────────────────
  // 1. KIỂM TRA THỜI GIAN & TIỆN ÍCH THUẦN (CR-COR02)
  // ─────────────────────────────────────────────────────────────

  /// Kiểm tra giờ hiện tại đã đến 9h30 chưa — dùng TimeHelper để hỗ trợ giờ giả lập Dev
  static bool daDenoGioNoRong({bool giasLapNoRong = false}) {
    if (giasLapNoRong) return true;
    final now = TimeHelper.now;
    if (now.hour > _gioNoRong) return true;
    if (now.hour == _gioNoRong && now.minute >= _phutNoRong) return true;
    return false;
  }

  /// Kiểm tra phòng có đủ điều kiện để chạy logic gộp Hub
  /// - Đã qua 9h30
  /// - Phòng đang gom và chưa bị gộp thành phòng phụ (maPhongChinh == null)
  static bool canNoRong(RoomModel room, {bool giasLapNoRong = false}) {
    final chuaBiGop = room.maPhongChinh == null || room.maPhongChinh!.isEmpty;
    return daDenoGioNoRong(giasLapNoRong: giasLapNoRong) && room.dangGom && chuaBiGop;
  }

  /// CR-COR02: Công thức đếm tổng số phần món thống nhất giữa nhánh Online & Offline
  /// (tính theo tổng `item.soLuong` thay vì `danhSachMonAn.length`)
  static int tinhTongSoMon(List<OrderModel> orders) {
    return orders.fold<int>(
      0,
      (total, o) => total + o.danhSachMonAn.fold<int>(0, (s, item) => s + item.soLuong),
    );
  }

  /// CR-COR02: Kiểm tra 2 phòng có cùng phiên ngày giao hợp lệ để gộp không
  /// (bắt buộc cả 2 phòng đều có `ngayGiao` khác rỗng và trùng khớp nhau).
  static bool cungNgayPhienHopLe(String ngayA, String ngayB) {
    final a = ngayA.trim();
    final b = ngayB.trim();
    return a.isNotEmpty && b.isNotEmpty && a == b;
  }

  /// CR-COR02: Chia lô danh sách mã phòng cho truy vấn Firestore `whereIn` (<= 30 IDs/query)
  static List<List<T>> chiaLoTruyVan<T>(List<T> items, {int maxIn = maxWhereIn}) {
    return CutOffPolicy.chiaLo(items, kichThuocLo: maxIn);
  }

  // ─────────────────────────────────────────────────────────────
  // 2. NỚI BÁN KÍNH
  // ─────────────────────────────────────────────────────────────

  /// Nới bán kính phòng từ 500m -> 1000m
  static RoomModel moRongBanKinh(RoomModel room) {
    final phongMoi = room.copyWith(
      banKinhHienTai: banKinhMoRong,
    );
    final idx = MockData.mockRooms.indexWhere((r) => r.maPhong == room.maPhong);
    if (idx != -1) MockData.mockRooms[idx] = phongMoi;
    return phongMoi;
  }

  // ─────────────────────────────────────────────────────────────
  // 3. TÌM HUB LÂN CẬN
  // ─────────────────────────────────────────────────────────────

  /// Tìm các Hub nằm trong bán kính [banKinhMet] từ Hub gốc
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
        final cmp = dA.compareTo(dB);
        return cmp != 0 ? cmp : a.maHub.compareTo(b.maHub);
      });
  }

  // ─────────────────────────────────────────────────────────────
  // 4. QUY TẮC CHỌN PHÒNG CHÍNH TẤT ĐỊNH (STRICT WEAK ORDERING — CR-COR02)
  // ─────────────────────────────────────────────────────────────

  /// CR-COR02: Bộ so sánh thứ tự toàn phần (total order comparator) để chọn PHÒNG CHÍNH:
  ///   1. Số thành viên nhiều hơn đứng trước (giảm số đơn phải di chuyển).
  ///   2. Tổng số món nhiều hơn đứng trước.
  ///   3. Thời gian tạo sớm hơn đứng trước.
  ///   4. Tiêu chí phân định tất định (tie-breaker): `maPhong` tăng dần theo từ điển.
  /// Trả về < 0 nếu a ưu tiên hơn b, > 0 nếu b ưu tiên hơn a, == 0 khi cùng phòng.
  static int soSanhUuTienPhong(RoomModel a, RoomModel b) {
    if (a.soThanhVien != b.soThanhVien) {
      return b.soThanhVien.compareTo(a.soThanhVien);
    }
    if (a.tongSoMon != b.tongSoMon) {
      return b.tongSoMon.compareTo(a.tongSoMon);
    }
    if (a.thoiGianTao.isNotEmpty && b.thoiGianTao.isNotEmpty) {
      final timeCmp = a.thoiGianTao.compareTo(b.thoiGianTao);
      if (timeCmp != 0) return timeCmp;
    } else if (a.thoiGianTao.isNotEmpty != b.thoiGianTao.isNotEmpty) {
      return a.thoiGianTao.isNotEmpty ? -1 : 1;
    }
    return a.maPhong.compareTo(b.maPhong);
  }

  /// Giữ tương thích ngược với caller cũ: true nếu phòng A ưu tiên hơn phòng B
  static bool laPhongUuTienHon(RoomModel a, RoomModel b) =>
      soSanhUuTienPhong(a, b) < 0;

  /// Lấy phòng "đang gom" của Hub lân cận (nếu có) và đủ điều kiện gộp
  /// So sánh chặt: cùng quán, cùng ngày phiên hợp lệ, chưa bị gộp thành phòng phụ và < 6 người
  static RoomModel? timPhongCanGop(
    HubModel hubLanCan,
    String ngayGiao,
    String maQuan,
  ) {
    if (ngayGiao.trim().isEmpty) return null;
    try {
      return MockData.mockRooms.firstWhere(
        (r) =>
            r.maHubGoc == hubLanCan.maHub &&
            cungNgayPhienHopLe(r.ngayGiao, ngayGiao) &&
            r.dangGom &&
            (r.maPhongChinh == null || r.maPhongChinh!.isEmpty) &&
            r.maQuan == maQuan &&
            r.soThanhVien < nguongGop,
      );
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // 5. GỘP PHÒNG (OFFLINE / MOCKDATA) — CR-COR02
  // ─────────────────────────────────────────────────────────────

  /// Gộp phòng Hub lân cận vào phòng nhận hàng (nhánh Offline/MockData):
  /// - Di chuyển đơn hàng sang phòng chính
  /// - Tính đúng tổng số phần món bằng `tinhTongSoMon()`
  /// - Tính lại `phiShipThucTe` cho TOÀN BỘ đơn trong phòng chính sau khi gộp
  static RoomModel gopVaoPhong({
    required RoomModel phongNguon,
    required RoomModel phongNhanHang,
  }) {
    final soDonChuyen = MockData.moveOrdersBetweenRooms(
      maPhongNguon: phongNguon.maPhong,
      maPhongDich: phongNhanHang.maPhong,
    );

    final donMoi = MockData.getOrdersByRoom(phongNhanHang.maPhong);
    final soMonGop = tinhTongSoMon(donMoi);
    final soThanhVienMoi = phongNhanHang.soThanhVien + soDonChuyen;

    // CR-COR02: Cập nhật lại phiShipThucTe cho tất cả đơn thuộc phòng chính sau khi gộp
    for (int i = 0; i < MockData.mockOrders.length; i++) {
      final order = MockData.mockOrders[i];
      if (order.maPhong == phongNhanHang.maPhong) {
        final phiShipMoi =
            CutOffPolicy.tinhPhiShipThucTe(order.phiShipGoc, soThanhVienMoi);
        MockData.mockOrders[i] = order.copyWith(phiShipThucTe: phiShipMoi);
      }
    }

    final idxNguon = MockData.mockRooms
        .indexWhere((r) => r.maPhong == phongNguon.maPhong);
    if (idxNguon != -1) {
      MockData.mockRooms[idxNguon] = phongNguon.copyWith(
        trangThaiPhong: 'Thành công',
        maPhongChinh: phongNhanHang.maPhong,
      );
    }

    final hubGopMoi = <String>{
      ...phongNhanHang.danhSachHubGop,
      phongNguon.maHubGoc,
    }.toList();
    final phongCapNhat = phongNhanHang.copyWith(
      banKinhHienTai: banKinhMoRong,
      soThanhVien: soThanhVienMoi,
      tongSoMon: soMonGop,
      danhSachHubGop: hubGopMoi,
    );

    final idxNhan = MockData.mockRooms
        .indexWhere((r) => r.maPhong == phongNhanHang.maPhong);
    if (idxNhan != -1) MockData.mockRooms[idxNhan] = phongCapNhat;

    return phongCapNhat;
  }

  // ─────────────────────────────────────────────────────────────
  // 6. HÀM CHÍNH — PIPELINE GỘP HUB (CR-COR02)
  // ─────────────────────────────────────────────────────────────

  /// Chạy toàn bộ pipeline gộp Hub cho một phòng cụ thể.
  static Future<GopHubResult> chayLogicGopHub(
    RoomModel phong,
    HubModel hubGoc, {
    bool giasLapNoRong = false,
  }) async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 200));
      if (!canNoRong(phong, giasLapNoRong: giasLapNoRong)) {
        return GopHubResult(
          phongDaCapNhat: phong,
          hubDaGop: const [],
          tongThanhVienSauGop: phong.soThanhVien,
        );
      }

      final RoomModel phongHienTai = moRongBanKinh(phong);
      final hubLanCan = timHubTrongBanKinh(hubGoc, banKinhMoRong.toDouble());

      if (hubLanCan.isEmpty || phong.ngayGiao.trim().isEmpty) {
        return GopHubResult(
          phongDaCapNhat: phongHienTai,
          hubDaGop: const [],
          tongThanhVienSauGop: phongHienTai.soThanhVien,
        );
      }

      final candidateRooms = <RoomModel>[phongHienTai];
      final ngayGiao = phong.ngayGiao;
      final maQuan = phong.maQuan;

      for (final hub in hubLanCan) {
        final phongNguon = timPhongCanGop(hub, ngayGiao, maQuan);
        if (phongNguon != null && phongNguon.maPhong != phongHienTai.maPhong) {
          candidateRooms.add(phongNguon);
        }
      }

      if (candidateRooms.length == 1) {
        return GopHubResult(
          phongDaCapNhat: phongHienTai,
          hubDaGop: const [],
          tongThanhVienSauGop: phongHienTai.soThanhVien,
        );
      }

      // CR-COR02: Sắp xếp tất định bằng strict weak ordering
      candidateRooms.sort(soSanhUuTienPhong);

      final phongChinh = candidateRooms.first;
      final phongPhuList = candidateRooms.sublist(1);

      RoomModel phongKetQua = phongChinh;
      final List<HubModel> hubDaGop = [];
      final List<String> maPhongPhuDaGop = [];

      for (final pr in phongPhuList) {
        phongKetQua = gopVaoPhong(
          phongNguon: pr,
          phongNhanHang: phongKetQua,
        );
        maPhongPhuDaGop.add(pr.maPhong);
        final hub = MockData.mockHubs.firstWhere(
          (h) => h.maHub == pr.maHubGoc,
          orElse: () => hubGoc,
        );
        hubDaGop.add(hub);
      }

      return GopHubResult(
        phongDaCapNhat: phongKetQua,
        hubDaGop: hubDaGop,
        tongThanhVienSauGop: phongKetQua.soThanhVien,
        maPhongPhuDaGop: maPhongPhuDaGop,
      );
    }

    try {
      final db = FirebaseFirestore.instance;

      // 1. Lấy toàn bộ Hub từ Firestore để tìm Hub lân cận trong 1000m
      final allHubsSnapshot = await db.collection('hubs').get();
      final allHubs = allHubsSnapshot.docs
          .map((doc) => HubModel.fromJson({...doc.data(), 'MaHub': doc.id}))
          .toList();

      final nearbyHubs = timHubTrongBanKinh(
        hubGoc,
        banKinhMoRong.toDouble(),
        allHubs: allHubs,
      );

      if (nearbyHubs.isEmpty || phong.ngayGiao.trim().isEmpty) {
        final roomRef = db.collection('rooms').doc(phong.maPhong);
        final updatedRoom = phong.copyWith(banKinhHienTai: banKinhMoRong);
        await roomRef.update({
          'BanKinhHienTai': banKinhMoRong,
          'banKinhHienTai': banKinhMoRong,
        });
        return GopHubResult(
          phongDaCapNhat: updatedRoom,
          hubDaGop: const [],
          tongThanhVienSauGop: updatedRoom.soThanhVien,
        );
      }

      // 2. Truy vấn các phòng đang gom và lọc chặt theo cùng quán + cùng ngày phiên + chưa bị gộp
      final nearbyHubIds = nearbyHubs.map((h) => h.maHub).toSet();
      final roomsSnapshot = await db
          .collection('rooms')
          .where('TrangThaiPhong', isEqualTo: 'Đang gom')
          .get();

      final phongNguonList = roomsSnapshot.docs
          .map((doc) => RoomModel.fromJson({...doc.data(), 'MaPhong': doc.id}))
          .where((r) {
            final isNearby = nearbyHubIds.contains(r.maHubGoc);
            final isSmall = r.soThanhVien < nguongGop;
            final isSameQuan = r.maQuan == phong.maQuan;
            final isSameDay = cungNgayPhienHopLe(r.ngayGiao, phong.ngayGiao);
            final isNotSelf = r.maPhong != phong.maPhong;
            final isNotSubRoom = r.maPhongChinh == null || r.maPhongChinh!.isEmpty;
            return isNearby && isSmall && isSameQuan && isSameDay && isNotSelf && isNotSubRoom;
          })
          .toList();

      if (phongNguonList.isEmpty) {
        final roomRef = db.collection('rooms').doc(phong.maPhong);
        final updatedRoom = phong.copyWith(banKinhHienTai: banKinhMoRong);
        await roomRef.update({
          'BanKinhHienTai': banKinhMoRong,
          'banKinhHienTai': banKinhMoRong,
        });
        return GopHubResult(
          phongDaCapNhat: updatedRoom,
          hubDaGop: const [],
          tongThanhVienSauGop: updatedRoom.soThanhVien,
        );
      }

      // CR-COR02: Chọn PHÒNG CHÍNH tất định bằng strict weak ordering
      final candidateRooms = [phong, ...phongNguonList];
      candidateRooms.sort(soSanhUuTienPhong);

      final phongChinh = candidateRooms.first;
      final actualSourceRooms =
          candidateRooms.where((r) => r.maPhong != phongChinh.maPhong).toList();

      // 3. Truy vấn đơn hàng của phòng nguồn theo lô whereIn <= 30 phần tử (CR-COR02)
      final phongNguonIds = actualSourceRooms.map((r) => r.maPhong).toList();
      final Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> sourceOrderDocs = {};
      for (final chunk in chiaLoTruyVan(phongNguonIds)) {
        final snap1 = await db.collection('orders').where('MaPhong', whereIn: chunk).get();
        final snap2 = await db.collection('orders').where('maPhong', whereIn: chunk).get();
        for (final doc in snap1.docs) {
          sourceOrderDocs[doc.id] = doc;
        }
        for (final doc in snap2.docs) {
          sourceOrderDocs[doc.id] = doc;
        }
      }

      // 4. Truy vấn đơn hàng hiện có của phòng chính
      final destSnap1 =
          await db.collection('orders').where('MaPhong', isEqualTo: phongChinh.maPhong).get();
      final destSnap2 =
          await db.collection('orders').where('maPhong', isEqualTo: phongChinh.maPhong).get();
      final Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> destOrderDocs = {};
      for (final doc in destSnap1.docs) {
        destOrderDocs[doc.id] = doc;
      }
      for (final doc in destSnap2.docs) {
        destOrderDocs[doc.id] = doc;
      }

      // 5. CR-COR02: Chốt trạng thái gộp phòng trong Firestore Transaction nguyên tử
      //    để chống gộp trùng / ghi đè sai khi nhiều thiết bị chạy song song lúc 09:30 AM.
      final List<RoomModel> committedSources = [];
      int finalMemberCount = phongChinh.soThanhVien;
      int finalTotalItems = phongChinh.tongSoMon;
      List<String> finalHubGopIds = List<String>.from(phongChinh.danhSachHubGop);

      await db.runTransaction((transaction) async {
        final mainRef = db.collection('rooms').doc(phongChinh.maPhong);
        final mainSnap = await transaction.get(mainRef);
        if (!mainSnap.exists) return;

        final mainData = mainSnap.data()!;
        final mainStatus =
            (mainData['TrangThaiPhong'] ?? mainData['trangThaiPhong'] ?? '').toString().trim();
        final mainParent =
            (mainData['MaPhongChinh'] ?? mainData['maPhongChinh'] ?? '').toString().trim();
        if (mainStatus != 'Đang gom' || mainParent.isNotEmpty) {
          return; // Phòng chính đã đóng hoặc đã bị hấp thụ bởi phiên khác
        }

        final validSources = <RoomModel>[];
        for (final src in actualSourceRooms) {
          final srcRef = db.collection('rooms').doc(src.maPhong);
          final srcSnap = await transaction.get(srcRef);
          if (!srcSnap.exists) continue;
          final srcData = srcSnap.data()!;
          final srcStatus =
              (srcData['TrangThaiPhong'] ?? srcData['trangThaiPhong'] ?? '').toString().trim();
          final srcParent =
              (srcData['MaPhongChinh'] ?? srcData['maPhongChinh'] ?? '').toString().trim();
          if (srcStatus == 'Đang gom' && srcParent.isEmpty) {
            validSources.add(RoomModel.fromJson({...srcData, 'MaPhong': srcSnap.id}));
          }
        }

        if (validSources.isEmpty) return;

        final validSourceIdSet = validSources.map((r) => r.maPhong).toSet();
        final validSourceOrders = sourceOrderDocs.values
            .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
            .where((o) => validSourceIdSet.contains(o.maPhong))
            .toList();
        final destOrders = destOrderDocs.values
            .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
            .toList();

        final freshMain = RoomModel.fromJson({...mainData, 'MaPhong': mainSnap.id});
        final destCount = destOrders.isNotEmpty ? destOrders.length : freshMain.soThanhVien;
        final sourceCount = validSourceOrders.isNotEmpty
            ? validSourceOrders.length
            : validSources.fold<int>(0, (s, r) => s + r.soThanhVien);

        finalMemberCount = (destCount + sourceCount).clamp(1, 999);
        finalTotalItems = tinhTongSoMon([...destOrders, ...validSourceOrders]);
        finalHubGopIds = <String>{
          ...freshMain.danhSachHubGop,
          ...validSources.map((s) => s.maHubGoc),
        }.toList();

        for (final src in validSources) {
          transaction.update(db.collection('rooms').doc(src.maPhong), {
            'TrangThaiPhong': 'Thành công',
            'trangThaiPhong': 'Thành công',
            'MaPhongChinh': phongChinh.maPhong,
            'maPhongChinh': phongChinh.maPhong,
          });
        }

        transaction.update(mainRef, {
          'BanKinhHienTai': banKinhMoRong,
          'banKinhHienTai': banKinhMoRong,
          'SoThanhVien': finalMemberCount,
          'soThanhVien': finalMemberCount,
          'TongSoMon': finalTotalItems,
          'tongSoMon': finalTotalItems,
          'DanhSachHubGop': finalHubGopIds,
          'danhSachHubGop': finalHubGopIds,
        });

        committedSources.addAll(validSources);
      });

      if (committedSources.isEmpty) {
        return GopHubResult(
          phongDaCapNhat: phong,
          hubDaGop: const [],
          tongThanhVienSauGop: phong.soThanhVien,
        );
      }

      // 6. CR-COR02: Chuyển phòng & TÍNH LẠI PhiShipThucTe cho TOÀN BỘ đơn (phòng nguồn + phòng chính)
      //    chia lô <= 450 thao tác/WriteBatch để không vấp trần 500 ops của Firestore.
      final committedSourceIds = committedSources.map((r) => r.maPhong).toSet();
      final Map<String, QueryDocumentSnapshot<Map<String, dynamic>>> allOrdersToUpdate = {};
      for (final entry in destOrderDocs.entries) {
        allOrdersToUpdate[entry.key] = entry.value;
      }
      for (final entry in sourceOrderDocs.entries) {
        final data = entry.value.data();
        final mp = (data['MaPhong'] ?? data['maPhong'] ?? '').toString();
        if (committedSourceIds.contains(mp)) {
          allOrdersToUpdate[entry.key] = entry.value;
        }
      }

      for (final chunk in CutOffPolicy.chiaLo(allOrdersToUpdate.values.toList())) {
        final batch = db.batch();
        for (final doc in chunk) {
          final data = doc.data();
          final rawGoc = data['PhiShipGoc'] ?? data['phiShipGoc'];
          final phiShipGoc = (rawGoc is num && rawGoc > 0)
              ? rawGoc.toInt()
              : CutOffPolicy.phiShipMacDinh;
          final phiShipMoi =
              CutOffPolicy.tinhPhiShipThucTe(phiShipGoc, finalMemberCount);
          batch.update(doc.reference, {
            'MaPhong': phongChinh.maPhong,
            'maPhong': phongChinh.maPhong,
            'PhiShipThucTe': phiShipMoi,
            'phiShipThucTe': phiShipMoi,
          });
        }
        await batch.commit();
      }

      final hubDaGop = nearbyHubs
          .where((h) => committedSources.any((pr) => pr.maHubGoc == h.maHub))
          .toList();
      final updatedRoom = phongChinh.copyWith(
        banKinhHienTai: banKinhMoRong,
        soThanhVien: finalMemberCount,
        tongSoMon: finalTotalItems,
        danhSachHubGop: finalHubGopIds,
      );

      return GopHubResult(
        phongDaCapNhat: updatedRoom,
        hubDaGop: hubDaGop,
        tongThanhVienSauGop: finalMemberCount,
        maPhongPhuDaGop: committedSourceIds.toList(),
      );
    } catch (e) {
      print('❌ Lỗi chayLogicGopHub Firestore: $e');
      return GopHubResult(
        phongDaCapNhat: phong,
        hubDaGop: const [],
        tongThanhVienSauGop: phong.soThanhVien,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────
  // UTILS — Haversine
  // ─────────────────────────────────────────────────────────────

  /// Tính khoảng cách (mét) giữa 2 tọa độ GPS bằng công thức Haversine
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

  /// Khoảng cách (mét) giữa 2 Hub — tiện ích public cho UI
  static double khoangCachGiuaHub(HubModel a, HubModel b) =>
      _haversine(a.viDo, a.kinhDo, b.viDo, b.kinhDo);
}
