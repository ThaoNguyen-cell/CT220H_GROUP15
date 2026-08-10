import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';

/// Service tự động chốt đơn trên Firestore Cloud khi mốc 10:00 AM được kích hoạt
class CutOffService {
  CutOffService._();

  static bool _isProcessing = false;

  /// Khởi tạo listener tự động theo dõi mốc 10:00 AM để chốt Firestore
  /// LƯU Ý: KHÔNG gọi ngay khi init vì customOffset chưa được load từ Firestore!
  /// Chỉ kích hoạt từ timeNotifier listener hoặc sau khi initFirestoreSync hoàn tất.
  static void initAutoCutoffListener() {
    TimeHelper.timeNotifier.addListener(() {
      if (TimeHelper.daQua10h) {
        kiemTraVaChotDonFirestore();
      }
    });
    // KHÔNG gọi kiemTraVaChotDonFirestore() ở đây!
    // Nếu gọi ngay, customOffset = Duration.zero → now = giờ thật (23h) → lầm tưởng đã qua 10h
    // → chốt hết phòng dù mock time đang là 9:45!
  }

  /// Tự động duyệt & chốt các phòng/đơn trên Firestore khi qua 10:00 AM
  /// Phân biệt đúng nghiệp vụ:
  ///   - Phòng có ít nhất 1 đơn "Chắc chắn ăn" → TrangThaiPhong = 'Thành công'
  ///   - Phòng orphan (tất cả đơn là "Đảm bảo rẻ" và chưa đủ người) → Hủy đơn + Hoàn tiền
  static Future<void> kiemTraVaChotDonFirestore() async {
    if (!FirebaseCoreService.isInitialized || _isProcessing) return;
    if (!TimeHelper.daQua10h) return;

    _isProcessing = true;
    try {
      final db = FirebaseFirestore.instance;
      final ngayPhien = TimeHelper.layDanhSachNgayPhien();

      // 1. Lấy tất cả phòng đang gom của phiên hôm nay
      final roomSnap = await db.collection('rooms').get();
      if (roomSnap.docs.isEmpty) return;

      final phongCanXuLy = roomSnap.docs.where((doc) {
        final data = doc.data();
        final status = (data['TrangThaiPhong'] ?? data['trangThaiPhong'] ?? '').toString();
        final ngay = (data['NgayGiao'] ?? data['ngayGiao'] ?? '').toString();
        final dangGom = status == 'Đang gom' || status == 'Chờ chốt';
        // Chỉ xử lý phòng của phiên hôm nay (hoặc không có ngày)
        final hopLe = ngay.isEmpty || ngayPhien.contains(ngay);
        return dangGom && hopLe;
      }).toList();

      if (phongCanXuLy.isEmpty) return;

      print('⏰ [CutOffService] Xử lý ${phongCanXuLy.length} phòng đang gom lúc 10:00...');

      for (final phongDoc in phongCanXuLy) {
        final maPhong = phongDoc.id;

        // 2. Lấy tất cả đơn trong phòng này
        final orderSnap = await db.collection('orders')
            .where('MaPhong', isEqualTo: maPhong)
            .get();
        final orderSnap2 = await db.collection('orders')
            .where('maPhong', isEqualTo: maPhong)
            .get();

        final Map<String, dynamic> allOrderDocs = {};
        for (var d in orderSnap.docs) allOrderDocs[d.id] = {...d.data(), 'MaDonHang': d.id, '_ref': d.reference};
        for (var d in orderSnap2.docs) allOrderDocs[d.id] = {...d.data(), 'MaDonHang': d.id, '_ref': d.reference};

        final donChoChot = allOrderDocs.values.where((d) {
          final st = (d['TrangThaiDonHang'] ?? d['trangThaiDonHang'] ?? '').toString();
          return st == 'Chờ chốt' || st == 'Đang gom';
        }).toList();

        if (donChoChot.isEmpty) {
          // Phòng không có đơn chờ chốt — chỉ cập nhật trạng thái phòng
          await db.collection('rooms').doc(maPhong).update({
            'TrangThaiPhong': 'Thành công',
            'trangThaiPhong': 'Thành công',
            'TrangThaiBep': 'Đang chuẩn bị',
            'trangThaiBep': 'Đang chuẩn bị',
            'ThoiGianChot': TimeHelper.now.toIso8601String(),
          });
          continue;
        }

        // 3. Phân loại đơn trong phòng
        final donChacChanAn = donChoChot.where((d) =>
            (d['LuaChonCaiDat'] ?? d['luaChonCaiDat'] ?? 'Chắc chắn ăn').toString() == 'Chắc chắn ăn'
        ).toList();
        final donDamBaoRe = donChoChot.where((d) =>
            (d['LuaChonCaiDat'] ?? d['luaChonCaiDat'] ?? '').toString() == 'Đảm bảo rẻ'
        ).toList();

        // 4. Quyết định xử lý phòng
        if (donChacChanAn.isNotEmpty) {
          // Phòng có ít nhất 1 người "Chắc chắn ăn" → Chốt thành công
          final batchRoom = db.batch();
          batchRoom.update(db.collection('rooms').doc(maPhong), {
            'TrangThaiPhong': 'Thành công',
            'trangThaiPhong': 'Thành công',
            'TrangThaiBep': 'Đang chuẩn bị',
            'trangThaiBep': 'Đang chuẩn bị',
            'ThoiGianChot': TimeHelper.now.toIso8601String(),
          });

          // Chuyển tất cả đơn "Chắc chắn ăn" sang "Đang giao"
          for (final don in donChacChanAn) {
            final ref = don['_ref'] as DocumentReference;
            batchRoom.update(ref, {
              'TrangThaiDonHang': 'Đang giao',
              'trangThaiDonHang': 'Đang giao',
              'ThoiGianChot': TimeHelper.now.toIso8601String(),
            });
          }

          // Hủy các đơn "Đảm bảo rẻ" trong cùng phòng + hoàn tiền
          for (final don in donDamBaoRe) {
            final ref = don['_ref'] as DocumentReference;
            batchRoom.update(ref, {
              'TrangThaiDonHang': 'Đã hủy tự động',
              'trangThaiDonHang': 'Đã hủy tự động',
              'ThoiGianChot': TimeHelper.now.toIso8601String(),
            });
            // Hoàn tiền tạm khóa vào ví khách
            await _hoanTienVi(db, don);
          }

          await batchRoom.commit();
          print('✅ [CutOffService] Phòng $maPhong: Chốt THÀNH CÔNG '
              '(${donChacChanAn.length} đơn giao, ${donDamBaoRe.length} đơn hoàn tiền)');
        } else {
          // Phòng toàn "Đảm bảo rẻ" và không gộp được → Phòng thất bại
          final batchFail = db.batch();
          batchFail.update(db.collection('rooms').doc(maPhong), {
            'TrangThaiPhong': 'Thất bại',
            'trangThaiPhong': 'Thất bại',
            'ThoiGianChot': TimeHelper.now.toIso8601String(),
          });

          // Hủy toàn bộ đơn + hoàn tiền
          for (final don in donDamBaoRe) {
            final ref = don['_ref'] as DocumentReference;
            batchFail.update(ref, {
              'TrangThaiDonHang': 'Đã hủy tự động',
              'trangThaiDonHang': 'Đã hủy tự động',
              'ThoiGianChot': TimeHelper.now.toIso8601String(),
            });
          }

          await batchFail.commit();

          // Hoàn tiền ngoài batch (vì cần đọc ví trước khi cộng)
          for (final don in donDamBaoRe) {
            await _hoanTienVi(db, don);
          }

          print('❌ [CutOffService] Phòng $maPhong: THẤT BẠI '
              '(${donDamBaoRe.length} đơn "Đảm bảo rẻ" đã hoàn tiền)');
        }
      }
    } catch (e) {
      print('⚠️ Lỗi kiemTraVaChotDonFirestore: $e');
    } finally {
      _isProcessing = false;
    }
  }

