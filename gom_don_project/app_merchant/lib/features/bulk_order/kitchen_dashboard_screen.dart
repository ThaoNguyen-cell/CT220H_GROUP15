import 'package:flutter/material.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/theme/app_colors.dart';
import 'package:shared/services/time_helper.dart';
import 'kitchen_dashboard_controller.dart';

/// Màn hình Bảng điều khiển Bếp - Đơn tổng (Bulk Order) lúc 10:00
class KitchenDashboardScreen extends StatefulWidget {
  final String maQuan;
  const KitchenDashboardScreen({super.key, this.maQuan = 'QA001'});

  @override
  State<KitchenDashboardScreen> createState() => _KitchenDashboardScreenState();
}

class _KitchenDashboardScreenState extends State<KitchenDashboardScreen> {
  final _controller = KitchenDashboardController();
  List<RoomModel> _rooms = [];
  String? _selectedRoomId;
  Map<String, int> _bulkOrder = {};
  List<OrderModel> _packingOrders = [];
  int _activeTab = 0; // 0: Nấu tổng, 1: Packing List đóng gói
  String _trangThaiBep = 'Chờ chốt';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    TimeHelper.timeNotifier.addListener(_onTimeChanged);
    _loadRooms();
  }

  void _onTimeChanged() {
    if (mounted) {
      _loadRooms();
    }
  }

  @override
  void dispose() {
    TimeHelper.timeNotifier.removeListener(_onTimeChanged);
    super.dispose();
  }

  Future<void> _loadRooms() async {
    setState(() => _isLoading = true);
    final rooms = await _controller.layDanhSachPhongCuaQuan(widget.maQuan);
    if (rooms.isNotEmpty) {
      final validSelected = rooms.any((r) => r.maPhong == _selectedRoomId)
          ? _selectedRoomId!
          : rooms.first.maPhong;
      _rooms = rooms;
      _selectedRoomId = validSelected;
      await _loadBulkOrderForRoom(validSelected);
    } else {
      setState(() {
        _rooms = [];
        _selectedRoomId = null;
        _bulkOrder = {};
        _packingOrders = [];
        _isLoading = false;
      });
    }
  }

  Future<void> _loadBulkOrderForRoom(String maPhong) async {
    final bulk = await _controller.layDonTong(maPhong, maQuan: widget.maQuan);
    final packingList = await _controller.layDanhSachDonPacking(maPhong, maQuan: widget.maQuan);
    
    final room = _rooms.firstWhere((r) => r.maPhong == maPhong, orElse: () => RoomModel(maPhong: maPhong, maHubGoc: '', thoiGianTao: '', ngayGiao: ''));

    final realTotalMon = bulk.values.fold<int>(0, (sum, c) => sum + c);

    // Đồng bộ số lượng món thật vào mảng _rooms local để hiển thị dropdown khớp 100%
    final roomIdx = _rooms.indexWhere((r) => r.maPhong == maPhong);
    if (roomIdx >= 0) {
      final existing = _rooms[roomIdx];
      final uniqueUsersCount = packingList.map((o) => o.maKhachHang).toSet().length;
      _rooms[roomIdx] = RoomModel(
        maPhong: existing.maPhong,
        maHubGoc: existing.maHubGoc,
        maQuan: existing.maQuan,
        tenQuan: existing.tenQuan,
        maTaiXe: existing.maTaiXe,
        tenTaiXe: existing.tenTaiXe,
        thoiGianTao: existing.thoiGianTao,
        ngayGiao: existing.ngayGiao,
        banKinhHienTai: existing.banKinhHienTai,
        trangThaiPhong: existing.trangThaiPhong,
        trangThaiBep: existing.trangThaiBep,
        maPinChuyen: existing.maPinChuyen,
        soThanhVien: uniqueUsersCount > 0 ? uniqueUsersCount : existing.soThanhVien,
        tongSoMon: realTotalMon > 0 ? realTotalMon : (packingList.isEmpty ? 0 : existing.tongSoMon),
        danhSachHubGop: existing.danhSachHubGop,
      );
    }

    setState(() {
      _bulkOrder = bulk;
      _packingOrders = packingList;
      _trangThaiBep = room.trangThaiBep;
      _isLoading = false;
    });
  }

  Future<void> _doiTrangThaiBep(String trangThaiMoi) async {
    if (_selectedRoomId == null) return;
    await _controller.capNhatTrangThaiBep(_selectedRoomId!, trangThaiMoi);
    setState(() => _trangThaiBep = trangThaiMoi);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Bếp đã chuyển trạng thái: $trangThaiMoi'),
          backgroundColor: AppColors.roleMerchant,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? currentRoomId = (_selectedRoomId != null && _rooms.any((r) => r.maPhong == _selectedRoomId))
        ? _selectedRoomId
        : (_rooms.isNotEmpty ? _rooms.first.maPhong : null);

    final selectedRoom = _rooms.firstWhere(
      (r) => r.maPhong == currentRoomId,
      orElse: () => RoomModel(maPhong: currentRoomId ?? '', maHubGoc: '', thoiGianTao: '', ngayGiao: ''),
    );
    final maPinChuyen = selectedRoom.maPinChuyen.isNotEmpty ? selectedRoom.maPinChuyen : '6868';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Quản Lý Bếp 🍳', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleMerchant,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Làm mới đơn',
            onPressed: _loadRooms,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _rooms.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 60),
                        Icon(Icons.hourglass_top_rounded, size: 90, color: AppColors.roleMerchant.withValues(alpha: 0.5)),
                        const SizedBox(height: 16),
                        const Text(
                          '⏳ ĐƠN HÀNG ĐANG GOM NHÓM',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.roleMerchantDark),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '(Chờ chốt thành công lúc 10:00 Sáng)',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.roleMerchant),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: Text(
                            'Khách hàng đang gom đơn cho các chuyến sỉ trong ngày.\nĐúng 10:00 AM, các phòng gom thành công sẽ tự động chốt và chuyển danh sách món về Bếp của bạn!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade700, fontSize: 13, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  // Banner thời gian & Trạng thái Chuyến Gộp
                  Builder(builder: (context) {
                    final isGiaoXong = selectedRoom.trangThaiPhong == 'Đã giao';
                    final isDaBanGiao = selectedRoom.trangThaiBep == 'Đã bàn giao';
                    final isSanSang = selectedRoom.trangThaiBep == 'Sẵn sàng giao' || selectedRoom.trangThaiBep == 'Xong';

                    List<Color> bannerGradient = [AppColors.roleMerchantDark, AppColors.roleMerchant];
                    String titleText = '⏰ 10:00 SÁNG - CHỐT SỈ THÀNH CÔNG (${selectedRoom.ngayGiaoHienThi})';
                    String subtitleText = '🏠 MÃ PHÒNG GIAO TIẾP TÀI XẾ: ${selectedRoom.maPhongGiaoTiep}';
                    IconData bannerIcon = Icons.access_time_filled_rounded;

                    if (isGiaoXong) {
                      bannerGradient = [Colors.green.shade800, Colors.teal.shade700];
                      titleText = '🎉 CHUYẾN HÀNG ĐÃ HOÀN THÀNH KẾT THÚC';
                      subtitleText = '✅ Tài xế (${selectedRoom.tenTaiXe ?? "Tài xế"}) đã giao 100% đơn cho khách';
                      bannerIcon = Icons.check_circle_rounded;
                    } else if (isDaBanGiao) {
                      bannerGradient = [Colors.blue.shade900, Colors.indigo.shade700];
                      titleText = '🚚 ĐÃ BÀN GIAO SỈ CHO TÀI XẾ';
                      subtitleText = '📦 Tài xế (${selectedRoom.tenTaiXe ?? "Tài xế"}) đã nhận hàng và đang đi giao';
                      bannerIcon = Icons.local_shipping_rounded;
                    } else if (isSanSang) {
                      bannerGradient = [Colors.green.shade900, AppColors.roleMerchant];
                      titleText = '🚀 SẴN SÀNG GIAO - CHỜ TÀI XẾ ĐẾN NHẬN';
                      subtitleText = '🔑 Đưa mã PIN hoặc mở QR bên dưới cho Tài xế quét';
                      bannerIcon = Icons.rocket_launch_rounded;
                    }

                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: bannerGradient),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: bannerGradient.first.withValues(alpha: 0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(bannerIcon, color: Colors.white, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  titleText,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            subtitleText,
                            style: const TextStyle(color: Colors.yellowAccent, fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5),
                          ),
                          const SizedBox(height: 12),

                          if (isGiaoXong)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.stars_rounded, color: Colors.yellowAccent, size: 22),
                                  SizedBox(width: 8),
                                  Text(
                                    '🏁 ĐƠN HÀNG ĐÃ HOÀN TẤT THÀNH CÔNG',
                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('🔑 MÃ PIN BÀN GIAO CHUYẾN',
                                          style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                                      Text(maPinChuyen,
                                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 4)),
                                    ],
                                  ),
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      showDialog(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: const Text('🖼️ Mã QR Chuyến Sỉ Bàn Giao'),
                                          content: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.qr_code_2_rounded, size: 140, color: AppColors.roleMerchant),
                                              const SizedBox(height: 8),
                                              Text('Mã PIN Chuyến: $maPinChuyen', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                              const Text('Tài xế đưa máy quét mã này để nhận cả chuyến', style: TextStyle(fontSize: 12, color: Colors.grey)),
                                            ],
                                          ),
                                          actions: [
                                            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
                                          ],
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.qr_code_2, size: 18),
                                    label: const Text('Mở QR'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: AppColors.roleMerchant,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  }),

                  const SizedBox(height: 16),

                  // Chọn phòng gom (Giao diện Dropdown gọn gàng, tên ngắn)
                  if (_rooms.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('🏠 Chọn khu vực gom đơn:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        Text('(${_rooms.length} phòng đang có đơn)', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.roleMerchant.withValues(alpha: 0.3)),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2)),
                        ],
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: currentRoomId,
                          isExpanded: true,
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.roleMerchant),
                          items: _rooms.map((room) {
                            final isGiaoXong = room.trangThaiPhong == 'Đã giao';
                            final isDaBanGiao = room.trangThaiBep == 'Đã bàn giao';
                            final isSanSang = room.trangThaiBep == 'Sẵn sàng giao' || room.trangThaiBep == 'Xong';

                            String badgeText = '${room.tongSoMon} món';
                            Color badgeBg = AppColors.roleMerchant.withValues(alpha: 0.12);
                            Color badgeFg = AppColors.roleMerchant;

                            if (isGiaoXong) {
                              badgeText = '🎉 Đã giao xong';
                              badgeBg = Colors.green.shade100;
                              badgeFg = Colors.green.shade800;
                            } else if (isDaBanGiao) {
                              badgeText = '🚚 Đã bàn giao';
                              badgeBg = Colors.blue.shade100;
                              badgeFg = Colors.blue.shade800;
                            } else if (isSanSang) {
                              badgeText = '🚀 Sẵn sàng';
                              badgeBg = Colors.green.shade100;
                              badgeFg = Colors.green.shade800;
                            }

                            return DropdownMenuItem<String>(
                              value: room.maPhong,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.meeting_room_rounded, size: 18, color: AppColors.roleMerchant),
                                      const SizedBox(width: 8),
                                      Text('${room.maPhongGiaoTiep} - ${room.tenHienThi}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: badgeBg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(badgeText,
                                        style: TextStyle(fontSize: 11, color: badgeFg, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedRoomId = val);
                              _loadBulkOrderForRoom(val);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Thanh Tab Chuyển Đổi Trực Quan Cao Cấp (Segmented Control)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        // Tab 1: Đơn theo Hub - Màu Cam nổi bật
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _activeTab = 0),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: _activeTab == 0 ? Colors.orange.shade800 : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: _activeTab == 0
                                    ? [
                                        BoxShadow(
                                          color: Colors.orange.withValues(alpha: 0.3),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        )
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.analytics_rounded,
                                      size: 16, color: _activeTab == 0 ? Colors.white : Colors.grey.shade700),
                                  const SizedBox(width: 6),
                                  Text(
                                    '📊 Đơn theo Hub (${_bulkOrder.values.fold<int>(0, (a, b) => a + b)})',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: _activeTab == 0 ? Colors.white : Colors.grey.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        // Tab 2: Đơn chi tiết - Màu Xanh Dương nổi bật
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => _activeTab = 1),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: _activeTab == 1 ? Colors.blue.shade700 : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: _activeTab == 1
                                    ? [
                                        BoxShadow(
                                          color: Colors.blue.withValues(alpha: 0.3),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        )
                                      ]
                                    : null,
                               ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.assignment_rounded,
                                      size: 16, color: _activeTab == 1 ? Colors.white : Colors.grey.shade700),
                                  const SizedBox(width: 6),
                                  Text(
                                    '📝 Đơn chi tiết (${_packingOrders.length})',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: _activeTab == 1 ? Colors.white : Colors.grey.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // TAB 0: Nấu tổng sỉ
                  if (_activeTab == 0) ...[
                    if (_bulkOrder.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                        child: const Center(child: Text('Chưa có đơn hàng trong phòng này')),
                      )
                    else
                      ..._bulkOrder.entries.map((e) => Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.restaurant_rounded, color: AppColors.roleMerchant),
                                    const SizedBox(width: 12),
                                    Text(e.key, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: AppColors.roleMerchant.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text('×${e.value}',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.roleMerchant)),
                                ),
                              ],
                            ),
                          )),
                  ],

                  // TAB 1: Packing List Đóng gói từng đơn lẻ
                  if (_activeTab == 1) ...[
                    const Text('🛍️ Bảng đóng gói từng túi đơn hàng:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 8),
                    if (_packingOrders.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                        child: const Center(child: Text('Chưa có đơn đóng gói')),
                      )
                    else
                      ..._packingOrders.map((order) => Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('🛍️ Túi #${order.maDonHang}',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.roleMerchant)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.roleMerchant.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: AppColors.roleMerchant.withValues(alpha: 0.3)),
                                      ),
                                      child: Text('Mã túi: #${order.maDonHang}',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.roleMerchantDark)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text('👤 Khách hàng: ${order.tenKhachHang} (${order.soDienThoaiKhach})',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                Text('📍 Đ/c giao riêng: ${order.diaChiChiTiet}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.access_time_filled, size: 14, color: AppColors.roleMerchant),
                                          const SizedBox(width: 4),
                                          Text('🕒 Đặt lúc: ${order.thoiGianDatHienThi}',
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87)),
                                        ],
                                      ),
                                      Row(
                                        children: [
                                          const Icon(Icons.calendar_month, size: 14, color: Colors.blue),
                                          const SizedBox(width: 4),
                                          Text('📅 Giao: ${order.ngayGiaoHienThi}',
                                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blue.shade800)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 16),
                                ...order.danhSachMonAn.map((item) => Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 2),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('• ${item.tenMon} ${item.ghiChuMon != null ? "(${item.ghiChuMon})" : ""}',
                                              style: const TextStyle(fontSize: 13)),
                                          Text('x${item.soLuong}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                        ],
                                      ),
                                    )),
                              ],
                            ),
                          )),
                  ],

                  const SizedBox(height: 24),

                  const SizedBox(height: 24),

                  // Thanh chuyển nấc Trạng thái Bếp chuẩn nghiệp vụ
                  const Text('⚡ Trạng thái tiến độ làm món của Bếp:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 10),

                  Row(
                    children: [
                      // Nấc 1: Đang chuẩn bị
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _doiTrangThaiBep('Đang chuẩn bị'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: (_trangThaiBep == 'Đang chuẩn bị' || _trangThaiBep == 'Chờ chốt' || _trangThaiBep == 'Đang nấu')
                                ? Colors.orange.shade800
                                : Colors.grey.shade200,
                            foregroundColor: (_trangThaiBep == 'Đang chuẩn bị' || _trangThaiBep == 'Chờ chốt' || _trangThaiBep == 'Đang nấu')
                                ? Colors.white
                                : Colors.black87,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('👨‍🍳 Đang chuẩn bị', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Nấc 2: 15 phút nữa sẵn sàng giao
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _doiTrangThaiBep('15p nữa sẵn sàng giao'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: (_trangThaiBep == '15p nữa sẵn sàng giao' || _trangThaiBep == 'Sắp xong')
                                ? Colors.blue.shade700
                                : Colors.grey.shade200,
                            foregroundColor: (_trangThaiBep == '15p nữa sẵn sàng giao' || _trangThaiBep == 'Sắp xong')
                                ? Colors.white
                                : Colors.black87,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('⏱️ 15p nữa sẵn sàng giao', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Nấc 3: Sẵn sàng giao
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _doiTrangThaiBep('Sẵn sàng giao'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: (_trangThaiBep == 'Sẵn sàng giao' || _trangThaiBep == 'Xong')
                                ? Colors.green.shade700
                                : Colors.grey.shade200,
                            foregroundColor: (_trangThaiBep == 'Sẵn sàng giao' || _trangThaiBep == 'Xong')
                                ? Colors.white
                                : Colors.black87,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('🚀 Sẵn sàng giao', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Thẻ thông tin giải thích nghiệp vụ điều phối cho Merchant
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.roleMerchant.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.roleMerchant.withValues(alpha: 0.2)),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.sensors_rounded, color: AppColors.roleMerchant, size: 18),
                            SizedBox(width: 6),
                            Text('Thông tin điều phối hệ thống:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.roleMerchant)),
                          ],
                        ),
                        SizedBox(height: 4),
                        Text(
                          '• Khi gạt "⏱️ 15p nữa sẵn sàng giao": Hệ thống sẽ gửi tín hiệu thông báo cho TÀI XẾ (Driver) di chuyển dần tới quán để kịp lấy hàng.',
                          style: TextStyle(fontSize: 11, color: Colors.black87, height: 1.3),
                        ),
                        SizedBox(height: 3),
                        Text(
                          '• Khi gạt "🚀 Sẵn sàng giao": Driver sẽ nhận đồ ngay lập tức. Cả TÀI XẾ và DASHBOARD ADMIN đều theo dõi tiến độ này real-time.',
                          style: TextStyle(fontSize: 11, color: Colors.black87, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }
}
