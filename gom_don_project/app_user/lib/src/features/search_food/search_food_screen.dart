import 'package:flutter/material.dart';
import 'package:shared/models/merchant_model.dart';
import 'search_food_controller.dart';
import '../../core/app_colors.dart';
import '../../core/utils/time_helper.dart';
import 'merchant_detail_screen.dart';

/// Màn hình Tìm kiếm & Lọc món ăn / quán ăn thông minh (Bỏ dấu, Không phân biệt hoa/thường)
/// Đây là Tab đầu tiên trong HomeWrapper
class SearchFoodScreen extends StatefulWidget {
  const SearchFoodScreen({super.key});

  @override
  State<SearchFoodScreen> createState() => _SearchFoodScreenState();
}

class _SearchFoodScreenState extends State<SearchFoodScreen> {
  final _controller = SearchFoodController();
  final _searchCtrl = TextEditingController();
  List<MerchantSearchResult> _results = [];
  bool _isLoading = true;
  String _selectedCategory = 'Tất cả';
  String _selectedCategoryKw = '';
  PriceRangeFilter _priceRange = PriceRangeFilter.tatCa;
  double _minRating = 0.0;
  FoodSortOption _sortBy = FoodSortOption.macDinh;

  final List<Map<String, String>> _categories = [
    {'name': 'Tất cả', 'icon': '🔥', 'kw': ''},
    {'name': 'Cơm tấm / Sườn', 'icon': '🍱', 'kw': 'com'},
    {'name': 'Trà sữa / Trà', 'icon': '🧋', 'kw': 'tra'},
    {'name': 'Bún / Phở', 'icon': '🍜', 'kw': 'bun'},
    {'name': 'Bánh mì', 'icon': '🥖', 'kw': 'banh mi'},
    {'name': 'Gà rán', 'icon': '🍗', 'kw': 'ga'},
  ];

  @override
  void initState() {
    super.initState();
    _loadAll();
    _searchCtrl.addListener(_onSearchChanged);
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    await _controller.layTatCaQuan();
    _onSearchChanged();
    if (mounted) setState(() => _isLoading = false);
  }

  FoodFilterCriteria get _currentCriteria => FoodFilterCriteria(
        keyword: _searchCtrl.text,
        categoryKeyword: _selectedCategoryKw,
        priceRange: _priceRange,
        minRating: _minRating,
        sortBy: _sortBy,
      );

  void _onSearchChanged() {
    final filtered = _controller.timKiemNangCao(_currentCriteria);
    setState(() => _results = filtered);
  }

  /// CR-PER01: Chọn danh mục độc lập, không ghi đè mất từ khóa đang gõ
  void _chonDanhMuc(Map<String, String> cat) {
    setState(() {
      _selectedCategory = cat['name']!;
      _selectedCategoryKw = cat['kw']!;
    });
    _onSearchChanged();
  }

  void _datLaiBoLoc() {
    setState(() {
      _selectedCategory = 'Tất cả';
      _selectedCategoryKw = '';
      _priceRange = PriceRangeFilter.tatCa;
      _minRating = 0.0;
      _sortBy = FoodSortOption.macDinh;
    });
    _onSearchChanged();
  }

  String _priceLabel(PriceRangeFilter r) {
    switch (r) {
      case PriceRangeFilter.tatCa:
        return 'Mọi mức giá';
      case PriceRangeFilter.duoi40k:
        return '< 40.000đ';
      case PriceRangeFilter.tu40Den50k:
        return '40k – 50k';
      case PriceRangeFilter.tren50k:
        return '> 50.000đ';
    }
  }

  String _sortLabel(FoodSortOption s) {
    switch (s) {
      case FoodSortOption.macDinh:
        return 'Mặc định';
      case FoodSortOption.danhGiaCao:
        return 'Đánh giá cao';
      case FoodSortOption.giaTangDan:
        return 'Giá tăng dần';
      case FoodSortOption.giaGiamDan:
        return 'Giá giảm dần';
      case FoodSortOption.chietKhauCao:
        return 'Chiết khấu cao';
    }
  }

