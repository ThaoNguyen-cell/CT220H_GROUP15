import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/theme/app_colors.dart';

/// Màn hình Quản lý Duyệt Quán ăn & Thực đơn ĐỌC/GHI TRỰC TIẾP FIRESTORE CLOUD
class MerchantManagementScreen extends StatefulWidget {
  const MerchantManagementScreen({super.key});

  @override
  State<MerchantManagementScreen> createState() => _MerchantManagementScreenState();
}

class _MerchantManagementScreenState extends State<MerchantManagementScreen> {
  int _selectedTab = 0; // 0: Đang mở bán, 1: Chờ duyệt, 2: Tạm khóa
  String _searchQuery = '';
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<void> _changeMerchantStatus(String docId, String newStatus) async {
    try {
      await _db.collection('merchants').doc(docId).set({
        'trangThai': newStatus,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Đã cập nhật Firestore: Quán $docId ➔ $newStatus'),
          backgroundColor: AppColors.roleAdmin,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Lỗi cập nhật Firestore: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('🏪 Quản Lý Quán Ăn (Firestore Realtime)', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleAdmin,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          // Header Search Bar & Filter Tabs
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Tìm theo tên quán, địa chỉ, số điện thoại...',
                    prefixIcon: const Icon(Icons.search, color: AppColors.roleAdmin),
                    filled: true,
                    fillColor: AppColors.background,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildTabChip(0, '🟢 Đang mở bán'),
                    const SizedBox(width: 8),
                    _buildTabChip(1, '⏳ Chờ duyệt'),
                    const SizedBox(width: 8),
                    _buildTabChip(2, '🔴 Tạm khóa'),
                  ],
                ),
              ],
            ),
          ),

          // Realtime StreamBuilder từ Cloud Firestore
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _db.collection('merchants').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('❌ Lỗi tải dữ liệu Firestore: ${snapshot.error}', style: const TextStyle(color: Colors.red)));
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: AppColors.roleAdmin));
                }

                final docs = snapshot.data?.docs ?? [];
                
                // Map Firestore documents
                List<Map<String, dynamic>> items = docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return {
                    'docId': doc.id,
                    'maQuan': data['maQuan'] ?? doc.id,
                    'tenQuan': data['tenQuan'] ?? 'Quán ăn',
                    'diaChi': data['diaChi'] ?? 'Chưa cập nhật địa chỉ',
                    'soDienThoai': data['soDienThoai'] ?? 'Chưa có SĐT',
                    'danhGia': (data['danhGia'] ?? 0.0).toDouble(),
                    'tyLeChietKhau': (data['tyLeChietKhau'] ?? 0.15).toDouble(),
                    'trangThai': data['trangThai'] ?? 'Hoạt động',
                    'tuyenGiaoHang': data['tuyenGiaoHang'] ?? 'Ninh Kiều',
                    'ngayDangKy': data['ngayDangKy'] ?? 'Mới đăng ký',
                  };
                }).toList();

                // Lọc theo Tab & Search
                String targetStatus = 'Hoạt động';
                if (_selectedTab == 1) targetStatus = 'Chờ duyệt';
                if (_selectedTab == 2) targetStatus = 'Tạm khóa';

                final filtered = items.where((m) {
                  final matchStatus = m['trangThai'] == targetStatus;
                  final q = _searchQuery.toLowerCase().trim();
                  final matchQuery = q.isEmpty ||
                      (m['tenQuan'] as String).toLowerCase().contains(q) ||
                      (m['diaChi'] as String).toLowerCase().contains(q) ||
                      (m['soDienThoai'] as String).contains(q);
                  return matchStatus && matchQuery;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.storefront_outlined, size: 60, color: Colors.grey),
                          const SizedBox(height: 12),
                          Text(
                            'Chưa có dữ liệu Quán ăn Firestore ở danh mục này.\n(Hệ thống đang sẵn sàng nhận dữ liệu real-time từ Firestore)',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, idx) {
                    final item = filtered[idx];
                    return _buildMerchantCard(item);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabChip(int index, String label) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.roleAdmin : AppColors.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.roleAdmin : Colors.grey.shade300,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMerchantCard(Map<String, dynamic> item) {
    final docId = item['docId'] as String;
    final isPending = item['trangThai'] == 'Chờ duyệt';
    final isBlocked = item['trangThai'] == 'Tạm khóa';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46, height: 46,
                decoration: BoxDecoration(
                  color: AppColors.roleAdmin.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.storefront_rounded, color: AppColors.roleAdmin, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['tenQuan'],
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SĐT: ${item['soDienThoai']} • ID: $docId',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isPending
                      ? Colors.amber.shade100
                      : (isBlocked ? Colors.red.shade100 : Colors.green.shade100),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  item['trangThai'],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isPending
                        ? Colors.amber.shade900
                        : (isBlocked ? Colors.red.shade900 : Colors.green.shade900),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  item['diaChi'],
                  style: const TextStyle(fontSize: 12, color: Colors.black87),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Chiết khấu: ${(item['tyLeChietKhau'] * 100).toInt()}%',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.roleAdmin)),
              const SizedBox(width: 16),
              Text('Đánh giá: ⭐️ ${item['danhGia'] > 0 ? item['danhGia'] : "Chưa có"}',
                  style: const TextStyle(fontSize: 12, color: Colors.black87)),
            ],
          ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isPending) ...[
                ElevatedButton.icon(
                  onPressed: () => _changeMerchantStatus(docId, 'Hoạt động'),
                  icon: const Icon(Icons.check_circle_rounded, size: 14),
                  label: const Text('✅ Duyệt mở bán', style: TextStyle(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (!isBlocked) ...[
                OutlinedButton.icon(
                  onPressed: () => _changeMerchantStatus(docId, 'Tạm khóa'),
                  icon: const Icon(Icons.block, size: 14, color: Colors.red),
                  label: const Text('Khoá', style: TextStyle(fontSize: 12, color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                ),
              ] else ...[
                ElevatedButton.icon(
                  onPressed: () => _changeMerchantStatus(docId, 'Hoạt động'),
                  icon: const Icon(Icons.lock_open, size: 14),
                  label: const Text('Mở khóa', style: TextStyle(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.roleAdmin,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
