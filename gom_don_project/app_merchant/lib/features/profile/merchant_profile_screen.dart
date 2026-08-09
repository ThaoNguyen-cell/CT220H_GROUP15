import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared/services/firebase_core.dart';
import 'package:shared/theme/app_colors.dart';
import 'package:shared/test/mock_data.dart';

/// Màn hình Hồ sơ Quán & Cài đặt (Merchant Profile)
class MerchantProfileScreen extends StatefulWidget {
  final String maQuan;
  const MerchantProfileScreen({super.key, this.maQuan = 'QA001'});

  @override
  State<MerchantProfileScreen> createState() => _MerchantProfileScreenState();
}

class _MerchantProfileScreenState extends State<MerchantProfileScreen> {
  bool _isOpen = true;
  bool _isAutoScheduleEnabled = true;
  TimeOfDay _openTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _closeTime = const TimeOfDay(hour: 12, minute: 0);

  Future<void> _signOut(BuildContext context) async {
    if (FirebaseCoreService.isInitialized) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    if (!context.mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  Future<void> _selectOpenTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _openTime,
      helpText: 'CHỌN GIỜ BẮT ĐẦU NHẬN ĐƠN',
    );
    if (picked != null) {
      setState(() {
        _openTime = picked;
        _isAutoScheduleEnabled = true;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🌅 Đã cài giờ mở nhận đơn từ ${_formatTimeOfDay(picked)}!'),
          backgroundColor: AppColors.roleMerchant,
        ),
      );
    }
  }

