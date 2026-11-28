import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/services/time_helper.dart';
import 'package:shared/test/mock_data.dart';
import 'package:app_user/src/features/auth/login_controller.dart';
import 'package:app_user/src/features/auth/register_controller.dart';
import 'package:app_user/src/features/checkout/payment_controller.dart';
import 'package:app_user/src/features/home/home_controller.dart';
import 'package:app_user/src/features/order_history/order_history_controller.dart';
import 'package:app_user/src/features/order_history/order_history_screen.dart';
import 'package:app_user/src/features/room_group/room_detail_controller.dart';
import 'package:app_user/src/features/search_food/cart_controller.dart';
import 'package:app_user/src/features/search_food/merchant_detail_screen.dart';
import 'package:app_user/src/features/search_food/search_food_controller.dart';
import 'package:app_user/src/features/search_food/search_food_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LoginController.currentUser = null;
    CartController.instance.clearCart();
    TimeHelper.customOffset = Duration.zero;
  });

  // =========================================================================
  // HỒI QUY LUỒNG XÁC THỰC & PHIÊN ĐĂNG NHẬP (BASELINE REGRESSION)
  // =========================================================================
  group('Hồi quy luồng Xác thực & Phiên đăng nhập (Baseline Regression)', () {
    test('TC-COR01.1: Từ chối số điện thoại chứa chữ cái hoặc sai đầu số VN', () async {
      final reg = RegisterController();
      expect(RegisterController.kiemTraSoDienThoaiHopLe('abcdefghij'), isFalse);
      expect(RegisterController.kiemTraSoDienThoaiHopLe('0123456789'), isFalse);
      expect(RegisterController.kiemTraSoDienThoaiHopLe('09012345'), isFalse);

      final err = await reg.dangKy(
        tenKhachHang: 'Nguyễn Văn Test',
        soDienThoai: 'abcdefghij',
        matKhau: '123456',
        xacNhanMatKhau: '123456',
      );
      expect(err, isNotNull);
      expect(err, contains('định dạng'));
    });

    test('TC-COR01.2: Chấp nhận và chuẩn hóa số điện thoại +84 thành 0...', () {
      expect(RegisterController.chuanHoaSoDienThoai('+84 901-234-567'), equals('0901234567'));
      expect(RegisterController.kiemTraSoDienThoaiHopLe('+84901234567'), isTrue);
      expect(RegisterController.kiemTraSoDienThoaiHopLe('0987654321'), isTrue);
    });

    test('TC-COR01.3: MockData.mockUsers đầy đủ 4 user khớp mockOrders & đăng nhập offline thành công', () async {
      expect(MockData.mockUsers.length, greaterThanOrEqualTo(4));
      final login = LoginController();
      final ok = await login.dangNhap(soDienThoai: '0901234567', matKhau: '123456');
      expect(ok, isTrue);
      expect(LoginController.currentUser?.maKhachHang, equals('KH001'));
    });

    test('TC-COR01.4: Auto-login từ chối phiên không tồn tại, không crash hay gán nhầm user', () async {
      SharedPreferences.setMockInitialValues({'logged_user_phone': '0999888777'});
      final ok = await LoginController.khoiTaoPhienDangNhap();
      expect(ok, isFalse);
      expect(LoginController.currentUser, isNull);
    });
  });

  // =========================================================================
  // HỒI QUY LUỒNG QUÁN TRANG CHỦ, GIỎ HÀNG & LỊCH SỬ ĐƠN (BASELINE REGRESSION)
  // =========================================================================
  group('Hồi quy luồng Quán, Giỏ hàng & Lịch sử đơn (Baseline Regression)', () {
    test('TC-COR02.1: HomeController.layQuanTheoId tìm thấy đủ 3 quán QA001, QA002, QA003', () async {
      final home = HomeController();
      final q1 = await home.layQuanTheoId('QA001');
      final q2 = await home.layQuanTheoId('QA002');
      final q3 = await home.layQuanTheoId('QA003');
      expect(q1?.tenQuan, equals('Cơm Tấm Ba Cường'));
      expect(q2?.tenQuan, equals('Trà Sữa KOI Thé'));
      expect(q3?.tenQuan, equals('Bún Bò Huế Chị Ba'));
    });

    test('TC-COR02.2: CartController không tự xóa giỏ cũ khi xem quán mới, chỉ xóa khi xác nhận', () {
      final cart = CartController.instance;
      final q1 = MockData.getMerchantById('QA001')!;
      final q2 = MockData.getMerchantById('QA002')!;

      cart.setMerchant(q1);
      cart.themMon(q1.thucDon.first);
      cart.setRoomId('PHONG_HUB001_QA001_2026-11-26');
      expect(cart.tongSoLuong, equals(1));

      // Xem quán 2 chưa xác nhận → giữ nguyên giỏ quán 1
      expect(cart.khacQuanDangChon(q2), isTrue);
      expect(cart.setMerchant(q2), isFalse);
      expect(cart.merchant?.maQuan, equals('QA001'));
      expect(cart.tongSoLuong, equals(1));

      // Xác nhận đổi quán → xóa giỏ cũ & reset roomId
      expect(cart.setMerchant(q2, xacNhanXoaGioCu: true), isTrue);
      expect(cart.merchant?.maQuan, equals('QA002'));
      expect(cart.isEmpty, isTrue);
      expect(cart.currentRoomId, isNull);

      // clearCart phải reset cả currentRoomId
      cart.setRoomId('PHONG_TEMP');
      cart.clearCart();
      expect(cart.currentRoomId, isNull);
    });

    testWidgets('TC-COR02.3: Mở quán B khi giỏ có món quán A hiển thị hộp thoại cảnh báo',
        (WidgetTester tester) async {
      final cart = CartController.instance;
      final q1 = MockData.getMerchantById('QA001')!;
      final q2 = MockData.getMerchantById('QA002')!;
      cart.setMerchant(q1);
      cart.themMon(q1.thucDon.first);

      await tester.pumpWidget(MaterialApp(home: MerchantDetailScreen(merchant: q2)));
      await tester.pumpAndSettle();

      // Mở màn hình quán 2 KHÔNG làm mất giỏ quán 1
      expect(cart.merchant?.maQuan, equals('QA001'));
      expect(cart.tongSoLuong, equals(1));

      // Bấm thêm món ở quán 2 → phải hiện Dialog xác nhận
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();
      expect(find.text('Đổi quán trong giỏ hàng?'), findsOneWidget);

      // Chọn "Giữ giỏ cũ" → giỏ quán 1 vẫn nguyên vẹn
      await tester.tap(find.text('Giữ giỏ cũ'));
      await tester.pumpAndSettle();
      expect(cart.merchant?.maQuan, equals('QA001'));
      expect(cart.tongSoLuong, equals(1));
    });

    test('TC-COR02.4: OrderHistoryController hỗ trợ fallback offline & lọc chuẩn xác', () async {
      LoginController.currentUser = MockData.mockUsers.first; // KH001
      final ctrl = OrderHistoryController();
      final orders = await ctrl.layLichSuDonHang();
      expect(ctrl.isUsingOfflineFallback, isTrue);
      expect(orders, isNotEmpty);

      final thanhCong = ctrl.locTheoTrangThai(orders, 'Thành công');
      expect(thanhCong.every((o) => o.trangThaiDonHang == 'Thành công' || o.trangThaiDonHang == 'Đã giao'), isTrue);
    });
  });

  // =========================================================================
  // CR-COR03: ĐỒNG BỘ PHIÊN CHỐT ĐƠN 10H00, DẤU THỜI GIAN THẬT, BATCH CHUNK & 9 HUB
  // =========================================================================
  group('CR-COR03: Hiệu chỉnh Phiên 10:00 AM, Timestamp, Batch Chunk & 9 Hub', () {
    test('TC-COR03.1: Đặt hàng lúc 10:05 giữ đúng giờ thực 10:05 và vào phòng phiên NGÀY MAI', () async {
      final realNow = DateTime.now();
      final mock1005 = DateTime(realNow.year, realNow.month, realNow.day, 10, 5);
      TimeHelper.customOffset = mock1005.difference(realNow);

      final expectedTomorrow = mock1005.add(const Duration(days: 1));
      final expectedNgayGiao =
          '${expectedTomorrow.year}-${expectedTomorrow.month.toString().padLeft(2, '0')}-${expectedTomorrow.day.toString().padLeft(2, '0')}';

      final maPhong = RoomDetailController.taoMaPhongChuan('HUB_CR01', 'QA001');
      expect(maPhong, equals('PHONG_HUB_CR01_QA001_$expectedNgayGiao'));

      LoginController.currentUser = MockData.mockUsers.first.copyWith(soDuVi: 500000);
      final payCtrl = PaymentController();
      final res = await payCtrl.thucHienDatHang(
        tongTienMon: 45000,
        phiShipGoc: 30000,
        luaChon: 'Chắc chắn ăn',
        danhSachMonAn: [
          OrderItem(maMon: 'M001', tenMon: 'Cơm tấm sườn bì chả', soLuong: 1, giaTien: 45000),
        ],
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        maPhong: maPhong,
        maHub: 'HUB_CR01',
      );

      expect(res.success, isTrue);
      expect(res.ngayGiao, equals(expectedNgayGiao));
      expect(res.maPhong, equals(maPhong));

      final created = MockData.mockOrders.firstWhere((o) => o.maDonHang == res.maDonHang);
      final parsedDt = DateTime.parse(created.thoiGianDat);
      expect(parsedDt.hour, equals(10)); // Không còn bị giả thành 09:45!
      expect(parsedDt.minute, equals(5));
    });

    test('TC-COR03.2: Chia lô cập nhật Firestore không vượt giới hạn 450 thao tác/lô', () {
      final dummyList = List<int>.generate(1000, (i) => i);
      final chunks = PaymentController.chiaLoCapNhat(dummyList);
      expect(chunks.length, equals(3)); // 450 + 450 + 100
      expect(chunks[0].length, equals(450));
      expect(chunks[1].length, equals(450));
      expect(chunks[2].length, equals(100));
    });

    test('TC-COR03.3: HomeController.getHubAliases ánh xạ đủ cả 9 Hub (gồm HUB_CR04, CR05, SUB1)', () {
      expect(HomeController.getHubAliases('HUB_CR04'), containsAll(['HUB004', 'HUB_CR04']));
      expect(HomeController.getHubAliases('HUB_CR05'), containsAll(['HUB005', 'HUB_CR05']));
      expect(HomeController.getHubAliases('HUB_CR_SUB1'), containsAll(['HUB006', 'HUB_CR_SUB1']));
    });
  });

  // =========================================================================
  // CR-PER01: TÌM KIẾM & LỌC NÂNG CAO ĐA TIÊU CHÍ + SẮP XẾP THÔNG MINH
  // =========================================================================
  group('CR-PER01: Hoàn thiện Tìm kiếm, Lọc đa tiêu chí & Sắp xếp', () {
    test('TC-PER01.1: Kết hợp Từ khóa không dấu + Khoảng giá + Rating tối thiểu', () {
      final ctrl = SearchFoodController();
      ctrl.setMerchantsForTest(MockData.mockMerchants);

      // Lọc món < 40k và rating >= 4.8 → tìm thấy Cơm Tấm Ba Cường (38k, 20k; 4.8★) & KOI Thé (36k; 4.9★)
      final res = ctrl.timKiemNangCao(const FoodFilterCriteria(
        priceRange: PriceRangeFilter.duoi40k,
        minRating: 4.8,
        sortBy: FoodSortOption.danhGiaCao,
      ));
      expect(res.length, equals(2));
      expect(res.first.merchant.maQuan, equals('QA002')); // 4.9★ lên đầu
      expect(res.last.merchant.maQuan, equals('QA001'));  // 4.8★ thứ hai
    });

    test('TC-PER01.2: Sắp xếp giá tăng dần & kết hợp danh mục không làm mất từ khóa', () {
      final ctrl = SearchFoodController();
      ctrl.setMerchantsForTest(MockData.mockMerchants);

      final res = ctrl.timKiemNangCao(const FoodFilterCriteria(
        keyword: 'suon',
        categoryKeyword: 'com',
        priceRange: PriceRangeFilter.tu40Den50k,
        sortBy: FoodSortOption.giaTangDan,
      ));
      expect(res.length, equals(1));
      expect(res.first.merchant.maQuan, equals('QA001'));
      expect(res.first.matchingFoods.length, equals(2)); // 45k & 40k
    });

    testWidgets('TC-PER01.3: Giao diện SearchFoodScreen giữ nguyên từ khóa khi bấm chip danh mục',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: SearchFoodScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'suon');
      await tester.pump();
      await tester.tap(find.text('🍱 Cơm tấm / Sườn'));
      await tester.pump();

      final tf = tester.widget<TextField>(find.byType(TextField));
      expect(tf.controller?.text, equals('suon')); // Không bị ghi đè thành 'com'!
    });
  });

  // =========================================================================
  // CR-PER02: DỰ TOÁN PHÍ SHIP THEO BẬC GOM ĐƠN & MINH BẠCH TIẾT KIỆM
  // =========================================================================
  group('CR-PER02: Hoàn thiện Dự toán bậc phí ship & Khoản tiết kiệm', () {
    test('TC-PER02.1: Dự toán đúng các bậc 1, 2, 3, 5, 6 người (Freeship)', () {
      final e1 = PaymentController.uocTinhPhiShipGom(phiShipGoc: 30000, soThanhVienHienTai: 0);
      expect(e1.soThanhVienSauKhiThamGia, equals(1));
      expect(e1.phiShipDuKien, equals(30000));
      expect(e1.tienTietKiemDuKien, equals(0));
      expect(e1.conThieuDeFreeship, equals(5));

      final e3 = PaymentController.uocTinhPhiShipGom(phiShipGoc: 30000, soThanhVienHienTai: 2);
      expect(e3.soThanhVienSauKhiThamGia, equals(3));
      expect(e3.phiShipDuKien, equals(10000));
      expect(e3.tienTietKiemDuKien, equals(20000));
      expect(e3.conThieuDeFreeship, equals(3));

      final e6 = PaymentController.uocTinhPhiShipGom(phiShipGoc: 30000, soThanhVienHienTai: 5);
      expect(e6.soThanhVienSauKhiThamGia, equals(6));
      expect(e6.phiShipDuKien, equals(0));
      expect(e6.daDatFreeship, isTrue);
      expect(e6.tienTietKiemDuKien, equals(30000));
      expect(e6.conThieuDeFreeship, equals(0));
    });

    test('TC-PER02.2: PlaceOrderResult trả kèm phiShipThucTe & tienTietKiemDuKien khớp phòng 3 người', () async {
      final realNow = DateTime.now();
      TimeHelper.customOffset = DateTime(realNow.year, realNow.month, realNow.day, 9, 0).difference(realNow);

      const testRoomId = 'PHONG_TEST_TIER_01';
      MockData.mockRooms.removeWhere((r) => r.maPhong == testRoomId);
      MockData.mockRooms.add(RoomModel(
        maPhong: testRoomId,
        maHubGoc: 'HUB001',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianTao: TimeHelper.now.toIso8601String(),
        ngayGiao: TimeHelper.tinhNgayGiao(),
        soThanhVien: 2, // Đã có 2 người → thêm khách này thành 3 người → ship 10k, tiết kiệm 20k
        tongSoMon: 2,
      ));

      LoginController.currentUser = MockData.mockUsers.first.copyWith(soDuVi: 500000);
      final payCtrl = PaymentController();
      final res = await payCtrl.thucHienDatHang(
        tongTienMon: 45000,
        phiShipGoc: 30000,
        luaChon: 'Chắc chắn ăn',
        danhSachMonAn: [
          OrderItem(maMon: 'M001', tenMon: 'Cơm tấm sườn bì chả', soLuong: 1, giaTien: 45000),
        ],
        maPhong: testRoomId,
        maHub: 'HUB001',
      );

      expect(res.success, isTrue);
      expect(res.soThanhVienPhong, equals(3));
      expect(res.phiShipThucTe, equals(10000));
      expect(res.tienTietKiemDuKien, equals(20000));
    });
  });

  // =========================================================================
  // CR-PER03: HỦY ĐƠN CHỦ ĐỘNG TRƯỚC 10H00 & HOÀN TIỀN TẠM KHÓA TỰ ĐỘNG
  // =========================================================================
  group('CR-PER03: Hoàn thiện Hủy đơn chủ động trước 10:00 AM & Hoàn tiền ví', () {
    test('TC-PER03.1: Hủy đơn Chờ chốt lúc 09:30 hoàn 100% tiền ví, ghi lịch sử ví & giảm TV phòng', () async {
      final realNow = DateTime.now();
      TimeHelper.customOffset = DateTime(realNow.year, realNow.month, realNow.day, 9, 30).difference(realNow);

      const roomId = 'PHONG_CANCEL_TEST';
      MockData.mockRooms.removeWhere((r) => r.maPhong == roomId);
      MockData.mockOrders.removeWhere((o) => o.maPhong == roomId);

      // Tạo phòng có 2 người (1 đơn sẵn + 1 đơn khách KH001 đặt)
      MockData.mockRooms.add(RoomModel(
        maPhong: roomId,
        maHubGoc: 'HUB001',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianTao: TimeHelper.now.toIso8601String(),
        ngayGiao: TimeHelper.tinhNgayGiao(),
        soThanhVien: 1,
        tongSoMon: 1,
      ));
      MockData.mockOrders.add(OrderModel(
        maDonHang: 'DH_OTHER_MEMBER',
        maPhong: roomId,
        maKhachHang: 'KH002',
        tenKhachHang: 'Trần Thị Bích',
        soDienThoaiKhach: '0912345678',
        maQuan: 'QA001',
        tenQuan: 'Cơm Tấm Ba Cường',
        thoiGianDat: TimeHelper.now.toIso8601String(),
        ngayGiao: TimeHelper.tinhNgayGiao(),
        luaChonCaiDat: 'Chắc chắn ăn',
        phiShipGoc: 30000,
        phiShipThucTe: 30000,
        tongTienMon: 40000,
        soTienTamKhoa: 70000,
        maXacThuc: '4321',
        trangThaiDonHang: 'Chờ chốt',
        danhSachMonAn: [OrderItem(maMon: 'M002', tenMon: 'Cơm sườn', soLuong: 1, giaTien: 40000)],
      ));

      LoginController.currentUser = MockData.mockUsers.first.copyWith(soDuVi: 500000);
      final payCtrl = PaymentController();
      final placeRes = await payCtrl.thucHienDatHang(
        tongTienMon: 45000,
        phiShipGoc: 30000,
        luaChon: 'Chắc chắn ăn',
        danhSachMonAn: [OrderItem(maMon: 'M001', tenMon: 'Cơm tấm sườn bì chả', soLuong: 1, giaTien: 45000)],
        maPhong: roomId,
        maHub: 'HUB001',
      );
      expect(placeRes.success, isTrue);
      expect(LoginController.currentUser!.soDuVi, equals(425000.0)); // 500k - 75k

      // Tiến hành hủy đơn
      final orderToCancel = MockData.mockOrders.firstWhere((o) => o.maDonHang == placeRes.maDonHang);
      final histCtrl = OrderHistoryController();
      final cancelRes = await histCtrl.huyDonTruocGioChot(orderToCancel);

      expect(cancelRes.success, isTrue);
      expect(cancelRes.soTienHoan, equals(75000));
      expect(LoginController.currentUser!.soDuVi, equals(500000.0)); // Hoàn đủ 500k!

      final updatedOrder = MockData.mockOrders.firstWhere((o) => o.maDonHang == placeRes.maDonHang);
      expect(updatedOrder.trangThaiDonHang, equals('Đã hủy bởi khách'));

      final updatedRoom = MockData.mockRooms.firstWhere((r) => r.maPhong == roomId);
      expect(updatedRoom.soThanhVien, equals(1)); // Giảm từ 2 về 1

      final otherOrder = MockData.mockOrders.firstWhere((o) => o.maDonHang == 'DH_OTHER_MEMBER');
      expect(otherOrder.phiShipThucTe, equals(30000)); // Tính lại phí ship còn lại

      expect(MockData.mockWalletTransactions.first.loaiGiaoDich, equals('hoan_tien_huy_don'));
      expect(MockData.mockWalletTransactions.first.soTien, equals(75000.0));
    });

    test('TC-PER03.2: Từ chối hủy đơn khi đã qua mốc chốt đơn 10:00 AM', () async {
      final realNow = DateTime.now();
      TimeHelper.customOffset = DateTime(realNow.year, realNow.month, realNow.day, 10, 5).difference(realNow);

      LoginController.currentUser = MockData.mockUsers.first;
      final dummyOrder = MockData.mockOrders.firstWhere((o) => o.trangThaiDonHang == 'Chờ chốt').copyWith(
        maKhachHang: 'KH001',
      );
      expect(OrderHistoryController.coTheHuyDon(dummyOrder), isFalse);

      final res = await OrderHistoryController().huyDonTruocGioChot(dummyOrder);
      expect(res.success, isFalse);
      expect(res.message, contains('10:00'));
    });

    testWidgets('TC-PER03.3: Giao diện OrderHistoryScreen hiện nút Hủy trước 10h và khóa sau 10h',
        (WidgetTester tester) async {
      final realNow = DateTime.now();
      TimeHelper.customOffset = DateTime(realNow.year, realNow.month, realNow.day, 9, 15).difference(realNow);

      LoginController.currentUser = MockData.mockUsers.firstWhere((u) => u.maKhachHang == 'KH004');
      await tester.pumpWidget(const MaterialApp(home: OrderHistoryScreen()));
      await tester.pumpAndSettle();

      // Mở rộng đơn Chờ chốt DH005 của KH004
      await tester.tap(find.text('Cơm Tấm Ba Cường').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Hủy đơn & Hoàn'), findsOneWidget);

      // Chuyển thời gian sang 10:05 → nút hủy phải bị khóa
      TimeHelper.customOffset = DateTime(realNow.year, realNow.month, realNow.day, 10, 5).difference(realNow);
      TimeHelper.timeNotifier.value = TimeHelper.now;
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã qua giờ chốt 10:00'), findsOneWidget);
    });
  });
}
