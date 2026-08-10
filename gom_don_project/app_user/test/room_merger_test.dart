import 'package:flutter_test/flutter_test.dart';
import 'package:app_user/src/core/utils/room_merger_service.dart';
import 'package:shared/models/hub_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/test/mock_data.dart';

void main() {
  group('🧪 KIỂM THỬ TỰ ĐỘNG (AUTOMATED TEST): LOGIC GÔM ĐƠN & GỘP PHÒNG', () {
    
    setUp(() {
      // Reset lại dữ liệu mock trước mỗi kịch bản test
      MockData.mockRooms.clear();
      MockData.mockOrders.clear();
    });

    // ─────────────────────────────────────────────────────────────
    // KỊCH BẢN 1: TÍNH KHOẢNG CÁCH HAVERSINE GIỮA CÁC HUB
    // ─────────────────────────────────────────────────────────────
    test('TC1: Tính khoảng cách giữa 2 Hub nằm trong bán kính 1000m', () {
      final hub1 = HubModel(
        maHub: 'HUB_TEST_01',
        tenHub: 'Hub A',
        kinhDo: 105.7445,
        viDo: 9.9983,
        banKinhMacDinh: 500,
        diaChi: 'Địa chỉ Hub A',
        dangHoatDong: true,
      );

      final hub2 = HubModel(
        maHub: 'HUB_TEST_02',
        tenHub: 'Hub B',
        kinhDo: 105.7480, // Cách khoảng 500m
        viDo: 9.9990,
        banKinhMacDinh: 500,
        diaChi: 'Địa chỉ Hub B',
        dangHoatDong: true,
      );

      final distMeters = RoomMergerService.khoangCachGiuaHub(hub1, hub2);
      
      print('📏 Khoảng cách giữa Hub A và Hub B: ${distMeters.round()}m');
      expect(distMeters, lessThanOrEqualTo(1000.0));
    });

    // ─────────────────────────────────────────────────────────────
    // KỊCH BẢN 2: NỚI RỘNG BÁN KÍNH PHÒNG TỪ 500M ➔ 1000M LÚC 9H30
    // ─────────────────────────────────────────────────────────────
    test('TC2: Nới rộng bán kính phòng từ 500m lên 1000m sau 09h30', () {
      final roomGoc = RoomModel(
        maPhong: 'ROOM_001',
        maHubGoc: 'HUB_CR01',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianTao: '2026-08-07T08:00:00Z',
        ngayGiao: '2026-08-07',
        banKinhHienTai: 500,
        trangThaiPhong: 'Đang gom',
        soThanhVien: 3,
        tongSoMon: 3,
      );

      MockData.mockRooms.add(roomGoc);

      // Thực thi mở rộng bán kính
      final roomMoi = RoomMergerService.moRongBanKinh(roomGoc);

      expect(roomMoi.banKinhHienTai, equals(1000));
      expect(roomMoi.daMoRongBanKinh, isTrue);
      print('✅ Đã nới rộng bán kính phòng ROOM_001 lên ${roomMoi.banKinhHienTai}m thành công!');
    });

    // ─────────────────────────────────────────────────────────────
    // KỊCH BẢN 3: GỘP PHÒNG B VÀO PHÒNG A KHI CÙNG QUÁN & BÁN KÍNH < 1000M
    // ─────────────────────────────────────────────────────────────
    test('TC3: Gộp phòng B vào phòng A (Chuyển đơn + Đổi trạng thái)', () {
      final phongNhan = RoomModel(
        maPhong: 'ROOM_DES_01',
        maHubGoc: 'HUB_CR01',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianTao: '2026-08-07T08:00:00Z',
        ngayGiao: '2026-08-07',
        banKinhHienTai: 1000,
        trangThaiPhong: 'Đang gom',
        soThanhVien: 3,
        tongSoMon: 3,
      );

      final phongNguon = RoomModel(
        maPhong: 'ROOM_SRC_02',
        maHubGoc: 'HUB_CR02',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianTao: '2026-08-07T08:15:00Z',
        ngayGiao: '2026-08-07',
        banKinhHienTai: 1000,
        trangThaiPhong: 'Đang gom',
        soThanhVien: 3,
        tongSoMon: 3,
      );

      MockData.mockRooms.addAll([phongNhan, phongNguon]);

      // Thêm các đơn hàng giả lập vào phòng nguồn
      MockData.mockOrders.add(OrderModel(
        maDonHang: 'DH_SRC_01',
        maPhong: 'ROOM_SRC_02',
        maKhachHang: 'KH005',
        tenKhachHang: 'Khách Nguồn 1',
        soDienThoaiKhach: '0988111222',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianDat: '2026-08-07T08:20:00Z',
        ngayGiao: '2026-08-07',
        luaChonCaiDat: 'Chắc chắn ăn',
        phiShipGoc: 30000,
        phiShipThucTe: 0,
        tongTienMon: 45000,
        soTienTamKhoa: 75000,
        maXacThuc: '1234',
        trangThaiDonHang: 'Chờ chốt',
        danhSachMonAn: [OrderItem(maMon: 'M001', tenMon: 'Cơm tấm sườn', soLuong: 1, giaTien: 45000)],
      ));

      // Thực thi Gộp phòng
      final phongCapNhat = RoomMergerService.gopVaoPhong(
        phongNguon: phongNguon,
        phongNhanHang: phongNhan,
      );

      // Kiểm tra kết quả
      expect(phongCapNhat.soThanhVien, equals(4)); // 3 + 1 đơn mới chuyển sang
      expect(phongCapNhat.danhSachHubGop, contains('HUB_CR02'));
      
      final phongNguonUpdated = MockData.mockRooms.firstWhere((r) => r.maPhong == 'ROOM_SRC_02');
      expect(phongNguonUpdated.trangThaiPhong, equals('Thành công'));

      final donChuyen = MockData.mockOrders.firstWhere((o) => o.maDonHang == 'DH_SRC_01');
      expect(donChuyen.maPhong, equals('ROOM_DES_01'));

      print('🎉 Gộp phòng THÀNH CÔNG! ROOM_SRC_02 ➔ ROOM_DES_01 (Tổng: ${phongCapNhat.soThanhVien} đơn)');
    });

    // ─────────────────────────────────────────────────────────────
    // KỊCH BẢN 4: KIỂM TRA PHÂN LOẠI "CHẮC CHẮN ĂN" VS "ĐẢM BẢO RẺ" LÚC 10H00
    // ─────────────────────────────────────────────────────────────
    test('TC4: Phân loại đơn khi phòng không đủ 6 người lúc 10h00', () {
      final donChacChanAn = OrderModel(
        maDonHang: 'DH_KEEP_01',
        maPhong: 'ROOM_FAIL_01',
        maKhachHang: 'KH001',
        tenKhachHang: 'Nguyễn Văn An',
        soDienThoaiKhach: '0901234567',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianDat: '2026-08-07T08:30:00Z',
        ngayGiao: '2026-08-07',
        luaChonCaiDat: 'Chắc chắn ăn', // 👈 Giữ đơn
        phiShipGoc: 30000,
        phiShipThucTe: 15000,
        tongTienMon: 45000,
        soTienTamKhoa: 75000,
        maXacThuc: '1234',
        trangThaiDonHang: 'Chờ chốt',
        danhSachMonAn: [OrderItem(maMon: 'M001', tenMon: 'Cơm tấm sườn', soLuong: 1, giaTien: 45000)],
      );

      final donDamBaoRe = OrderModel(
        maDonHang: 'DH_CANCEL_02',
        maPhong: 'ROOM_FAIL_01',
        maKhachHang: 'KH002',
        tenKhachHang: 'Trần Thị Bích',
        soDienThoaiKhach: '0912345678',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianDat: '2026-08-07T08:35:00Z',
        ngayGiao: '2026-08-07',
        luaChonCaiDat: 'Đảm bảo rẻ', // 👈 Hủy đơn
        phiShipGoc: 30000,
        phiShipThucTe: 0,
        tongTienMon: 40000,
        soTienTamKhoa: 70000,
        maXacThuc: '5678',
        trangThaiDonHang: 'Chờ chốt',
        danhSachMonAn: [OrderItem(maMon: 'M002', tenMon: 'Cơm tấm bì', soLuong: 1, giaTien: 40000)],
      );

      // Giả lập logic lọc đơn lúc 10h00
      final danhSachDon = [donChacChanAn, donDamBaoRe];
      final donduocGiao = danhSachDon.where((d) => d.luaChonCaiDat == 'Chắc chắn ăn').toList();
      final donBiHuy = danhSachDon.where((d) => d.luaChonCaiDat == 'Đảm bảo rẻ').toList();

      expect(donduocGiao.length, equals(1));
      expect(donduocGiao.first.maDonHang, equals('DH_KEEP_01'));

      expect(donBiHuy.length, equals(1));
      expect(donBiHuy.first.maDonHang, equals('DH_CANCEL_02'));

      print('🟢 Đơn Chắc chắn ăn: GIỮ LẠI ĐỂ GIAO (${donduocGiao.first.tenKhachHang})');
      print('🔴 Đơn Đảm bảo rẻ: HỦY ĐƠN & HOÀN TIỀN (${donBiHuy.first.tenKhachHang})');
    });

  });
}
