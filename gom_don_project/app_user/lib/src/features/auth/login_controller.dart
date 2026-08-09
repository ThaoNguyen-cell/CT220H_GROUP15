import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/user_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Controller xử lý logic đăng nhập & đăng ký + Khôi phục phiên tự động
class LoginController {
  static const String _userPhoneKey = 'logged_user_phone';
  static UserModel? currentUser;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Tự động khởi tạo & khôi phục phiên đăng nhập khi bật ứng dụng (Auto-login)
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
      } catch (e) {
        print('⚠️ Lỗi khoiTaoPhienDangNhap Firestore: $e');
      }
    }

    // Default user Nguyễn Văn An nếu mock mode
    currentUser = MockData.mockUsers.firstWhere(
      (u) => u.soDienThoai == savedPhone,
      orElse: () => MockData.mockUsers.first,
    );
    return true;
  }

  /// Đăng nhập bằng số điện thoại + mật khẩu
  Future<bool> dangNhap({
    required String soDienThoai,
    required String matKhau,
  }) async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 800));
      try {
        final user = MockData.mockUsers.firstWhere(
          (u) => u.soDienThoai == soDienThoai && u.matKhau == matKhau,
        );
        currentUser = user;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userPhoneKey, user.soDienThoai);
        return true;
      } catch (_) {
        return false;
      }
    }

    try {
      final snapshot = await _db
          .collection('users')
          .where('SoDienThoai', isEqualTo: soDienThoai)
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
