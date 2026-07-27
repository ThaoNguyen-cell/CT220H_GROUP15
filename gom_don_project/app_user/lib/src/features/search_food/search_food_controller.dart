import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/models/merchant_model.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/test/mock_data.dart';

/// Hàm bỏ dấu tiếng Việt chuẩn xác (Vietnamese Diacritics Removal)
String removeVietnameseTones(String str) {
  var result = str.toLowerCase();
  result = result.replaceAll(RegExp(r'[àáạảãâầấậẩẫăằắặẳẵ]'), 'a');
  result = result.replaceAll(RegExp(r'[èéẹẻẽêềếệểễ]'), 'e');
  result = result.replaceAll(RegExp(r'[ìíịỉĩ]'), 'i');
  result = result.replaceAll(RegExp(r'[òóọỏõôồốộổỗơờớợởỡ]'), 'o');
  result = result.replaceAll(RegExp(r'[ùúụủũưừứựửữ]'), 'u');
  result = result.replaceAll(RegExp(r'[ỳýỵỷỹ]'), 'y');
  result = result.replaceAll(RegExp(r'[đ]'), 'd');

  // Xóa các ký tự Unicode kết hợp (Diacritics marks)
  result = result.replaceAll(RegExp(r'[\u0300\u0301\u0303\u0309\u0323]'), '');
  result = result.replaceAll(RegExp(r'[\u02C6\u0306\u031B]'), '');
  return result;
}

/// Model kết quả tìm kiếm gồm Quán ăn + Danh sách món ăn khớp từ khóa
class MerchantSearchResult {
  final MerchantModel merchant;
  final List<FoodItem> matchingFoods;

  MerchantSearchResult({
    required this.merchant,
    required this.matchingFoods,
  });
}

/// Controller: Xử lý tìm kiếm & lọc quán ăn / món ăn thông minh (Bỏ dấu, Không phân biệt hoa/thường)
class SearchFoodController {
  List<MerchantModel> _allMerchants = [];
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Lấy toàn bộ danh sách quán (từ Mock hoặc Firebase)
  Future<List<MerchantModel>> layTatCaQuan() async {
    if (!FirebaseCoreService.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 300));
      _allMerchants = MockData.mockMerchants
          .where((m) => m.dangHoatDong)
          .toList();
      return _allMerchants;
    }

    try {
      final snapshot = await _db
          .collection('merchants')
          .get()
          .timeout(const Duration(seconds: 3));
      final docs = snapshot.docs;
      if (docs.isEmpty) {
        _allMerchants = List.from(MockData.mockMerchants);
      } else {
        _allMerchants = docs
            .map((doc) => MerchantModel.fromJson({...doc.data(), 'MaQuan': doc.id}))
            .where((m) => m.dangHoatDong)
            .toList();
      }
      return _allMerchants;
    } catch (e) {
      print('❌ Lỗi layTatCaQuan Firestore: $e');
      _allMerchants = List.from(MockData.mockMerchants);
      return _allMerchants;
    }
  }

  /// Tìm kiếm thông minh theo từ khóa (Không phân biệt hoa/thường & Bỏ dấu tiếng Việt)
  List<MerchantSearchResult> timKiem(String keyword) {
    if (keyword.trim().isEmpty) {
      return _allMerchants
          .map((m) => MerchantSearchResult(merchant: m, matchingFoods: []))
          .toList();
    }

    // Chuyển từ khóa gõ vào thành chuỗi không dấu, viết thường
    final rawQuery = keyword.trim();
    final queryNoTone = removeVietnameseTones(rawQuery);
    final queryTokens = queryNoTone.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    List<MerchantSearchResult> results = [];

    for (final merchant in _allMerchants) {
      final tenQuanNoTone = removeVietnameseTones(merchant.tenQuan);
      final diaChiNoTone = removeVietnameseTones(merchant.diaChi);

      // 1. Kiểm tra khớp Tên quán hoặc Địa chỉ quán
      final isMerchantMatch = queryTokens.every((token) =>
          tenQuanNoTone.contains(token) || diaChiNoTone.contains(token));

      // 2. Tìm tất cả các món ăn của quán khớp với từ khóa
      final matchingFoods = merchant.thucDon.where((food) {
        final tenMonNoTone = removeVietnameseTones(food.tenMon);
        final moTaNoTone = removeVietnameseTones(food.moTa ?? '');

        return queryTokens.every((token) =>
            tenMonNoTone.contains(token) || moTaNoTone.contains(token));
      }).toList();

      // Nếu quán khớp tên HOẶC có ít nhất 1 món ăn trong quán đó khớp ➔ Đưa vào kết quả
      if (isMerchantMatch || matchingFoods.isNotEmpty) {
        results.add(MerchantSearchResult(
          merchant: merchant,
          matchingFoods: matchingFoods,
        ));
      }
    }

    return results;
  }
}
