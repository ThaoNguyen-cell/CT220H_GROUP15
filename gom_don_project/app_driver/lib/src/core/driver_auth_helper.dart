import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Helper lấy thông tin Tài xế đang đăng nhập từ Cloud Firestore
class DriverAuthHelper {
  static Future<(String maTaiXe, String tenTaiXe)> getCurrentDriverInfo() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return ('TX_8PZWK', 'Nguyễn Văn A');
    }

    try {
      // 1. Tìm trong collection 'drivers' theo email
      if (user.email != null && user.email!.isNotEmpty) {
        final snapByEmail = await FirebaseFirestore.instance
            .collection('drivers')
            .where('email', isEqualTo: user.email)
            .get();

        if (snapByEmail.docs.isNotEmpty) {
          final data = snapByEmail.docs.first.data();
          final ma = data['maTaiXe'] ?? data['MaTaiXe'] ?? snapByEmail.docs.first.id;
          final ten = data['hoTen'] ?? data['TenTaiXe'] ?? data['displayName'] ?? 'Tài xế';
          return (ma.toString(), ten.toString());
        }
      }

      // 2. Tìm trong collection 'drivers' theo uid
      final snapByUid = await FirebaseFirestore.instance
          .collection('drivers')
          .where('uid', isEqualTo: user.uid)
          .get();

      if (snapByUid.docs.isNotEmpty) {
        final data = snapByUid.docs.first.data();
        final ma = data['maTaiXe'] ?? data['MaTaiXe'] ?? snapByUid.docs.first.id;
        final ten = data['hoTen'] ?? data['TenTaiXe'] ?? data['displayName'] ?? 'Tài xế';
        return (ma.toString(), ten.toString());
      }

      // 3. Tìm theo docId nếu docID trùng UID hoặc maTaiXe
      final docSnap = await FirebaseFirestore.instance
          .collection('drivers')
          .doc(user.uid)
          .get();

      if (docSnap.exists) {
        final data = docSnap.data()!;
        final ma = data['maTaiXe'] ?? data['MaTaiXe'] ?? docSnap.id;
        final ten = data['hoTen'] ?? data['TenTaiXe'] ?? 'Tài xế';
        return (ma.toString(), ten.toString());
      }
    } catch (e) {
      print('⚠️ Error in DriverAuthHelper: $e');
    }

    // Mặc định fallback nếu là tài khoản test
    return ('TX_8PZWK', user.displayName ?? 'Nguyễn Văn A');
  }
}
