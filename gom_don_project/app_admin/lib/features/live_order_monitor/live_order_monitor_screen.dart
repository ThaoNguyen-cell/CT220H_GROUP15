import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/shared.dart';
import 'package:shared/theme/app_colors.dart';

/// Màn hình Bảng Giám Sát Đơn Hàng Real-time ĐỌC/GHI TRỰC TIẾP FIRESTORE CLOUD
class LiveOrderMonitorScreen extends StatefulWidget {
  const LiveOrderMonitorScreen({super.key});

  @override
  State<LiveOrderMonitorScreen> createState() => _LiveOrderMonitorScreenState();
}

class _LiveOrderMonitorScreenState extends State<LiveOrderMonitorScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<void> _dispatchDriver(String roomId) async {
    try {
      await _db.collection('rooms').doc(roomId).set({
        'isLateWarning': true,
        'warningReason': '⚠️ ADMIN ĐÃ ĐIỀU PHỐI: Ưu tiên phát chuyến gấp cho Tài xế!',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('📡 Đã phát lệnh ưu đãi phát chuyến gấp trên Firestore cho phòng $roomId!'),
          backgroundColor: AppColors.roleAdmin,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Lỗi gửi tín hiệu: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _callMerchant(String tenQuan) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('📞 Đang gọi tổng đài thúc giục Bếp $tenQuan đẩy nhanh tiến độ làm món!'),
        backgroundColor: Colors.orange.shade800,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('📡 Giám Sát Đơn Hàng (Firestore Live)', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleAdmin,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _db.collection('rooms').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('❌ Lỗi Firestore: ${snapshot.error}', style: const TextStyle(color: Colors.red)));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppColors.roleAdmin));
          }

          final docs = snapshot.data?.docs ?? [];

          List<Map<String, dynamic>> rooms = docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return {
              'docId': doc.id,
              'maPhong': data['maPhong'] ?? doc.id,
              'tenHub': data['tenHub'] ?? 'Hub Giao Hàng',
              'tenQuan': data['tenQuan'] ?? data['merchantName'] ?? 'Quán ăn',
              'soLuongKhach': data['soLuongKhach'] ?? data['totalUsers'] ?? 1,
              'tongTienMon': data['tongTienMon'] ?? data['totalAmount'] ?? 0,
              'trangThai': data['trangThai'] ?? data['status'] ?? '👨‍🍳 Đang chuẩn bị món',
              'taiXe': data['taiXe'] ?? data['driverName'] ?? 'Chưa có tài xế',
              'isLateWarning': data['isLateWarning'] ?? (data['driverName'] == null),
              'warningReason': data['warningReason'] ?? '⚠️ CẢNH BÁO TRỄ: Món sắp xong nhưng chưa có Tài xế nhận chuyến!',
              'thoiGianChot': data['thoiGianChot'] ?? '10:00 AM',
            };
          }).toList();

          final lateCount = rooms.where((r) => r['isLateWarning'] == true).length;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Banner Tổng Quan Vận Hành
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.roleAdminDark, AppColors.roleAdmin],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.radar_rounded, color: Colors.white, size: 36),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('TỔNG BÀN ĐIỀU PHỐI VẬN HÀNH (FIRESTORE LIVE)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            const SizedBox(height: 4),
                            Text('Theo dõi ${rooms.length} phòng gom • $lateCount chuyến cần lưu ý', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                const Text('📋 Danh sách Chuyến gom đơn hôm nay (Firestore):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),

                if (rooms.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        children: [
                          const Icon(Icons.inbox_outlined, size: 60, color: Colors.grey),
                          const SizedBox(height: 12),
                          Text(
                            'Chưa có phòng gom đơn nào tạo trên Firestore.\n(Hệ thống tự động hiển thị ngay khi khách hàng mở phòng gom)',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...rooms.map((room) => _buildLiveRoomCard(room)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLiveRoomCard(Map<String, dynamic> room) {
    final docId = room['docId'] as String;
    final isWarning = room['isLateWarning'] as bool;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: isWarning ? Border.all(color: Colors.red, width: 2) : null,
        boxShadow: [
          BoxShadow(
            color: isWarning ? Colors.red.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('📍 ${room['tenHub']}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Text(room['trangThai'], style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.orange.shade900)),
              ),
            ],
          ),

          const SizedBox(height: 10),
          Text('🏬 Quán: ${room['tenQuan']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 4),
          Text('👥 ${room['soLuongKhach']} người gom • Tổng tiền: ${TimeHelper.formatVND((room['tongTienMon'] as num).toInt())}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          Text('🛵 Tài xế: ${room['taiXe']}', style: const TextStyle(fontSize: 12, color: Colors.black87, fontWeight: FontWeight.w500)),

          if (isWarning) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      room['warningReason'],
                      style: const TextStyle(color: Colors.red, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const Divider(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: () => _callMerchant(room['tenQuan']),
                icon: const Icon(Icons.phone, size: 14, color: Colors.orange),
                label: const Text('Thúc giục Bếp', style: TextStyle(fontSize: 11, color: Colors.orange)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.orange),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _dispatchDriver(docId),
                icon: const Icon(Icons.send_rounded, size: 14),
                label: const Text('📡 Điều phối Tài xế', style: TextStyle(fontSize: 11)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isWarning ? Colors.red.shade700 : AppColors.roleAdmin,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
