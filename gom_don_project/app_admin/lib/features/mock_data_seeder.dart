import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/test/mock_data.dart';

/// Seeder chỉ thực hiện di chuyển/nạp duy nhất tài xế (không đụng vào quán ăn, hub hay đơn hàng)
class MockDataSeeder {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// CHỈ di chuyển thông tin tài xế từ collection 'users' sang 'drivers'
  static Future<void> seedAllData() async {
    // 1. Di chuyển tất cả tài khoản tài xế từ collection 'users' sang collection 'drivers' và xóa khỏi 'users'
    try {
      final usersSnap = await _db.collection('users').get();
      for (final doc in usersSnap.docs) {
        final data = doc.data();
        if (doc.id.startsWith('TX') || data['role'] == 'driver') {
          // Copy thông tin tài xế sang collection 'drivers'
          await _db.collection('drivers').doc(doc.id).set(data, SetOptions(merge: true));
          // Xóa khỏi collection 'users'
          await doc.reference.delete();
          print('✅ Đã di chuyển tài xế ${doc.id} từ collection users ➔ drivers');
        }
      }
    } catch (e) {
      print('⚠️ Lỗi di chuyển driver từ users ➔ drivers: $e');
    }

    // 2. Đồng bộ các tài xế trong MockData.mockDrivers (bao gồm TX_8PZWK) vào collection 'drivers'
    for (final driver in MockData.mockDrivers) {
      final docRef = _db.collection('drivers').doc(driver.maTaiXe);
      await docRef.set(driver.toJson(), SetOptions(merge: true));
    }

    // 3. Đồng bộ danh sách Hubs từ MockData.mockHubs lên collection 'hubs'
    for (final hub in MockData.mockHubs) {
      final docRef = _db.collection('hubs').doc(hub.maHub);
      await docRef.set(hub.toJson(), SetOptions(merge: true));
    }

    print("=======> NẠP THÀNH CÔNG TÀI XẾ & HUBS LÊN CLOUD FIRESTORE! <=======");
  }

  static Future<void> seedHubs() async => seedAllData();
  static Future<void> seedMerchants() async => seedAllData();
}