  /// Hoàn tiền tạm khóa vào ví khách hàng sau khi hủy đơn "Đảm bảo rẻ"
  static Future<void> _hoanTienVi(FirebaseFirestore db, Map<String, dynamic> don) async {
    try {
      final maKhach = (don['MaKhachHang'] ?? don['maKhachHang'] ?? '').toString();
      final soTienTamKhoa = (don['SoTienTamKhoa'] ?? don['soTienTamKhoa'] ?? 0) as num;
      if (maKhach.isEmpty || soTienTamKhoa <= 0) return;

      final userRef = db.collection('users').doc(maKhach);
      final userSnap = await userRef.get();
      if (!userSnap.exists) return;

      final userData = userSnap.data()!;
      final currentBalance = (userData['SoDuVi'] ?? 0.0) as num;
      await userRef.update({
        'SoDuVi': currentBalance + soTienTamKhoa,
        'soDuVi': currentBalance + soTienTamKhoa,
      });

      // Ghi lịch sử giao dịch hoàn tiền
      final maDon = (don['MaDonHang'] ?? don['maDonHang'] ?? '').toString();
      final txRef = db.collection('wallet_transactions')
          .doc('TX_HOAN_DAMBAORE_${DateTime.now().millisecondsSinceEpoch}');
      final now = TimeHelper.now;
      await txRef.set({
        'maGiaoDich': txRef.id,
        'maKhachHang': maKhach,
        'loaiGiaoDich': 'hoan_tien_huy',
        'soTien': soTienTamKhoa,
        'noiDung': 'Hoàn tiền đơn "Đảm bảo rẻ" (Phòng không đủ người)',
        'thoiGian': '${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')} - ${now.day.toString().padLeft(2,'0')}/${now.month.toString().padLeft(2,'0')}/${now.year}',
        'maDonHang': maDon,
        'createdAt': FieldValue.serverTimestamp(),
      });
      print('  💰 Hoàn ${soTienTamKhoa}đ vào ví $maKhach (đơn $maDon)');
    } catch (e) {
      print('  ⚠️ Lỗi hoàn tiền ví: $e');
    }
  }
} // end class CutOffService
