import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/wallet_transaction_model.dart';
import 'package:shared/services/time_helper.dart';
import 'package:shared/test/mock_data.dart';

/// Controller: Xử lý xác thực giao hàng (PIN / QR) kết nối Firestore
class VerificationController {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Lấy danh sách TOÀN BỘ đơn cần giao trong phòng (quét cả MaPhong và maPhong)
  Future<List<OrderModel>> layDanhSachDonCuaPhong(String maPhong) async {
    try {
      final snap1 = await _db
          .collection('orders')
          .where('MaPhong', isEqualTo: maPhong)
          .get();

      final snap2 = await _db
          .collection('orders')
          .where('maPhong', isEqualTo: maPhong)
          .get();

      final Map<String, QueryDocumentSnapshot> docMap = {};
      for (var doc in snap1.docs) docMap[doc.id] = doc;
      for (var doc in snap2.docs) docMap[doc.id] = doc;

      return docMap.values
          .map((doc) => OrderModel.fromJson({...doc.data() as Map<String, dynamic>, 'MaDonHang': doc.id}))
          .toList();
    } catch (e) {
      print('Error layDanhSachDonCuaPhong: $e');
      return [];
    }
  }

  /// Kiểm tra mã PIN nhập vào có khớp với đơn hàng không
  Future<bool> xacNhanhPin(String maDonHang, String pinNhap, String pinDung) async {
    try {
      if (pinNhap.trim() == pinDung.trim()) {
        final orderRef = _db.collection('orders').doc(maDonHang);
        final orderSnap = await orderRef.get();

        int tienHoan = 0;
        int tongThanhToanThucTe = 0;
        String maKhach = '';
        String tenQuan = 'Quán ăn';

        if (orderSnap.exists) {
          final data = orderSnap.data()!;
          final order = OrderModel.fromJson({...data, 'MaDonHang': orderSnap.id});
          maKhach = order.maKhachHang;
          tenQuan = order.tenQuan;
          final phiShipGoc = order.phiShipGoc > 0 ? order.phiShipGoc : 30000;
          final phiShipThucTe = order.phiShipThucTe;
          tienHoan = (phiShipGoc - phiShipThucTe).clamp(0, phiShipGoc);
          tongThanhToanThucTe = order.tongTienMon + phiShipThucTe;
        }

        // 1. Cập nhật trạng thái đơn hàng thành "Thành công" trên Firestore
        await orderRef.update({
          'TrangThaiDonHang': 'Thành công',
          'trangThaiDonHang': 'Thành công',
        });

        // 2. Chuyển giao dịch "Tạm khóa" thành "Thanh toán thực tế" trong wallet_transactions
        if (maDonHang.isNotEmpty) {
          try {
            final txSnap = await _db
                .collection('wallet_transactions')
                .where('maDonHang', isEqualTo: maDonHang)
                .get();

            if (txSnap.docs.isNotEmpty) {
              final batch = _db.batch();
              for (var doc in txSnap.docs) {
                final data = doc.data();
                final loai = data['loaiGiaoDich'] ?? data['LoaiGiaoDich'];
                if (loai == 'tam_khoa') {
                  batch.update(doc.reference, {
                    'loaiGiaoDich': 'da_thanh_toan',
                    'LoaiGiaoDich': 'da_thanh_toan',
                    'soTien': tongThanhToanThucTe > 0 ? tongThanhToanThucTe : data['soTien'],
                    'SoTien': tongThanhToanThucTe > 0 ? tongThanhToanThucTe : data['SoTien'],
                    'noiDung': 'Thanh toán thực tế đơn hàng $tenQuan',
                    'NoiDung': 'Thanh toán thực tế đơn hàng $tenQuan',
                  });
                }
              }
              await batch.commit();
            }

            final mockIdx = MockData.mockWalletTransactions
                .indexWhere((tx) => tx.maDonHang == maDonHang && tx.loaiGiaoDich == 'tam_khoa');
            if (mockIdx >= 0) {
              final oldTx = MockData.mockWalletTransactions[mockIdx];
              MockData.mockWalletTransactions[mockIdx] = WalletTransactionModel(
                maGiaoDich: oldTx.maGiaoDich,
                maKhachHang: oldTx.maKhachHang,
                loaiGiaoDich: 'da_thanh_toan',
                soTien: tongThanhToanThucTe > 0 ? tongThanhToanThucTe.toDouble() : oldTx.soTien,
                thoiGian: oldTx.thoiGian,
                noiDung: 'Thanh toán thực tế đơn hàng $tenQuan',
                maDonHang: maDonHang,
              );
            }
          } catch (e) {
            print('⚠️ Lỗi cập nhật wallet_transactions: $e');
          }
        }

        // 3. Xử lý hoàn tiền chênh lệch vào ví của khách hàng nếu có
        if (tienHoan > 0 && maKhach.isNotEmpty) {
          final userRef = _db.collection('users').doc(maKhach);
          final userSnap = await userRef.get();
          if (userSnap.exists) {
            final userData = userSnap.data()!;
            final currentBalance = (userData['SoDuVi'] ?? 500000.0).toDouble();
            await userRef.update({
              'SoDuVi': currentBalance + tienHoan,
              'soDuVi': currentBalance + tienHoan,
            });
          }

          final currentOp = TimeHelper.now;
          final deliveryTime = currentOp.hour < 10
              ? DateTime(currentOp.year, currentOp.month, currentOp.day, 10, 30)
              : currentOp;
          final hh = deliveryTime.hour.toString().padLeft(2, '0');
          final mm = deliveryTime.minute.toString().padLeft(2, '0');
          final dd = deliveryTime.day.toString().padLeft(2, '0');
          final mo = deliveryTime.month.toString().padLeft(2, '0');
          final yyyy = deliveryTime.year;
          final nowStr = '$hh:$mm - $dd/$mo/$yyyy';
          final txRef = _db.collection('wallet_transactions').doc('TX_HOAN_${DateTime.now().millisecondsSinceEpoch}');
          await txRef.set({
            'maGiaoDich': txRef.id,
            'maKhachHang': maKhach,
            'loaiGiaoDich': 'hoan_tien_ship',
            'soTien': tienHoan,
            'noiDung': 'Hoàn tiền ship chênh lệch (Gom nhóm thành công)',
            'thoiGian': nowStr,
            'maDonHang': maDonHang,
            'createdAt': FieldValue.serverTimestamp(),
          });

          MockData.mockWalletTransactions.insert(
            0,
            WalletTransactionModel(
              maGiaoDich: txRef.id,
              maKhachHang: maKhach,
              loaiGiaoDich: 'hoan_tien_ship',
              soTien: tienHoan.toDouble(),
              noiDung: 'Hoàn tiền ship chênh lệch (Gom nhóm thành công)',
              thoiGian: nowStr,
              maDonHang: maDonHang,
            ),
          );
        }

        print('✅ Đơn $maDonHang đã giao thành công và hoàn tiền ship $tienHoan cho khách!');

        // Kiểm tra xem tất cả đơn trong phòng đã hoàn thành chưa → đổi phòng sang "Đã giao"
        try {
          final maPhong = (await _db.collection('orders').doc(maDonHang).get())
              .data()?['MaPhong'] ?? '';
          if (maPhong.isNotEmpty) {
            final snap = await _db.collection('orders')
                .where('MaPhong', isEqualTo: maPhong)
                .get();
            final allDone = snap.docs.every((d) {
              final st = (d.data()['TrangThaiDonHang'] ??
                          d.data()['trangThaiDonHang'] ?? '').toString();
              return st == 'Thành công' || st == 'Đã hủy tự động';
            });
            if (allDone && snap.docs.isNotEmpty) {
              await _db.collection('rooms').doc(maPhong).update({
                'TrangThaiPhong': 'Đã giao',
                'trangThaiPhong': 'Đã giao',
                'ThoiGianGiaoXong': DateTime.now().toIso8601String(),
              });
              print('🏁 Phòng $maPhong → Đã giao xong tất cả đơn!');
            }
          }
        } catch (e) {
          print('⚠️ Lỗi kiểm tra trạng thái phòng sau giao hàng: $e');
        }

        return true;
      }
      return false;
    } catch (e) {
      print('Error in xacNhanhPin: $e');
      return false;
    }
  }

