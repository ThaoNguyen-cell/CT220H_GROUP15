import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/services/time_helper.dart';
import 'package:shared/services/cutoff_service.dart';
import 'package:shared/test/mock_data.dart';

/// Controller: Xử lý đơn tổng bếp (Bulk Order)
class KitchenDashboardController {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Ánh xạ email đăng nhập sang MaQuan
  static String layMaQuanTuEmail(String? email) {
    if (email == null) return 'QA001';
    if (email.contains('merchant1')) return 'QA001'; // Cơm Tấm Bà Ba
    if (email.contains('merchant2')) return 'QA002'; // Bún Bò Huế Cô Hạnh
    if (email.contains('merchant3')) return 'QA003'; // Bánh Mì Huỳnh Hoa / Cháo Ếch
    return 'QA001';
  }

  /// Lấy danh sách các phòng gom có đơn ĐÃ CHỐT THÀNH CÔNG trong ngày HÔM NAY thuộc về Quán này (Loại bỏ đơn quá khứ)
  Future<List<RoomModel>> layDanhSachPhongCuaQuan(String maQuan) async {
    final daQua10h = TimeHelper.daQua10h;
    if (daQua10h) {
      await CutOffService.kiemTraVaChotDonFirestore();
    }

    final now = TimeHelper.now;
    final todayStr = '${now.year}-${_pad(now.month)}-${_pad(now.day)}';

    if (!FirebaseCoreService.isInitialized) {
      final list = MockData.mockRooms
          .where((r) => r.maQuan == maQuan && (r.ngayGiao == todayStr || r.ngayGiao.isEmpty) && (r.trangThaiPhong == 'Thành công' || daQua10h))
          .toList();
      return list;
    }
    try {
      final snapshot = await _db.collection('rooms').get();
      if (snapshot.docs.isEmpty) {
        return [];
      }

      final allRooms = snapshot.docs
          .map((doc) => RoomModel.fromJson({...doc.data(), 'MaPhong': doc.id}))
          .toList();

      final roomsForMerchant = allRooms
          .where((r) {
            final isSameMerchant = r.maQuan == maQuan;
            final isToday = r.ngayGiao == todayStr || r.ngayGiao.isEmpty;
            final isClosedSuccess = r.trangThaiPhong == 'Thành công' || (daQua10h && r.trangThaiPhong != 'Thất bại');
            return isSameMerchant && isToday && isClosedSuccess;
          })
          .toList();

      return roomsForMerchant;
    } catch (e) {
      print('❌ Lỗi layDanhSachPhongCuaQuan Firestore: $e');
      return [];
    }
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');

  /// Tính đơn tổng: gom nhóm số lượng theo tên món cho quán cụ thể trong phòng
  Future<Map<String, int>> layDonTong(String maPhong, {required String maQuan}) async {
    if (!FirebaseCoreService.isInitialized) {
      return MockData.getBulkOrder(maPhong);
    }
    try {
      final snapshot = await _db
          .collection('orders')
          .where('MaPhong', isEqualTo: maPhong)
          .get();

      var docs = snapshot.docs;
      if (docs.isEmpty) {
        final snap2 = await _db
            .collection('orders')
            .where('maPhong', isEqualTo: maPhong)
            .get();
        docs = snap2.docs;
      }

      final orders = docs
          .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
          .where((o) => (o.maQuan == maQuan || o.maQuan.isEmpty) && (o.thanhCong || o.daGiao || o.choChot))
          .toList();

      final Map<String, int> bulk = {};
      for (var order in orders) {
        for (var item in order.danhSachMonAn) {
          bulk[item.tenMon] = (bulk[item.tenMon] ?? 0) + item.soLuong;
        }
      }

      return bulk;
    } catch (e) {
      print('❌ Lỗi layDonTong Firestore: $e');
      return {};
    }
  }

  /// Lấy danh sách ghi chú riêng của từng khách để bếp chú ý
  Future<List<Map<String, dynamic>>> layGhiChuRieng(String maPhong, {required String maQuan}) async {
    if (!FirebaseCoreService.isInitialized) {
      return [];
    }
    try {
      final snapshot = await _db
          .collection('orders')
          .where('MaPhong', isEqualTo: maPhong)
          .get();

      var docs = snapshot.docs;
      if (docs.isEmpty) {
        final snap2 = await _db
            .collection('orders')
            .where('maPhong', isEqualTo: maPhong)
            .get();
        docs = snap2.docs;
      }

      final orders = docs
          .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
          .where((o) => o.maQuan == maQuan || o.maQuan.isEmpty)
          .toList();

      final List<Map<String, dynamic>> notes = [];
      for (var order in orders) {
        for (var item in order.danhSachMonAn) {
          if (item.ghiChuMon != null && item.ghiChuMon!.isNotEmpty) {
            notes.add({
              'tenMon': item.tenMon,
              'khach': order.tenKhachHang,
              'ghiChu': item.ghiChuMon!,
            });
          }
        }
      }
      return notes;
    } catch (e) {
      print('❌ Lỗi layGhiChuRieng Firestore: $e');
      return [];
    }
  }

  /// Lấy danh sách từng đơn lẻ để làm Bảng đóng gói Packing List
  Future<List<OrderModel>> layDanhSachDonPacking(String maPhong, {required String maQuan}) async {
    if (!FirebaseCoreService.isInitialized) {
      return MockData.getOrdersByRoom(maPhong);
    }
    try {
      final snapshot = await _db
          .collection('orders')
          .where('MaPhong', isEqualTo: maPhong)
          .get();

      var docs = snapshot.docs;
      if (docs.isEmpty) {
        final snap2 = await _db
            .collection('orders')
            .where('maPhong', isEqualTo: maPhong)
            .get();
        docs = snap2.docs;
      }

      final list = docs
          .map((doc) => OrderModel.fromJson({...doc.data(), 'MaDonHang': doc.id}))
          .where((o) => o.maQuan == maQuan || o.maQuan.isEmpty)
          .toList();

      return list;
    } catch (e) {
      print('❌ Lỗi layDanhSachDonPacking Firestore: $e');
      return [];
    }
  }

  /// Cập nhật trạng thái Bếp (Chờ chốt -> Đang nấu -> Đang đóng gói -> Sẵn sàng giao)
  Future<void> capNhatTrangThaiBep(String maPhong, String trangThaiBep) async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 300));
      print('✅ [MOCK] Bếp phòng $maPhong đổi sang trạng thái: $trangThaiBep');
      return;
    }
    try {
      await _db.collection('rooms').doc(maPhong).update({
        'TrangThaiBep': trangThaiBep,
        if (trangThaiBep == 'Sẵn sàng giao' || trangThaiBep == 'Xong') 'TrangThaiPhong': 'Thành công',
      });
      print('✅ Đã cập nhật TrangThaiBep = $trangThaiBep cho phòng $maPhong lên Firestore');
    } catch (e) {
      print('❌ Lỗi capNhatTrangThaiBep Firestore: $e');
    }
  }

  /// Chủ quán ấn "Xong" → thông báo cho tài xế đến lấy hàng
  Future<void> xacNhanChuanBiXong(String maPhong) async {
    await capNhatTrangThaiBep(maPhong, 'Sẵn sàng giao');
  }
}

