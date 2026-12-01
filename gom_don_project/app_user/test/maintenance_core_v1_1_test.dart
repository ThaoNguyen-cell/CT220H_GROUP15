import 'package:flutter_test/flutter_test.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/services/cutoff_policy.dart';
import 'package:shared/test/mock_data.dart';
import 'package:app_user/src/core/utils/room_merger_service.dart';
import 'package:app_user/src/features/checkout/payment_controller.dart';

Map<String, dynamic> _fakeOrderDoc(
  String id,
  String luaChon, {
  int phiShipGoc = 30000,
  int tongTienMon = 45000,
}) {
  return {
    'MaDonHang': id,
    'MaKhachHang': 'KH_$id',
    'LuaChonCaiDat': luaChon,
    'PhiShipGoc': phiShipGoc,
    'PhiShipThucTe': 6000,
    'TongTienMon': tongTienMon,
    'SoTienTamKhoa': tongTienMon + phiShipGoc,
    'TrangThaiDonHang': 'Chờ chốt',
  };
}

OrderModel _buildOrder({
  required String id,
  required String maPhong,
  required int soLuongMon,
  int phiShipThucTe = 10000,
}) {
  return OrderModel(
    maDonHang: id,
    maPhong: maPhong,
    maKhachHang: 'KH_$id',
    tenKhachHang: 'Khách $id',
    soDienThoaiKhach: '0901234567',
    maQuan: 'QA001',
    tenQuan: 'Cơm Tấm Ba Cường',
    thoiGianDat: '2026-11-28T08:30:00',
    ngayGiao: '2026-11-28',
    luaChonCaiDat: 'Chắc chắn ăn',
    phiShipGoc: 30000,
    phiShipThucTe: phiShipThucTe,
    tongTienMon: 45000 * soLuongMon,
    soTienTamKhoa: 45000 * soLuongMon + 30000,
    maXacThuc: '1234',
    trangThaiDonHang: 'Chờ chốt',
    danhSachMonAn: [
      OrderItem(
        maMon: 'M001',
        tenMon: 'Cơm tấm sườn bì chả',
        soLuong: soLuongMon,
        giaTien: 45000,
      ),
    ],
  );
}

