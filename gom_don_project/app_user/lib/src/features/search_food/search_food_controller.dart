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

/// Tùy chọn sắp xếp kết quả tìm kiếm (CR-PER01)
enum FoodSortOption {
  macDinh,
  danhGiaCao,
  giaTangDan,
  giaGiamDan,
  chietKhauCao,
}

/// Bộ lọc khoảng giá món ăn (CR-PER01)
enum PriceRangeFilter {
  tatCa,
  duoi40k,
  tu40Den50k,
  tren50k,
}

/// Tiêu chí tìm kiếm & lọc đa chiều (CR-PER01)
class FoodFilterCriteria {
  final String keyword;
  final String categoryKeyword;
  final PriceRangeFilter priceRange;
  final double minRating;
  final FoodSortOption sortBy;

  const FoodFilterCriteria({
    this.keyword = '',
    this.categoryKeyword = '',
    this.priceRange = PriceRangeFilter.tatCa,
    this.minRating = 0.0,
    this.sortBy = FoodSortOption.macDinh,
  });

  bool get coBoLocNangCao =>
      categoryKeyword.isNotEmpty ||
      priceRange != PriceRangeFilter.tatCa ||
      minRating > 0.0 ||
      sortBy != FoodSortOption.macDinh;
}

/// Model kết quả tìm kiếm gồm Quán ăn + Danh sách món ăn khớp từ khóa
class MerchantSearchResult {
  final MerchantModel merchant;
  final List<FoodItem> matchingFoods;

  MerchantSearchResult({
    required this.merchant,
    required this.matchingFoods,
  });

  /// Giá món thấp nhất trong danh sách khớp (hoặc toàn thực đơn quán)
  int get giaThapNhat {
    final source = matchingFoods.isNotEmpty ? matchingFoods : merchant.thucDon;
    if (source.isEmpty) return 0;
    return source.map((f) => f.giaTien).reduce((a, b) => a < b ? a : b);
  }
}

/// Controller: Xử lý tìm kiếm & lọc quán ăn / món ăn thông minh (Bỏ dấu, Không phân biệt hoa/thường)
class SearchFoodController {
  List<MerchantModel> _allMerchants = [];
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Cho phép nạp trực tiếp danh sách quán (phục vụ kiểm thử đơn vị)
  void setMerchantsForTest(List<MerchantModel> merchants) {
    _allMerchants = List.from(merchants);
  }

  /// Lấy toàn bộ danh sách quán (từ Firestore hoặc Mock)
  Future<List<MerchantModel>> layTatCaQuan() async {
    if (!FirebaseCoreService.isInitialized) {
      _allMerchants = MockData.mockMerchants
          .where((m) => m.dangHoatDong)
          .toList();
      return _allMerchants;
    }

    try {
      final snapshot = await _db.collection('merchants').get();
      final docs = snapshot.docs;
      if (docs.isNotEmpty) {
        _allMerchants = docs
            .map((doc) => MerchantModel.fromJson({...doc.data(), 'MaQuan': doc.id}))
            .where((m) => m.dangHoatDong)
            .toList();
      } else {
        _allMerchants = List.from(MockData.mockMerchants);
      }
      return _allMerchants;
    } catch (e) {
      print('❌ Lỗi layTatCaQuan Firestore: $e');
      _allMerchants = List.from(MockData.mockMerchants);
      return _allMerchants;
    }
  }

  bool _khopKhoangGia(int giaTien, PriceRangeFilter range) {
    switch (range) {
      case PriceRangeFilter.tatCa:
        return true;
      case PriceRangeFilter.duoi40k:
        return giaTien < 40000;
      case PriceRangeFilter.tu40Den50k:
        return giaTien >= 40000 && giaTien <= 50000;
      case PriceRangeFilter.tren50k:
        return giaTien > 50000;
    }
  }

  bool _khopTokens(String text, List<String> tokens) {
    if (tokens.isEmpty) return true;
    final clean = removeVietnameseTones(text);
    return tokens.every((token) => clean.contains(token));
  }

  /// Tìm kiếm thông minh theo từ khóa (tương thích ngược với v1.0.1)
  List<MerchantSearchResult> timKiem(String keyword) {
    return timKiemNangCao(FoodFilterCriteria(keyword: keyword));
  }

  /// Tìm kiếm & Lọc đa tiêu chí (Từ khóa + Danh mục + Khoảng giá + Rating + Sắp xếp) (CR-PER01)
  List<MerchantSearchResult> timKiemNangCao(FoodFilterCriteria criteria) {
    final kwTokens = removeVietnameseTones(criteria.keyword.trim())
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final catTokens = removeVietnameseTones(criteria.categoryKeyword.trim())
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    final List<MerchantSearchResult> results = [];

    for (final merchant in _allMerchants) {
      // 1. Lọc theo điểm đánh giá tối thiểu
      if (merchant.danhGia < criteria.minRating) continue;

      final merchantText = '${merchant.tenQuan} ${merchant.diaChi}';
      final isMerchantMatchKw = kwTokens.isEmpty || _khopTokens(merchantText, kwTokens);
      final isMerchantMatchCat = catTokens.isEmpty || _khopTokens(merchantText, catTokens);

      // 2. Lọc món ăn theo khoảng giá, danh mục và từ khóa
      final foodsByPrice = merchant.thucDon
          .where((f) => _khopKhoangGia(f.giaTien, criteria.priceRange))
          .toList();
      if (criteria.priceRange != PriceRangeFilter.tatCa && foodsByPrice.isEmpty) {
        continue;
      }

      final matchingFoods = foodsByPrice.where((food) {
        final foodText = '${food.tenMon} ${food.moTa ?? ''}';
        final matchCat = catTokens.isEmpty || isMerchantMatchCat || _khopTokens(foodText, catTokens);
        final matchKw = kwTokens.isEmpty || _khopTokens(foodText, kwTokens);
        return matchCat && matchKw;
      }).toList();

      final hasCatFilter = catTokens.isNotEmpty;
      final hasKwFilter = kwTokens.isNotEmpty;
      final hasPriceFilter = criteria.priceRange != PriceRangeFilter.tatCa;

      final bool includeMerchant;
      if (!hasCatFilter && !hasKwFilter && !hasPriceFilter) {
        includeMerchant = true;
      } else if (matchingFoods.isNotEmpty) {
        includeMerchant = true;
      } else if (!hasPriceFilter && isMerchantMatchKw && isMerchantMatchCat) {
        includeMerchant = true;
      } else {
        includeMerchant = false;
      }

      if (includeMerchant) {
        results.add(MerchantSearchResult(
          merchant: merchant,
          matchingFoods: (hasKwFilter || hasCatFilter || hasPriceFilter)
              ? matchingFoods
              : [],
        ));
      }
    }

    // 3. Sắp xếp kết quả theo tiêu chí được chọn
    switch (criteria.sortBy) {
      case FoodSortOption.danhGiaCao:
        results.sort((a, b) => b.merchant.danhGia.compareTo(a.merchant.danhGia));
        break;
      case FoodSortOption.giaTangDan:
        results.sort((a, b) => a.giaThapNhat.compareTo(b.giaThapNhat));
        break;
      case FoodSortOption.giaGiamDan:
        results.sort((a, b) => b.giaThapNhat.compareTo(a.giaThapNhat));
        break;
      case FoodSortOption.chietKhauCao:
        results.sort((a, b) =>
            b.merchant.tyLeChietKhau.compareTo(a.merchant.tyLeChietKhau));
        break;
      case FoodSortOption.macDinh:
        break;
    }

    return results;
  }
}
