import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/user_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'register_controller.dart';

/// Controller xử lý logic đăng nhập & đăng ký + Khôi phục phiên tự động
class LoginController {
  static const String _userPhoneKey = 'logged_user_phone';
  static UserModel? currentUser;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Tự động khởi tạo & khôi phục phiên đăng nhập khi bật ứng dụng (Auto-login)
  /// CR-COR01: Tránh crash khi mockUsers rỗng và không đăng nhập nhầm tài khoản đã bị xóa
  static Future<bool> khoiTaoPhienDangNhap() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPhone = prefs.getString(_userPhoneKey);
    if (savedPhone == null || savedPhone.isEmpty) {
      return false; // Chưa từng đăng nhập -> Phải hiện màn hình Login
    }

    if (FirebaseCoreService.isInitialized) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .where('SoDienThoai', isEqualTo: savedPhone)
            .limit(1)
            .get()
            .timeout(const Duration(seconds: 3));

        if (snapshot.docs.isNotEmpty) {
          final doc = snapshot.docs.first;
          currentUser = UserModel.fromJson({...doc.data(), 'MaKhachHang': doc.id});
          return true;
        }
        // Tài khoản không còn tồn tại trên Firestore -> hủy phiên, yêu cầu đăng nhập lại
        currentUser = null;
        await prefs.remove(_userPhoneKey);
        return false;
      } catch (e) {
        print('⚠️ Lỗi khoiTaoPhienDangNhap Firestore: $e');
      }
    }

    // Chế độ offline/mock: tìm đúng user theo SĐT đã lưu, không crash nếu rỗng
    final matched = MockData.mockUsers.where((u) => u.soDienThoai == savedPhone);
    if (matched.isNotEmpty) {
      currentUser = matched.first;
      return true;
    }
    currentUser = null;
    await prefs.remove(_userPhoneKey);
    return false;
  }

  /// Đăng nhập bằng số điện thoại + mật khẩu
  Future<bool> dangNhap({
    required String soDienThoai,
    required String matKhau,
  }) async {
    final sdtChuan = RegisterController.chuanHoaSoDienThoai(soDienThoai);
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 300));
      final matched = MockData.mockUsers.where(
        (u) => u.soDienThoai == sdtChuan && u.matKhau == matKhau,
      );
      if (matched.isEmpty) return false;
      final user = matched.first;
      currentUser = user;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userPhoneKey, user.soDienThoai);
      return true;
    }

    try {
      final snapshot = await _db
          .collection('users')
          .where('SoDienThoai', isEqualTo: sdtChuan)
          .where('MatKhau', isEqualTo: matKhau)
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) {
        return false;
      }

      final doc = snapshot.docs.first;
      currentUser = UserModel.fromJson({...doc.data(), 'MaKhachHang': doc.id});
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userPhoneKey, currentUser!.soDienThoai);
      return true;
    } catch (e) {
      print('❌ Lỗi dangNhap Firestore: $e');
      return false;
    }
  }

  /// Đăng xuất
  Future<void> dangXuat() async {
    currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userPhoneKey);
  }

  /// Kiểm tra ví đã kết nối chưa
  bool get viDaKetNoi => currentUser?.trangThaiVi == 'connected';
}
