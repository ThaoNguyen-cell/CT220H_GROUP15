// app_admin/lib/features/mock_data_seeder.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/test/mock_data.dart';

class MockDataSeeder {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static Future<void> seedAllData() async {
    await seedMerchants();
    final batch = _db.batch();

    // ==========================================
    // 1. COLLECTION: ROOMS (Danh sách phòng gom)
    // ==========================================

    // ROOM_001: Phòng chuẩn (Thành công, chưa ai nhận) -> Cho tài xế test Nhận Chuyến
    batch.set(_db.collection('rooms').doc('ROOM_001'), {
      'MaPhong': 'ROOM_001',
      'MaHubGoc': 'HUB_NINHKIEU_01',
      'MaTaiXe': null,
      'ThoiGianTao': '2026-07-13T08:00:00Z',
      'BanKinhHienTai': 500,
      'TrangThaiPhong': 'Thành công',
    });

    // ROOM_002: Phòng đã bị tài xế khác giật mất -> Tài xế của mình ko được thấy
    batch.set(_db.collection('rooms').doc('ROOM_002'), {
      'MaPhong': 'ROOM_002',
      'MaHubGoc': 'HUB_NINHKIEU_01',
      'MaTaiXe': 'DRIVER_ANOTHER_999', // Đã có tài xế khác
      'ThoiGianTao': '2026-07-13T08:05:00Z',
      'BanKinhHienTai': 500,
      'TrangThaiPhong': 'Thành công',
    });

    // ROOM_003: Phòng được chỉ định cho tài xế của mình (Ví dụ ID của bạn là DRIVER_TEST)
    // Dùng để test màn hình Xác thực giao hàng (Nhập mã PIN/QR)
    batch.set(_db.collection('rooms').doc('ROOM_003'), {
      'MaPhong': 'ROOM_003',
      'MaHubGoc': 'HUB_NINHKIEU_01',
      'MaTaiXe': 'DRIVER_TEST', // Chính là tài xế đang test app
      'ThoiGianTao': '2026-07-13T08:10:00Z',
      'BanKinhHienTai': 500,
      'TrangThaiPhong': 'Thành công',
    });

    // ROOM_004: Phòng từ tháng trước -> Dùng để test đối soát dữ liệu cũ
    batch.set(_db.collection('rooms').doc('ROOM_004'), {
      'MaPhong': 'ROOM_004',
      'MaHubGoc': 'HUB_NINHKIEU_02',
      'MaTaiXe': 'DRIVER_TEST',
      'ThoiGianTao': '2026-06-20T08:00:00Z',
      'BanKinhHienTai': 500,
      'TrangThaiPhong': 'Thành công',
    });


    // ==========================================
    // 2. COLLECTION: ORDERS (Danh sách đơn chi tiết)
    // ==========================================

    // ĐƠN 1 (Thuộc ROOM_001 - Quán cơm tấm QUAN_001)
    batch.set(_db.collection('orders').doc('ORD_1001'), {
      'MaDonHang': 'ORD_1001',
      'MaPhong': 'ROOM_001',
      'MaKhachHang': 'KH_001',
      'TenKhachHang': 'Nguyễn Văn A',
      'SoDienThoaiKhach': '0901234567',
      'MaQuan': 'QA001',              // ✅ Khớp với MerchantLoginScreen
      'TenQuan': 'Cơm Tấm Bà Ba',      // ✅ Khớp với MerchantLoginScreen
      'MaTaiXe': null,
      'TenTaiXe': null,
      'ThoiGianDat': '2026-07-13T08:15:00Z',
      'NgayGiao': '2026-07-13',
      'LuaChonCaiDat': 'Chắc chắn ăn',
      'PhiShipGoc': 15000,
      'PhiShipThucTe': 5000,
      'TongTienMon': 45000,
      'SoTienTamKhoa': 60000,
      'MaXacThuc': '1234',
      'TrangThaiDonHang': 'Thành công',
      'DanhSachMonAn': [
        {'MaMon': 'MON_01', 'TenMon': 'Cơm sườn trứng', 'SoLuong': 2, 'GiaTien': 45000, 'GhiChuMon': 'Nhiều mỡ hành'}
      ]
    });

