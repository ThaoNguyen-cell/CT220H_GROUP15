import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/merchant_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';

/// Controller: Quản lý Thực đơn của Quán (Menu Management)
class MenuController {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Lấy thông tin Quán và Thực đơn từ Firestore (fallback MockData)
  Future<MerchantModel?> layThucDonQuan(String maQuan) async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 300));
      return MockData.getMerchantById(maQuan) ?? MockData.mockMerchants.first;
    }
    try {
      final doc = await _db.collection('merchants').doc(maQuan).get();
      if (doc.exists) {
        return MerchantModel.fromJson({...doc.data()!, 'MaQuan': doc.id});
      }
    } catch (e) {
      print('❌ Lỗi layThucDonQuan Firestore: $e');
    }
    return MockData.getMerchantById(maQuan) ?? MockData.mockMerchants.first;
  }

  /// Cập nhật thực đơn món ăn lên Firestore
  Future<bool> capNhatThucDon(String maQuan, List<FoodItem> updatedMenu) async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 400));
      print('✅ [MOCK] Đã cập nhật thực đơn cho quán $maQuan (${updatedMenu.length} món)');
      return true;
    }
    try {
      await _db.collection('merchants').doc(maQuan).update({
        'ThucDon': updatedMenu.map((m) => m.toJson()).toList(),
      });
      print('✅ Đã cập nhật thực đơn lên Firestore cho $maQuan');
      return true;
    } catch (e) {
      print('❌ Lỗi capNhatThucDon Firestore: $e');
      return false;
    }
  }

  /// Thêm món ăn mới vào thực đơn
  Future<bool> themMonMoi(String maQuan, FoodItem monMoi) async {
    final merchant = await layThucDonQuan(maQuan);
    if (merchant == null) return false;

    final newList = List<FoodItem>.from(merchant.thucDon)..add(monMoi);
    return capNhatThucDon(maQuan, newList);
  }
}
