import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared/theme/app_colors.dart';
import 'package:shared/test/mock_data.dart';

/// Màn hình Doanh thu & Thống kê Quán (Merchant Analytics)
class MerchantAnalyticsScreen extends StatefulWidget {
  final String maQuan;
  const MerchantAnalyticsScreen({super.key, this.maQuan = 'QA001'});

  @override
  State<MerchantAnalyticsScreen> createState() => _MerchantAnalyticsScreenState();
}

class _MerchantAnalyticsScreenState extends State<MerchantAnalyticsScreen> {
  final _currencyFmt = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ');

  @override
  Widget build(BuildContext context) {
    final merchant = MockData.getMerchantById(widget.maQuan) ?? MockData.mockMerchants.first;
    final orders = MockData.mockOrders;
    
    // Tính toán số liệu thống kê
    final completedOrders = orders.where((o) => o.thanhCong || o.daGiao).toList();
    final totalRevenue = completedOrders.fold<int>(0, (sum, o) => sum + o.tongTienMon);
    final commissionRate = merchant.tyLeChietKhau;
    final platformFee = (totalRevenue * commissionRate).round();
    final netPayout = totalRevenue - platformFee;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Báo cáo & Doanh thu 📊', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleMerchant,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thẻ tổng doanh thu thực nhận
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.roleMerchantDark, AppColors.roleMerchant],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.roleMerchant.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'TỔNG DOANH THU THỰC NHẬN',
                        style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
                      Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 24),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _currencyFmt.format(netPayout),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Đã trừ ${(commissionRate * 100).toInt()}% chiết khấu sàn GomĐơn (${_currencyFmt.format(platformFee)})',
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Lưới 2 thẻ chỉ số
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    title: 'Tổng doanh số',
                    value: _currencyFmt.format(totalRevenue),
                    icon: Icons.monetization_on_rounded,
                    color: Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    title: 'Đơn gom thành công',
                    value: '${completedOrders.length} đơn',
                    icon: Icons.check_circle_rounded,
                    color: Colors.green,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Lịch sử các phòng gom đã hoàn thành
            const Text(
              '📜 Lịch sử các đơn gom đã phục vụ:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 10),

            if (completedOrders.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(child: Text('Chưa có dữ liệu đơn hoàn thành')),
              )
            else
              ...completedOrders.map((order) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.roleMerchant.withOpacity(0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.receipt_long_rounded, color: AppColors.roleMerchant),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(order.maDonHang, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                Text('Khách: ${order.tenKhachHang}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              ],
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _currencyFmt.format(order.tongTienMon),
                              style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.roleMerchant, fontSize: 15),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                order.trangThaiDonHang,
                                style: const TextStyle(fontSize: 10, color: Colors.green, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}