    // ĐƠN 2 (Cũng thuộc ROOM_001 nhưng của quán trà sữa QUAN_002)
    // TEST: Chủ quán QUAN_001 vào Dashboard KHÔNG được thấy đơn này!
    batch.set(_db.collection('orders').doc('ORD_1002'), {
      'MaDonHang': 'ORD_1002',
      'MaPhong': 'ROOM_001',
      'MaKhachHang': 'KH_002',
      'TenKhachHang': 'Trần Thị B',
      'SoDienThoaiKhach': '0987654321',
      'MaQuan': 'QA002',              // ✅ Khớp với MerchantLoginScreen
      'TenQuan': 'Bún Bò Huế Cô Hạnh', // ✅ Khớp với MerchantLoginScreen
      'MaTaiXe': null,
      'TenTaiXe': null,
      'ThoiGianDat': '2026-07-13T08:20:00Z',
      'NgayGiao': '2026-07-13',
      'LuaChonCaiDat': 'Đảm bảo rẻ',
      'PhiShipGoc': 15000,
      'PhiShipThucTe': 5000,
      'TongTienMon': 30000,
      'SoTienTamKhoa': 45000,
      'MaXacThuc': '5678',
      'TrangThaiDonHang': 'Thành công',
      'DanhSachMonAn': [
        {'MaMon': 'TS_01', 'TenMon': 'Trà sữa trân châu', 'SoLuong': 1, 'GiaTien': 30000, 'GhiChuMon': '70% đường'}
      ]
    });

    // ĐƠN 3 (Thuộc ROOM_003 - Dành cho tài xế DRIVER_TEST xác thực giao hàng)
    batch.set(_db.collection('orders').doc('ORD_1003'), {
      'MaDonHang': 'ORD_1003',
      'MaPhong': 'ROOM_003',
      'MaKhachHang': 'KH_003',
      'TenKhachHang': 'Lê Hoàng C',
      'SoDienThoaiKhach': '0911223344',
      'MaQuan': 'QA001',              // ✅ Khớp với MerchantLoginScreen
      'TenQuan': 'Cơm Tấm Bà Ba',      // ✅ Khớp với MerchantLoginScreen
      'MaTaiXe': 'DRIVER_TEST',
      'TenTaiXe': 'Tài Xế Nghiệm Thu B',
      'ThoiGianDat': '2026-07-13T08:25:00Z',
      'NgayGiao': '2026-07-13',
      'LuaChonCaiDat': 'Chắc chắn ăn',
      'PhiShipGoc': 15000,
      'PhiShipThucTe': 5000,
      'TongTienMon': 45000,
      'SoTienTamKhoa': 60000,
      'MaXacThuc': '9999',
      'TrangThaiDonHang': 'Thành công',
      'DanhSachMonAn': [
        {'MaMon': 'MON_01', 'TenMon': 'Cơm sườn trứng', 'SoLuong': 1, 'GiaTien': 45000, 'GhiChuMon': 'Ít cơm'}
      ]
    });

    // ĐƠN 4 (Thuộc ROOM_004 - Dữ liệu cũ tháng 6 để test đối soát Excel của Admin)
    batch.set(_db.collection('orders').doc('ORD_OLD_01'), {
      'MaDonHang': 'ORD_OLD_01',
      'MaPhong': 'ROOM_004',
      'MaKhachHang': 'KH_001',
      'TenKhachHang': 'Nguyễn Văn A',
      'SoDienThoaiKhach': '0901234567',
      'MaQuan': 'QA001',              // ✅ Khớp với MerchantLoginScreen
      'TenQuan': 'Cơm Tấm Bà Ba',      // ✅ Khớp với MerchantLoginScreen
      'MaTaiXe': 'DRIVER_TEST',
      'TenTaiXe': 'Tài Xế Nghiệm Thu B',
      'ThoiGianDat': '2026-06-20T08:15:00Z',
      'NgayGiao': '2026-06-20',
      'LuaChonCaiDat': 'Chắc chắn ăn',
      'PhiShipGoc': 15000,
      'PhiShipThucTe': 3000,
      'TongTienMon': 90000,
      'SoTienTamKhoa': 105000,
      'MaXacThuc': '1111',
      'TrangThaiDonHang': 'Đã giao',
      'DanhSachMonAn': [
        {'MaMon': 'MON_01', 'TenMon': 'Cơm sườn trứng', 'SoLuong': 2, 'GiaTien': 45000, 'GhiChuMon': null}
      ]
    });