  Future<void> _selectCloseTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _closeTime,
      helpText: 'CHỌN GIỜ NGẮT NHẬN ĐƠN',
    );
    if (picked != null) {
      setState(() {
        _closeTime = picked;
        _isAutoScheduleEnabled = true;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⏰ Đã cài giờ ngắt nhận đơn lúc ${_formatTimeOfDay(picked)}!'),
          backgroundColor: AppColors.roleMerchant,
        ),
      );
    }
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final h = tod.hour.toString().padLeft(2, '0');
    final m = tod.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }



  @override
  Widget build(BuildContext context) {
    final merchant = MockData.getMerchantById(widget.maQuan) ?? MockData.mockMerchants.first;
    String email = merchant.email.isNotEmpty ? merchant.email : '${widget.maQuan.toLowerCase()}@gomdon.vn';
    if (FirebaseCoreService.isInitialized) {
      try {
        email = FirebaseAuth.instance.currentUser?.email ?? email;
      } catch (_) {}
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Hồ sơ Quán ăn 🏬', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleMerchant,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Thẻ Header Quán
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppColors.roleMerchant.withOpacity(0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.roleMerchant, width: 2),
                    ),
                    child: const Icon(Icons.storefront_rounded, size: 44, color: AppColors.roleMerchant),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    merchant.tenQuan,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    merchant.diaChi,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.star_rounded, color: Colors.amber, size: 16),
                            const SizedBox(width: 4),
                            Text('${merchant.danhGia}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.roleMerchant.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Chiết khấu ${(merchant.tyLeChietKhau * 100).toInt()}%',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.roleMerchant),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            const SizedBox(height: 20),

            // 🏬 QUẢN LÝ TRẠNG THÁI NHẬN ĐƠN (BẰNG TAY & HẸN GIỜ TỰ ĐỘNG)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.store_mall_directory_rounded, color: AppColors.roleMerchant, size: 22),
                      SizedBox(width: 8),
                      Text(
                        'Cài đặt Mở/Đóng cửa nhận đơn',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ],
                  ),
                  const Divider(height: 20),

                  // 1. Chế độ BẰNG TAY (Manual Switch)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              _isOpen ? Icons.meeting_room_rounded : Icons.no_meeting_room_rounded,
                              color: _isOpen ? Colors.green : Colors.red,
                              size: 26,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Đóng/Mở bằng tay (Bật/Tắt ngay)',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  Text(
                                    _isOpen ? '🟢 Quán đang MỞ CỬA nhận đơn' : '🔴 Quán đang TẠM ĐÓNG ngưng nhận đơn',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _isOpen ? Colors.green : Colors.red,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _isOpen,
                        activeColor: Colors.green,
                        onChanged: (val) {
                          setState(() => _isOpen = val);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(val ? '🟢 Quán đã MỞ CỬA nhận đơn ngay!' : '🔴 Quán đã TẠM ĐÓNG CỬA ngưng nhận đơn!'),
                              backgroundColor: val ? Colors.green : Colors.red,
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  const Divider(height: 20),

                  // 2. Chế độ TỰ ĐỘNG HẸN GIỜ NHẬN ĐƠN THEO KHUNG GIỜ
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              color: _isAutoScheduleEnabled ? AppColors.roleMerchant : Colors.grey,
                              size: 26,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Khung giờ tự động nhận đơn',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  Text(
                                    _isAutoScheduleEnabled
                                        ? '⏰ Nhận đơn: ${_formatTimeOfDay(_openTime)} ➔ ${_formatTimeOfDay(_closeTime)}'
                                        : '⚪ Đang tắt hẹn giờ tự động',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _isAutoScheduleEnabled ? AppColors.roleMerchant : Colors.grey,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _isAutoScheduleEnabled,
                        activeThumbColor: AppColors.roleMerchant,
                        onChanged: (val) {
                          setState(() => _isAutoScheduleEnabled = val);
                        },
                      ),
                    ],
                  ),

                  // Khung tùy chỉnh khung giờ (Mở - Đóng)
                  if (_isAutoScheduleEnabled) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.roleMerchant.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.roleMerchant.withValues(alpha: 0.2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              // Nút chọn Giờ mở nhận đơn
                              Expanded(
                                child: InkWell(
                                  onTap: _selectOpenTime,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppColors.roleMerchant.withValues(alpha: 0.4)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Row(
                                          children: [
                                            Icon(Icons.wb_sunny_outlined, size: 14, color: Colors.orange),
                                            SizedBox(width: 4),
                                            Text('Giờ mở nhận đơn', style: TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500)),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _formatTimeOfDay(_openTime),
                                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.roleMerchant),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8),
                                child: Icon(Icons.arrow_forward_rounded, color: AppColors.roleMerchant, size: 20),
                              ),
                              // Nút chọn Giờ ngắt nhận đơn
                              Expanded(
                                child: InkWell(
                                  onTap: _selectCloseTime,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppColors.roleMerchant.withValues(alpha: 0.4)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Row(
                                          children: [
                                            Icon(Icons.nightlight_round, size: 14, color: Colors.indigo),
                                            SizedBox(width: 4),
                                            Text('Giờ ngắt nhận đơn', style: TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500)),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _formatTimeOfDay(_closeTime),
                                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.roleMerchant),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 10),
                          Text(
                            '💡 Mẹo: Quán sẽ tự động mở nhận đơn lúc ${_formatTimeOfDay(_openTime)} và ngắt nhận đơn lúc ${_formatTimeOfDay(_closeTime)}.',
                            style: const TextStyle(fontSize: 11, color: Colors.black54, fontStyle: FontStyle.italic),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Các mục cài đặt
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.email_outlined, color: AppColors.roleMerchant),
                    title: const Text('Email tài khoản', style: TextStyle(fontSize: 14)),
                    subtitle: Text(email, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.route_rounded, color: AppColors.roleMerchant),
                    title: const Text('Tuyến giao hàng chính', style: TextStyle(fontSize: 14)),
                    subtitle: Text(merchant.tuyenGiaoHang, style: const TextStyle(fontSize: 13)),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.headset_mic_outlined, color: AppColors.roleMerchant),
                    title: const Text('Tổng đài hỗ trợ GomĐơn', style: TextStyle(fontSize: 14)),
                    subtitle: const Text('1900 6868 (Hotline Bếp 24/7)', style: TextStyle(fontSize: 13)),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // Nút Đăng xuất
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: () => _signOut(context),
                icon: const Icon(Icons.logout_rounded, color: Colors.red),
                label: const Text('Đăng xuất tài khoản', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.red),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