  void _chonQuan(MerchantModel merchant) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MerchantDetailScreen(merchant: merchant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          // App Bar kèm Thanh tìm kiếm thông minh
          SliverAppBar(
            pinned: true,
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            title: const Text('GomĐơn 🛵',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(62),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: '🔍 Tìm món (vd: com suon, tra sua, bun bo)...',
                    hintStyle: const TextStyle(fontSize: 13, color: AppColors.textHint),
                    prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18, color: AppColors.textHint),
                            onPressed: () => _searchCtrl.clear(),
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                  ),
                ),
              ),
            ),
          ),

          // Banner cảnh báo 10h / Khuyến mãi (Tự làm mới khi đổi Dev Time)
          ValueListenableBuilder<DateTime>(
            valueListenable: TimeHelper.timeNotifier,
            builder: (context, _, __) {
              final daQua10h = TimeHelper.daQua10h;
              return SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (daQua10h)
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                        ),
                        child: const Row(children: [
                          Icon(Icons.info_outline, color: AppColors.warning),
                          SizedBox(width: 8),
                          Expanded(child: Text(
                            '⏰ Đã qua 10h — Hệ thống đang nhận đơn giao vào trưa mai',
                            style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w500, fontSize: 13),
                          )),
                        ]),
                      ),
                    if (!daQua10h)
                      _buildPromoBanner(),
                  ],
                ),
              );
            },
          ),

          // Nút Lọc Nhanh Danh Mục (Chips Horizontal Scroll)
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Row(
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat['name'];
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${cat['icon']} ${cat['name']}'),
                      selected: isSelected,
                      onSelected: (_) => _chonDanhMuc(cat),
                      selectedColor: AppColors.primary,
                      backgroundColor: Colors.white,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Colors.white : AppColors.textPrimary,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isSelected ? AppColors.primary : Colors.grey.shade300,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // Thanh Lọc Nâng Cao & Sắp Xếp Đa Tiêu Chí (CR-PER01)
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Row(
                children: [
                  // Lọc khoảng giá
                  PopupMenuButton<PriceRangeFilter>(
                    onSelected: (val) {
                      setState(() => _priceRange = val);
                      _onSearchChanged();
                    },
                    itemBuilder: (_) => PriceRangeFilter.values
                        .map((r) => PopupMenuItem(
                              value: r,
                              child: Row(
                                children: [
                                  Icon(
                                    _priceRange == r
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_off,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(_priceLabel(r), style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            ))
                        .toList(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _priceRange != PriceRangeFilter.tatCa
                            ? AppColors.primary.withValues(alpha: 0.12)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _priceRange != PriceRangeFilter.tatCa
                              ? AppColors.primary
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.payments_outlined,
                              size: 14,
                              color: _priceRange != PriceRangeFilter.tatCa
                                  ? AppColors.primary
                                  : AppColors.textSecondary),
                          const SizedBox(width: 4),
                          Text(
                            _priceLabel(_priceRange),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: _priceRange != PriceRangeFilter.tatCa
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: _priceRange != PriceRangeFilter.tatCa
                                  ? AppColors.primary
                                  : AppColors.textPrimary,
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down, size: 16),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Lọc đánh giá >= 4.8 sao
                  FilterChip(
                    label: const Text('⭐ ≥ 4.8'),
                    selected: _minRating >= 4.8,
                    onSelected: (selected) {
                      setState(() => _minRating = selected ? 4.8 : 0.0);
                      _onSearchChanged();
                    },
                    selectedColor: Colors.amber.shade100,
                    backgroundColor: Colors.white,
                    checkmarkColor: Colors.amber.shade900,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: _minRating >= 4.8 ? FontWeight.bold : FontWeight.normal,
                      color: _minRating >= 4.8 ? Colors.amber.shade900 : AppColors.textPrimary,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        color: _minRating >= 4.8 ? Colors.amber.shade700 : Colors.grey.shade300,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Sắp xếp
                  PopupMenuButton<FoodSortOption>(
                    onSelected: (val) {
                      setState(() => _sortBy = val);
                      _onSearchChanged();
                    },
                    itemBuilder: (_) => FoodSortOption.values
                        .map((s) => PopupMenuItem(
                              value: s,
                              child: Row(
                                children: [
                                  Icon(
                                    _sortBy == s
                                        ? Icons.check_circle
                                        : Icons.circle_outlined,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(_sortLabel(s), style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            ))
                        .toList(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _sortBy != FoodSortOption.macDinh
                            ? AppColors.primary.withValues(alpha: 0.12)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _sortBy != FoodSortOption.macDinh
                              ? AppColors.primary
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sort,
                              size: 14,
                              color: _sortBy != FoodSortOption.macDinh
                                  ? AppColors.primary
                                  : AppColors.textSecondary),
                          const SizedBox(width: 4),
                          Text(
                            'Sắp xếp: ${_sortLabel(_sortBy)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: _sortBy != FoodSortOption.macDinh
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: _sortBy != FoodSortOption.macDinh
                                  ? AppColors.primary
                                  : AppColors.textPrimary,
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down, size: 16),
                        ],
                      ),
                    ),
                  ),

                  // Nút đặt lại bộ lọc
                  if (_currentCriteria.coBoLocNangCao) ...[
                    const SizedBox(width: 8),
                    ActionChip(
                      label: const Text('Đặt lại', style: TextStyle(fontSize: 11, color: AppColors.error)),
                      avatar: const Icon(Icons.refresh, size: 14, color: AppColors.error),
                      backgroundColor: AppColors.error.withValues(alpha: 0.08),
                      onPressed: _datLaiBoLoc,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: AppColors.error.withValues(alpha: 0.3)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Tiêu đề danh sách kết quả
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(children: [
                const Text('🏪 Quán ăn đối tác',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('${_results.length} quán phù hợp',
                      style: const TextStyle(color: AppColors.primary,
                          fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ]),
            ),
          ),

          // Danh sách quán phù hợp
          _isLoading
              ? const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator(color: AppColors.primary)))
              : _results.isEmpty
                  ? SliverFillRemaining(
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.search_off, size: 64, color: AppColors.textHint),
                            const SizedBox(height: 12),
                            Text('Không tìm thấy quán nào với từ khóa "${_searchCtrl.text}"',
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
                            const SizedBox(height: 8),
                            const Text('Gợi ý: Thử tìm "com", "tra sua", "bun", "ga" không dấu!',
                                style: TextStyle(color: AppColors.textHint, fontSize: 12)),
                          ],
                        ),
                      ),
                    )
                  : SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (_, i) => _buildMerchantCard(_results[i]),
                          childCount: _results.length,
                        ),
                      ),
                    ),
        ],
      ),
    );
  }

  Widget _buildPromoBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0046FF),
            Color(0xFF7B2FFF),
            Color(0xFFFF3CAC),
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7B2FFF).withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -10, top: -20,
            child: Container(
              width: 90, height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Text('⚡', style: TextStyle(fontSize: 26)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.amber,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        '🔥 GOM ĐƠN TIẾT KIỆM',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black87),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Đồng giá Ship 3k - 5k cho mọi quán!',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const Text(
                      'Chốt đơn trước 10:00 AM • Giao tận nơi 11:30 - 12:00',
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _buildMerchantCard(MerchantSearchResult result) {
    final merchant = result.merchant;
    final matchingFoods = result.matchingFoods;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(children: [
          // Banner Ảnh quán
          SizedBox(
            height: 120,
            width: double.infinity,
            child: Stack(fit: StackFit.expand, children: [
              Image.network(
                merchant.hinhAnhQuan ?? 'https://picsum.photos/400/200',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  child: const Icon(Icons.restaurant, size: 50, color: AppColors.primary),
                ),
              ),
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.transparent, Colors.black54],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              // Đánh giá Rating
              Positioned(
                top: 8, right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(children: [
                    const Icon(Icons.star, size: 13, color: Colors.amber),
                    const SizedBox(width: 3),
                    Text(merchant.danhGia.toStringAsFixed(1),
                        style: const TextStyle(color: Colors.white,
                            fontSize: 12, fontWeight: FontWeight.bold)),
                  ]),
                ),
              ),
              // Tên quán
              Positioned(
                bottom: 10, left: 12, right: 12,
                child: Text(merchant.tenQuan,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ]),
          ),

          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.location_on, size: 13, color: AppColors.textSecondary),
                const SizedBox(width: 3),
                Expanded(child: Text(merchant.diaChi,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.delivery_dining, size: 13, color: AppColors.accent),
                const SizedBox(width: 3),
                Expanded(child: Text(merchant.tuyenGiaoHang,
                    style: const TextStyle(fontSize: 12, color: AppColors.accent))),
              ]),

              // 🔥 HIỂN THỊ CÁC MÓN KHỚP TỪ KHÓA / BỘ LỌC (CR-PER01)
              if (matchingFoods.isNotEmpty &&
                  (_searchCtrl.text.trim().isNotEmpty || _currentCriteria.coBoLocNangCao)) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.manage_search, size: 14, color: Colors.orange.shade800),
                        const SizedBox(width: 4),
                        Text(
                          'Món khớp từ khóa tìm kiếm (${matchingFoods.length}):',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade900),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      ...matchingFoods.take(3).map((food) => Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Row(children: [
                              const Icon(Icons.restaurant_menu, size: 12, color: AppColors.primary),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  food.tenMon,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary),
                                ),
                              ),
                              Text(
                                TimeHelper.formatVND(food.giaTien),
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary),
                              ),
                            ]),
                          )),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 8),
              const Divider(height: 1),
              const SizedBox(height: 8),

              // Hiển thị thực đơn tiêu biểu
              ...merchant.thucDon.take(2).map((food) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  const Text('•', style: TextStyle(color: AppColors.textHint)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(food.tenMon,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: AppColors.textPrimary))),
                  Text(TimeHelper.formatVND(food.giaTien),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                          color: AppColors.primary)),
                ]),
              )),
              if (merchant.thucDon.length > 2)
                Text('+${merchant.thucDon.length - 2} món khác...',
                    style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
              const SizedBox(height: 8),

              // Nút Đặt món
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _chonQuan(merchant),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Xem thực đơn & Đặt món',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }
}