    // Thực thi đẩy toàn bộ lên Firestore trong 1 request duy nhất
    await batch.commit();
    print("=======> MOCK DATA UPLOADED SUCCESSFULLY! <=======");
  }

  // ==========================================
  // SEED HUBS: Đẩy danh sách Hub mới lên Firestore
  // ==========================================
  static Future<void> seedHubs() async {
    final batch = _db.batch();

    final hubs = [
      {
        'MaHub': 'HUB_CR01',
        'TenHub': 'Hub KDC Hồng Loan & Nam Cần Thơ',
        'ViDo': 9.9983,
        'KinhDo': 105.7445,
        'BanKinhMacDinh': 500,
        'DiaChi': 'KDC Hồng Loan, P. Hưng Thạnh, Q. Cái Răng, Cần Thơ',
        'DangHoatDong': true,
      },
      {
        'MaHub': 'HUB_CR02',
        'TenHub': 'Hub KCN Hưng Phú 1 (Võ Nguyên Giáp)',
        'ViDo': 10.0070,
        'KinhDo': 105.7530,
        'BanKinhMacDinh': 500,
        'DiaChi': 'Đại lộ Võ Nguyên Giáp, P. Hưng Phú, Q. Cái Răng',
        'DangHoatDong': true,
      },
      {
        'MaHub': 'HUB_CR03',
        'TenHub': 'Hub KCN Hưng Phú 2 (Khu Cảng & Kho Vận)',
        'ViDo': 10.0150,
        'KinhDo': 105.7620,
        'BanKinhMacDinh': 500,
        'DiaChi': 'Đường Lê Hồng Phong mở rộng, P. Hưng Phú, Q. Cái Răng',
        'DangHoatDong': true,
      },
      {
        'MaHub': 'HUB_CR04',
        'TenHub': 'Hub KDC 586 & ĐH Tây Đô',
        'ViDo': 9.9820,
        'KinhDo': 105.7480,
        'BanKinhMacDinh': 500,
        'DiaChi': 'Đường Trần Chiên, P. Phú Thứ, Q. Cái Răng',
        'DangHoatDong': true,
      },
      {
        'MaHub': 'HUB_CR05',
        'TenHub': 'Hub KDC Nam Long (Rìa Hưng Thạnh)',
        'ViDo': 9.9910,
        'KinhDo': 105.7550,
        'BanKinhMacDinh': 500,
        'DiaChi': 'KDC Nam Long 2, P. Hưng Thạnh, Q. Cái Răng',
        'DangHoatDong': true,
      },
      {
        'MaHub': 'HUB_CR_SUB1',
        'TenHub': 'Hub Bến Xe Trung Tâm Cần Thơ',
        'ViDo': 9.9890,
        'KinhDo': 105.7380,
        'BanKinhMacDinh': 500,
        'DiaChi': 'Khu quy hoạch Bến Xe, P. Hưng Thạnh, Q. Cái Răng',
        'DangHoatDong': true,
      },
    ];

    for (final hub in hubs) {
      final maHub = hub['MaHub'] as String;
      // Dùng set với merge=false → ghi đè nếu đã tồn tại
      batch.set(
        _db.collection('hubs').doc(maHub),
        hub,
        SetOptions(merge: false),
      );
      print('📍 Chuẩn bị seed Hub: $maHub – ${hub['TenHub']}');
    }

    await batch.commit();
    print("=======> SEED HUBS COMPLETED! 6 hub đã được đẩy lên Firestore <=======");
  }

  // ==========================================
  // SEED MERCHANTS: Đẩy danh sách Quán ăn & Thực đơn lên Firestore
  // ==========================================
  static Future<void> seedMerchants() async {
    final batch = _db.batch();

    for (final merchant in MockData.mockMerchants) {
      final docRef = _db.collection('merchants').doc(merchant.maQuan);
      batch.set(docRef, merchant.toJson(), SetOptions(merge: true));
      print('🏪 Chuẩn bị seed Quán: ${merchant.maQuan} – ${merchant.tenQuan}');
    }

    await batch.commit();
    print("=======> SEED MERCHANTS COMPLETED! 6 quán ăn đã được đẩy lên Firestore <=======");
  }
}