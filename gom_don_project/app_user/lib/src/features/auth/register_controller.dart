import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/user_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';

/// Controller xử lý logic đăng ký tài khoản mới
class RegisterController {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Chuẩn hóa số điện thoại Việt Nam: bỏ khoảng trắng/dấu gạch, đổi +84 → 0
  static String chuanHoaSoDienThoai(String raw) {
    var cleaned = raw.trim().replaceAll(RegExp(r'[\s\-\.\(\)]'), '');
    if (cleaned.startsWith('+84')) {
      cleaned = '0${cleaned.substring(3)}';
    } else if (cleaned.startsWith('84') && cleaned.length == 11) {
      cleaned = '0${cleaned.substring(2)}';
    }
    return cleaned;
  }

  /// Kiểm tra định dạng số điện thoại di động Việt Nam hợp lệ (10 chữ số, đầu 03/05/07/08/09)
  static bool kiemTraSoDienThoaiHopLe(String raw) {
    final normalized = chuanHoaSoDienThoai(raw);
    return RegExp(r'^0(3|5|7|8|9)[0-9]{8}$').hasMatch(normalized);
  }

  /// Đăng ký tài khoản mới
  /// Trả về null nếu thành công, thông báo lỗi nếu thất bại
  Future<String?> dangKy({
    required String tenKhachHang,
    required String soDienThoai,
    required String matKhau,
    required String xacNhanMatKhau,
  }) async {
    final tenChuan = tenKhachHang.trim();
    final sdtChuan = chuanHoaSoDienThoai(soDienThoai);

    // Validate nghiêm ngặt (CR-COR01)
    if (tenChuan.isEmpty) return 'Vui lòng nhập họ và tên của bạn';
    if (tenChuan.length < 2) return 'Họ và tên phải có ít nhất 2 ký tự';
    if (!kiemTraSoDienThoaiHopLe(soDienThoai)) {
      return 'Số điện thoại không đúng định dạng Việt Nam (10 chữ số, VD: 0901234567)';
    }
    if (matKhau.trim().length < 6) {
      return 'Mật khẩu phải có ít nhất 6 ký tự (không chỉ gồm khoảng trắng)';
    }
    if (matKhau != xacNhanMatKhau) return 'Xác nhận mật khẩu không khớp';

    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 300));
      final success = MockData.dangKy(
        tenKhachHang: tenChuan,
        soDienThoai: sdtChuan,
        matKhau: matKhau,
      );
      if (!success) return 'Số điện thoại này đã được đăng ký';
      return null;
    }

    try {
      // Kiểm tra xem số điện thoại đã tồn tại chưa
      final snapshot = await _db
          .collection('users')
          .where('SoDienThoai', isEqualTo: sdtChuan)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        return 'Số điện thoại này đã được đăng ký';
      }

      // Tạo ID ngẫu nhiên và lưu user mới
      final maKhachHang = 'KH${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      // [Môi trường thử nghiệm]: Tự động nạp sẵn 500k cho tài khoản mới để test thanh toán
      // Khi triển khai thực tế: Đổi lại trangThaiVi: 'disconnected', soDuVi: 0
      final newUser = UserModel(
        maKhachHang: maKhachHang,
        tenKhachHang: tenChuan,
        soDienThoai: sdtChuan,
        matKhau: matKhau,
        trangThaiVi: 'connected',
        soDuVi: 500000.0,
      );

      await _db.collection('users').doc(maKhachHang).set(newUser.toJson());
      return null; // null = thành công
    } catch (e) {
      print('❌ Lỗi dangKy Firestore: $e');
      return 'Đăng ký thất bại: $e';
    }
  }
}
