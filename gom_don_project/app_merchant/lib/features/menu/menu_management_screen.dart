import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared/models/merchant_model.dart';
import 'package:shared/theme/app_colors.dart';
import 'menu_controller.dart' as custom;

/// Màn hình Quản lý Thực đơn (Menu Management)
class MenuManagementScreen extends StatefulWidget {
  final String maQuan;
  const MenuManagementScreen({super.key, this.maQuan = 'QA001'});

  @override
  State<MenuManagementScreen> createState() => _MenuManagementScreenState();
}

class _MenuManagementScreenState extends State<MenuManagementScreen> {
  final _menuCtrl = custom.MenuController();
  MerchantModel? _merchant;
  List<FoodItem> _menuList = [];
  Map<String, bool> _availability = {}; // Track in-stock status per item
  bool _isLoading = true;
  String _searchQuery = '';
  final _currencyFmt = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ');

  @override
  void initState() {
    super.initState();
    _loadMenu();
  }

  Future<void> _loadMenu() async {
    setState(() => _isLoading = true);
    final merchant = await _menuCtrl.layThucDonQuan(widget.maQuan);
    if (merchant != null) {
      final initialMap = <String, bool>{};
      for (var item in merchant.thucDon) {
        initialMap[item.maMon] = _availability[item.maMon] ?? true;
      }
      setState(() {
        _merchant = merchant;
        _menuList = merchant.thucDon;
        _availability = initialMap;
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  void _toggleAvailability(String maMon, bool value) {
    setState(() {
      _availability[maMon] = value;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value
              ? '✅ Đã bật bán món ăn trên ứng dụng'
              : '⚠️ Đã chuyển sang TẠM HẾT MÓN',
        ),
        duration: const Duration(seconds: 2),
        backgroundColor: value ? Colors.green : Colors.orange,
      ),
    );
  }

  void _showAddFoodDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.add_circle_outline, color: AppColors.roleMerchant),
            SizedBox(width: 8),
            Text('Thêm Món Ăn Mới', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tên món ăn',
                  hintText: 'VD: Cơm tấm chả trứng',
                  prefixIcon: Icon(Icons.fastfood_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Giá tiền (VNĐ)',
                  hintText: 'VD: 45000',
                  prefixIcon: Icon(Icons.attach_money_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Mô tả ngắn',
                  hintText: 'Thành phần, hương vị đặc biệt...',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final price = int.tryParse(priceCtrl.text.trim()) ?? 0;
              final desc = descCtrl.text.trim();

              if (name.isEmpty || price <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Vui lòng nhập tên món và giá hợp lệ!')),
                );
                return;
              }

              final newFood = FoodItem(
                maMon: 'M${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
                tenMon: name,
                giaTien: price,
                moTa: desc.isEmpty ? null : desc,
              );

              Navigator.pop(ctx);
              final success = await _menuCtrl.themMonMoi(widget.maQuan, newFood);
              if (success) {
                _loadMenu();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('🎉 Đã thêm món mới thành công!'), backgroundColor: Colors.green),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.roleMerchant,
              foregroundColor: Colors.white,
            ),
            child: const Text('Thêm vào thực đơn'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredList = _menuList.where((item) {
      return item.tenMon.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _merchant?.tenQuan ?? 'Thực Đơn Quán 🍲',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.roleMerchant,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddFoodDialog,
        backgroundColor: AppColors.roleMerchant,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('Thêm món mới', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Thanh tìm kiếm món
                Container(
                  padding: const EdgeInsets.all(16),
                  color: Colors.white,
                  child: TextField(
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Tìm kiếm món ăn trong thực đơn...',
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.roleMerchant),
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),

                // Header số lượng
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Danh sách món ăn (${filteredList.length})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.roleMerchant.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_merchant?.thucDon.length ?? 0} món trên hệ thống',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.roleMerchant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Danh sách món
                Expanded(
                  child: filteredList.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.restaurant_menu_rounded, size: 64, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              const Text('Chưa có món ăn phù hợp', style: TextStyle(color: Colors.grey)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 80),
                          itemCount: filteredList.length,
                          itemBuilder: (ctx, idx) {
                            final item = filteredList[idx];
                            final isInStock = _availability[item.maMon] ?? true;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.04),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  // Icon đại diện món
                                  Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      color: isInStock
                                          ? AppColors.roleMerchant.withOpacity(0.1)
                                          : Colors.grey.shade200,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.lunch_dining_rounded,
                                      color: isInStock ? AppColors.roleMerchant : Colors.grey,
                                      size: 30,
                                    ),
                                  ),
                                  const SizedBox(width: 14),

                                  // Thông tin món
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.tenMon,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            decoration: isInStock ? null : TextDecoration.lineThrough,
                                            color: isInStock ? Colors.black87 : Colors.grey,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _currencyFmt.format(item.giaTien),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: isInStock ? AppColors.roleMerchant : Colors.grey,
                                            fontSize: 15,
                                          ),
                                        ),
                                        if (item.moTa != null && item.moTa!.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            item.moTa!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),

                                  // Switch Bật/Tắt hết hàng
                                  Column(
                                    children: [
                                      Switch(
                                        value: isInStock,
                                        activeColor: AppColors.roleMerchant,
                                        onChanged: (val) => _toggleAvailability(item.maMon, val),
                                      ),
                                      Text(
                                        isInStock ? 'Còn hàng' : 'Hết món',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: isInStock ? Colors.green : Colors.red,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