  /// Xác nhận bàn giao cả chuyến sỉ tại Quán bằng 1 Mã PIN Chuyến / QR Chuyến
  Future<bool> xacNhanPinChuyen(String maPhong, String pinNhap, String pinDung) async {
    // Nếu không có PIN đúng (chưa load từ Firestore), lấy lại từ Firestore
    String pinThuc = pinDung.trim();
    if (pinThuc.isEmpty) {
      try {
        final roomDoc = await _db.collection('rooms').doc(maPhong).get();
        if (roomDoc.exists) {
          final data = roomDoc.data()!;
          pinThuc = (data['MaPinChuyen'] ?? data['maPinChuyen'] ?? '').toString().trim();
        }
      } catch (e) {
        print('Lỗi lấy PIN phòng từ Firestore: $e');
        return false;
      }
    }

    if (pinThuc.isEmpty) {
      print('⚠️ Phòng $maPhong chưa có mã PIN Chuyến!');
      return false;
    }

    try {
      if (pinNhap.trim() == pinThuc) {
        // Cập nhật trạng thái phòng gom
        await _db.collection('rooms').doc(maPhong).update({
          'TrangThaiBep': 'Đã bàn giao',
          'trangThaiBep': 'Đã bàn giao',
        });
        print('✅ Bàn giao thành công chuyến $maPhong cho tài xế!');
        return true;
      }
      return false;
    } catch (e) {
      print('Error in xacNhanPinChuyen: $e');
      return false;
    }
  }

  /// Xác thực nhanh bằng quét mã QR (chứa nội dung mã PIN hoặc mã đơn hàng)
  Future<bool> xacNhanQR(String maDonHang, String qrData, String pinDung) async {
    // Nếu QR data khớp với mã PIN hoặc khớp với mã đơn hàng
    if (qrData.trim() == pinDung.trim() || qrData.trim() == maDonHang.trim()) {
      return xacNhanhPin(maDonHang, pinDung, pinDung);
    }
    return false;
  }
}
