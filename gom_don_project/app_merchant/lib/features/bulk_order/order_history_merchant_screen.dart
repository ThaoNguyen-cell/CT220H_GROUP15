import 'package:flutter/material.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/theme/app_colors.dart';
import 'kitchen_dashboard_controller.dart';

/// Màn hình Lịch Sử Chuyến của Quán
/// Hiển thị các chuyến gộp đã hoàn thành (Tài xế đã giao xong 100% đơn cho khách)
class OrderHistoryMerchantScreen extends StatefulWidget {
  final String maQuan;
  const OrderHistoryMerchantScreen({super.key, this.maQuan = 'QA001'});

  @override
  State<OrderHistoryMerchantScreen> createState() => _OrderHistoryMerchantScreenState();
}

class _OrderHistoryMerchantScreenState extends State<OrderHistoryMerchantScreen> {
  final _controller = KitchenDashboardController();
  List<RoomModel> _completedRooms = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final rooms = await _controller.layLichSuPhong(widget.maQuan);
    // Sắp xếp mới nhất lên trước
    rooms.sort((a, b) => b.thoiGianTao.compareTo(a.thoiGianTao));
    setState(() {
      _completedRooms = rooms;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('📋 Lịch Sử Chuyến', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleMerchant,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Làm mới',
            onPressed: _load,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _completedRooms.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history_rounded, size: 80, color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      Text(
                        'Chưa có chuyến nào hoàn thành hôm nay',
                        style: TextStyle(fontSize: 16, color: Colors.grey.shade500, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Các chuyến tài xế đã giao xong 100% cho khách\nsẽ xuất hiện ở đây.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _completedRooms.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final room = _completedRooms[i];
                    return _buildRoomHistoryCard(room);
                  },
                ),
    );
  }

  Widget _buildRoomHistoryCard(RoomModel room) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.green.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.green, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    room.tenHienThi,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Text(
                  '🎉 Đã giao xong',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Thông tin
          _infoRow(Icons.confirmation_number_outlined, 'Mã chuyến', room.maPhongGiaoTiep),
          _infoRow(Icons.calendar_today_rounded, 'Ngày giao', room.ngayGiaoHienThi),
          if (room.tenTaiXe != null && room.tenTaiXe!.isNotEmpty)
            _infoRow(Icons.person_rounded, 'Tài xế', room.tenTaiXe!),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              _statBadge(Icons.people_rounded, '${room.soThanhVien} khách', Colors.blue),
              const SizedBox(width: 8),
              _statBadge(Icons.restaurant_rounded, '${room.tongSoMon} món', Colors.orange),
              if (room.danhSachHubGop.isNotEmpty) ...[
                const SizedBox(width: 8),
                _statBadge(Icons.merge_type_rounded, '${room.danhSachHubGop.length + 1} Hub gộp', Colors.purple),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.grey.shade500),
          const SizedBox(width: 6),
          Text('$label: ', style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _statBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}