void main() {
  // =========================================================================
  // CR-COR01: TOÀN VẸN TẤT TOÁN TÀI CHÍNH & TƯƠNG TRANH CHỐT ĐƠN 10:00 AM
  // =========================================================================
  group('CR-COR01: Chính sách tất toán chốt đơn 10:00 AM & Lũy đẳng (CutOffPolicy)', () {
    test('TC-COR01.1: Phòng đạt >= 6 người (4 Chắc chắn ăn + 2 Đảm bảo rẻ) giữ cả 6 đơn với Freeship 0đ', () {
      final orders = [
        _fakeOrderDoc('DH01', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH02', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH03', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH04', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH05', 'Đảm bảo rẻ'),
        _fakeOrderDoc('DH06', 'Đảm bảo rẻ'),
      ];

      final decision = CutOffPolicy.danhGiaChotPhong(orders);
      expect(decision.phongThanhCong, isTrue);
      expect(decision.trangThaiPhong, equals('Thành công'));
      expect(decision.trangThaiBep, equals('Đang chuẩn bị'));
      expect(decision.donGiuLai.length, equals(6));
      expect(decision.donHuyHoanTien, isEmpty);
      expect(decision.phiShipThucTeSauChot, equals(0));
    });

    test('TC-COR01.2: Phòng gồm 6 đơn toàn Đảm bảo rẻ vẫn đạt Freeship 0đ và chốt Thành công', () {
      final orders = List.generate(6, (i) => _fakeOrderDoc('DH_R$i', 'Đảm bảo rẻ'));

      final decision = CutOffPolicy.danhGiaChotPhong(orders);
      expect(decision.phongThanhCong, isTrue);
      expect(decision.donGiuLai.length, equals(6));
      expect(decision.donHuyHoanTien, isEmpty);
      expect(decision.phiShipThucTeSauChot, equals(0));
    });

    test('TC-COR01.3: Phòng 5 người (4 Chắc chắn ăn + 1 Đảm bảo rẻ) hủy 1 đơn và tính lại ship = 7.500đ', () {
      final orders = [
        _fakeOrderDoc('DH01', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH02', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH03', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH04', 'Chắc chắn ăn'),
        _fakeOrderDoc('DH05', 'Đảm bảo rẻ'),
      ];

      final decision = CutOffPolicy.danhGiaChotPhong(orders, phiShipGoc: 30000);
      expect(decision.phongThanhCong, isTrue);
      expect(decision.donGiuLai.length, equals(4));
      expect(decision.donHuyHoanTien.length, equals(1));
      expect(decision.donHuyHoanTien.first['MaDonHang'], equals('DH05'));
      // 30.000 / 4 = 7.500đ (trước đó v1.0.1 giữ sai mức cũ 6.000đ của 5 người)
      expect(decision.phiShipThucTeSauChot, equals(7500));
    });

    test('TC-COR01.4: Phòng rỗng 0 đơn hoặc phòng < 6 toàn Đảm bảo rẻ đều chốt Thất bại (không đẩy bếp)', () {
      final emptyDecision = CutOffPolicy.danhGiaChotPhong(const []);
      expect(emptyDecision.phongThanhCong, isFalse);
      expect(emptyDecision.trangThaiPhong, equals('Thất bại'));
      expect(emptyDecision.trangThaiBep, isNull);
      expect(emptyDecision.donGiuLai, isEmpty);

      final orphanOrders = List.generate(3, (i) => _fakeOrderDoc('DH_O$i', 'Đảm bảo rẻ'));
      final orphanDecision = CutOffPolicy.danhGiaChotPhong(orphanOrders);
      expect(orphanDecision.phongThanhCong, isFalse);
      expect(orphanDecision.trangThaiPhong, equals('Thất bại'));
      expect(orphanDecision.trangThaiBep, isNull);
      expect(orphanDecision.donHuyHoanTien.length, equals(3));
    });

    test('TC-COR01.5: Mã giao dịch hoàn tiền lũy đẳng, đúng loại sổ cái và chia lô <= 450 ops', () {
      final txA = CutOffPolicy.taoMaGiaoDichHoanTien('DH1732780001');
      final txB = CutOffPolicy.taoMaGiaoDichHoanTien('DH1732780001');
      expect(txA, equals('TX_HOAN_DAMBAORE_DH1732780001'));
      expect(txA, equals(txB));
      expect(CutOffPolicy.loaiGiaoDichHoanHuy, equals('hoan_tien_huy_don'));

      final chunks = CutOffPolicy.chiaLo(List.generate(950, (i) => i));
      expect(chunks.map((c) => c.length).toList(), equals([450, 450, 50]));
    });
  });

  // =========================================================================
  // CR-COR02: TÍNH TẤT ĐỊNH & BẤT BIẾN DỮ LIỆU THUẬT TOÁN GỘP HUB 09:30 AM
  // =========================================================================
  group('CR-COR02: Thuật toán Gộp Hub 09:30 AM tất định & tính lại phí ship (RoomMergerService)', () {
    setUp(() {
      MockData.mockRooms.clear();
      MockData.mockOrders.clear();
    });

    test('TC-COR02.1: Bộ so sánh soSanhUuTienPhong thỏa Strict Weak Ordering và tất định trên mọi thứ tự', () {
      final rA = RoomModel(
        maPhong: 'PHONG_HUB_CR01_QA001_2026-11-28',
        maHubGoc: 'HUB_CR01',
        maQuan: 'QA001',
        thoiGianTao: '2026-11-28T08:00:00',
        ngayGiao: '2026-11-28',
        soThanhVien: 3,
        tongSoMon: 4,
      );
      final rB = RoomModel(
        maPhong: 'PHONG_HUB_CR02_QA001_2026-11-28',
        maHubGoc: 'HUB_CR02',
        maQuan: 'QA001',
        thoiGianTao: '2026-11-28T08:00:00',
        ngayGiao: '2026-11-28',
        soThanhVien: 3,
        tongSoMon: 4,
      );

      // Tính phản xạ: compare(a, a) == 0 (v1.0.1 sai vì luôn trả +1)
      expect(RoomMergerService.soSanhUuTienPhong(rA, rA), equals(0));
      // Tính phản đối xứng: compare(a, b) == -compare(b, a)
      final cmpAB = RoomMergerService.soSanhUuTienPhong(rA, rB);
      final cmpBA = RoomMergerService.soSanhUuTienPhong(rB, rA);
      expect(cmpAB, lessThan(0));
      expect(cmpBA, equals(-cmpAB));

      // Bất biến theo thứ tự đầu vào: [rA, rB] và [rB, rA] đều chọn cùng 1 phòng chính
      final list1 = [rA, rB]..sort(RoomMergerService.soSanhUuTienPhong);
      final list2 = [rB, rA]..sort(RoomMergerService.soSanhUuTienPhong);
      expect(list1.first.maPhong, equals(list2.first.maPhong));
      expect(list1.first.maPhong, equals(rA.maPhong));
    });

    test('TC-COR02.2: Gộp 2 phòng (3 + 3 = 6 người) cập nhật lại PhiShipThucTe = 0đ (Freeship) cho mọi đơn', () {
      final phongChinh = RoomModel(
        maPhong: 'ROOM_MAIN_01',
        maHubGoc: 'HUB_CR01',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianTao: '2026-11-28T08:00:00',
        ngayGiao: '2026-11-28',
        banKinhHienTai: 1000,
        trangThaiPhong: 'Đang gom',
        soThanhVien: 3,
        tongSoMon: 3,
      );
      final phongPhu = RoomModel(
        maPhong: 'ROOM_SUB_02',
        maHubGoc: 'HUB_CR02',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianTao: '2026-11-28T08:10:00',
        ngayGiao: '2026-11-28',
        banKinhHienTai: 1000,
        trangThaiPhong: 'Đang gom',
        soThanhVien: 3,
        tongSoMon: 3,
      );
      MockData.mockRooms.addAll([phongChinh, phongPhu]);
      for (int i = 1; i <= 3; i++) {
        MockData.mockOrders.add(_buildOrder(id: 'M$i', maPhong: 'ROOM_MAIN_01', soLuongMon: 1, phiShipThucTe: 10000));
        MockData.mockOrders.add(_buildOrder(id: 'S$i', maPhong: 'ROOM_SUB_02', soLuongMon: 1, phiShipThucTe: 10000));
      }

      final updated = RoomMergerService.gopVaoPhong(
        phongNguon: phongPhu,
        phongNhanHang: phongChinh,
      );
      expect(updated.soThanhVien, equals(6));

      final allMergedOrders = MockData.getOrdersByRoom('ROOM_MAIN_01');
      expect(allMergedOrders.length, equals(6));
      // Mọi đơn sau khi gộp đạt 6 người phải được cập nhật về 0đ Freeship
      expect(allMergedOrders.every((o) => o.phiShipThucTe == 0), isTrue);
    });

    test('TC-COR02.3: Đồng nhất công thức tinhTongSoMon theo tổng item.soLuong giữa Online & Offline', () {
      final phongChinh = RoomModel(
        maPhong: 'ROOM_M',
        maHubGoc: 'HUB_CR01',
        maQuan: 'QA001',
        thoiGianTao: '2026-11-28T08:00:00',
        ngayGiao: '2026-11-28',
        soThanhVien: 1,
        tongSoMon: 3,
      );
      final phongPhu = RoomModel(
        maPhong: 'ROOM_S',
        maHubGoc: 'HUB_CR02',
        maQuan: 'QA001',
        thoiGianTao: '2026-11-28T08:05:00',
        ngayGiao: '2026-11-28',
        soThanhVien: 1,
        tongSoMon: 2,
      );
      MockData.mockRooms.addAll([phongChinh, phongPhu]);
      MockData.mockOrders.addAll([
        _buildOrder(id: 'O1', maPhong: 'ROOM_M', soLuongMon: 3),
        _buildOrder(id: 'O2', maPhong: 'ROOM_S', soLuongMon: 2),
      ]);

      final updated = RoomMergerService.gopVaoPhong(
        phongNguon: phongPhu,
        phongNhanHang: phongChinh,
      );
      // 3 phần + 2 phần = 5 phần (trước đó nhánh offline tính sai bằng .length = 2)
      expect(updated.tongSoMon, equals(5));
      expect(RoomMergerService.tinhTongSoMon(MockData.getOrdersByRoom('ROOM_M')), equals(5));
    });

    test('TC-COR02.4: Khóa gộp khác ngày phiên (hoặc ngayGiao rỗng) & chặn gộp lặp phòng phụ', () {
      expect(RoomMergerService.cungNgayPhienHopLe('2026-11-28', '2026-11-28'), isTrue);
      expect(RoomMergerService.cungNgayPhienHopLe('2026-11-28', '2026-11-29'), isFalse);
      expect(RoomMergerService.cungNgayPhienHopLe('', '2026-11-28'), isFalse);

      final subRoom = RoomModel(
        maPhong: 'ROOM_ALREADY_MERGED',
        maHubGoc: 'HUB_CR02',
        maQuan: 'QA001',
        thoiGianTao: '2026-11-28T08:00:00',
        ngayGiao: '2026-11-28',
        trangThaiPhong: 'Đang gom',
        maPhongChinh: 'ROOM_MAIN_01',
        soThanhVien: 2,
      );
      expect(RoomMergerService.canNoRong(subRoom, giasLapNoRong: true), isFalse);
    });

    test('TC-COR02.5: Chia lô truy vấn whereIn <= 30 phần tử & đọc số dư ví an toàn (không fallback 500k)', () {
      final whereInChunks = RoomMergerService.chiaLoTruyVan(List.generate(75, (i) => 'R_$i'));
      expect(whereInChunks.map((c) => c.length).toList(), equals([30, 30, 15]));

      // CR-COR03: Thiếu trường SoDuVi phải trả về 0.0, không tự cộng khống 500.000đ
      expect(PaymentController.docSoDuViAnToan(const {}), equals(0.0));
      expect(PaymentController.docSoDuViAnToan({'SoDuVi': 250000}), equals(250000.0));
      expect(PaymentController.docSoDuViAnToan({'soDuVi': 180000.0}), equals(180000.0));
    });
  });
}
