import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/utils/address_helper.dart';
import '../location_hub/location_hub_controller.dart';
import '../room_group/room_detail_controller.dart';
import '../search_food/cart_controller.dart';
import '../auth/login_controller.dart';
import 'payment_controller.dart';
import '../../core/app_colors.dart';
import '../../core/app_routes.dart';
import '../../core/utils/time_helper.dart';

/// Màn hình Thanh toán & Tạm khóa tiền
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final _controller = PaymentController();
  final _cart = CartController.instance;
  String _luaChon = 'Chắc chắn ăn';
  bool _isLoading = false;

  static const int _phiShipGoc = 30000;

  int get _tongTienMon => _cart.tongTienMon;
  int get _soTienTamKhoa => _tongTienMon + _phiShipGoc;

  String _selectedHubId = 'HUB_CR01';
  int _soThanhVienHienTai = 0;

  String get _maPhong {
    final maQuan = _cart.merchant?.maQuan ?? 'QA001';
    final ngayGiao = TimeHelper.tinhNgayGiao();
    if (_cart.currentRoomId != null && _cart.currentRoomId!.isNotEmpty) {
      if (_cart.currentRoomId!.contains(maQuan) &&
          _cart.currentRoomId!.contains(ngayGiao)) {
        return _cart.currentRoomId!;
      }
    }
    // CR-COR03: Tạo mã phòng đồng bộ theo ngày giao của phiên (trước 10h = hôm nay, sau 10h = ngày mai)
    return RoomDetailController.taoMaPhongChuan(
      _selectedHubId,
      maQuan,
      ngayGiao: ngayGiao,
    );
  }

  ShippingEstimate get _duToanShip => PaymentController.uocTinhPhiShipGom(
        phiShipGoc: _phiShipGoc,
        soThanhVienHienTai: _soThanhVienHienTai,
      );

  final _diaChiCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _luaChon = LoginController.currentUser?.luaChonMacDinh ?? 'Chắc chắn ăn';
    _loadSavedAddress();
    TimeHelper.timeNotifier.addListener(_onTimeChanged);
  }

  void _onTimeChanged() {
    if (mounted) {
      setState(() {});
      _loadRoomMemberCount();
    }
  }

  Future<void> _loadRoomMemberCount() async {
    final count = await _controller.laySoThanhVienPhong(_maPhong);
    if (mounted) {
      setState(() => _soThanhVienHienTai = count);
    }
  }

  Future<void> _loadSavedAddress() async {
    final savedAddr = await LocationHubController.layDiaChiChiTietDaLuu();
    final savedHub = await LocationHubController().layHubDaLuu();
    if (mounted) {
      setState(() {
        if (savedAddr != null && savedAddr.isNotEmpty) {
          _diaChiCtrl.text = savedAddr;
        }
        if (savedHub != null && savedHub.isNotEmpty) {
          _selectedHubId = savedHub;
        }
      });
      await _loadRoomMemberCount();
    }
  }

  @override
  void dispose() {
    TimeHelper.timeNotifier.removeListener(_onTimeChanged);
    _diaChiCtrl.dispose();
    super.dispose();
  }

  Future<void> _layGpsTuDong() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('🎯 Đang tự động quét định vị GPS vị trí của bạn...')),
    );
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠️ Quyền GPS bị từ chối. Vui lòng tự gõ địa chỉ.'), backgroundColor: AppColors.warning),
        );
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      final autoAddress = AddressHelper.reverseGeocode(pos.latitude, pos.longitude);
      setState(() {
        _diaChiCtrl.text = autoAddress;
      });
      await LocationHubController.luuDiaChiChiTiet(autoAddress, lat: pos.latitude, lng: pos.longitude);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('🎯 Đã định vị thành công vị trí GPS của bạn!'), backgroundColor: AppColors.success),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Lỗi định vị GPS: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  void _showRequiredAddressDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.location_off_rounded, color: AppColors.error, size: 28),
            SizedBox(width: 8),
            Expanded(
              child: Text('Cần địa chỉ cụ thể!',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ],
        ),
        content: const Text(
          'Bạn phải nhập địa chỉ nhận hàng chi tiết (Tòa nhà, số nhà, số phòng) hoặc định vị GPS để tài xế giao tận tay!',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _layGpsTuDong();
            },
            icon: const Icon(Icons.my_location, size: 16),
            label: const Text('🎯 Lấy GPS'),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.primary),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, AppRoutes.locationHub);
            },
            icon: const Icon(Icons.map, size: 16),
            label: const Text('🗺️ Mở Bản Đồ'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _datHang() async {
    if (_diaChiCtrl.text.trim().isEmpty) {
      _showRequiredAddressDialog();
      return;
    }

    setState(() => _isLoading = true);

    final ketQua = await _controller.thucHienDatHang(
      tongTienMon: _tongTienMon,
      phiShipGoc: _phiShipGoc,
      luaChon: _luaChon,
      danhSachMonAn: _cart.items,
      maQuan: _cart.merchant?.maQuan ?? 'QA001',
      tenQuan: _cart.merchant?.tenQuan ?? 'Quán ăn',
      maPhong: _maPhong,
      maHub: _selectedHubId,
      diaChiChiTiet: _diaChiCtrl.text.trim(),
    );

    setState(() => _isLoading = false);

    if (!mounted) return;
    if (ketQua.success) {
      _cart.clearCart(); // Xóa giỏ hàng sau khi đặt thành công
      _showSuccessDialog(ketQua);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ketQua.message), backgroundColor: AppColors.error),
      );
    }
  }

  void _showSuccessDialog(PlaceOrderResult ketQua) {
    final maDon = ketQua.maDonHang ?? '';
    final maPin = ketQua.maXacThuc ?? '';
    final soTienKhoa = ketQua.soTienTamKhoa ?? _soTienTamKhoa;
    final phiShipThucTe = ketQua.phiShipThucTe ?? _phiShipGoc;
    final tienTietKiem = ketQua.tienTietKiemDuKien ?? 0;
    final soTV = ketQua.soThanhVienPhong ?? 1;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Column(children: [
          Icon(Icons.check_circle, color: AppColors.success, size: 60),
          SizedBox(height: 8),
          Text('Đặt hàng thành công!', textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Mã đơn: $maDon',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          if (ketQua.maPhong != null)
            Text('Phòng gom: ${ketQua.maPhong}',
              style: const TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          // Mã PIN
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary, width: 2),
            ),
            child: Column(children: [
              const Text('🔐 Mã PIN xác nhận giao hàng',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              Text(maPin, style: const TextStyle(
                fontSize: 36, fontWeight: FontWeight.bold,
                color: AppColors.primary, letterSpacing: 10,
              )),
              const SizedBox(height: 4),
              const Text('Đưa mã này cho tài xế khi nhận đồ',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                textAlign: TextAlign.center),
            ]),
          ),
          const SizedBox(height: 12),
          // Minh bạch số tiền tạm khóa & phí ship thực tế theo bậc phòng gom (CR-PER02)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
            ),
            child: Column(children: [
              _buildRow('Tạm khóa ví:', TimeHelper.formatVND(soTienKhoa),
                  isBold: true, color: AppColors.warning),
              _buildRow(
                'Ship tạm tính ($soTV người):',
                phiShipThucTe == 0 ? 'FREESHIP (0đ)' : TimeHelper.formatVND(phiShipThucTe),
                isBold: true,
                color: AppColors.success,
              ),
              if (tienTietKiem > 0)
                _buildRow(
                  'Dự kiến hoàn ví lúc 10:00:',
                  '+${TimeHelper.formatVND(tienTietKiem)}',
                  isBold: true,
                  color: AppColors.primary,
                ),
            ]),
          ),
          const SizedBox(height: 10),
          // Thông báo về chốt đơn
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.info.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'ℹ️ Phiên giao ngày ${ketQua.ngayGiao ?? TimeHelper.tinhNgayGiao()} — Đúng 10:00 sáng hệ thống tự động chốt đơn và hoàn tiền ship thừa về ví.',
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
        ]),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pushNamedAndRemoveUntil(
                context, AppRoutes.home, (r) => false),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Về trang chủ'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = LoginController.currentUser;
    final soDu = user?.soDuVi ?? 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Thanh toán', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Danh sách món đã đặt
          if (!_cart.isEmpty) ...[
            _buildSection('🛒 Món đã chọn', [
              ..._cart.items.map((item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(item.tenMon, style: const TextStyle(fontWeight: FontWeight.w500)),
                    if (item.ghiChuMon != null)
                      Text('📝 ${item.ghiChuMon}',
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ])),
                  Text('x${item.soLuong}', style: const TextStyle(color: AppColors.textSecondary)),
                  const SizedBox(width: 8),
                  Text(TimeHelper.formatVND(item.thanhTien),
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                ]),
              )),
            ]),
            const SizedBox(height: 14),
          ],

          // Dự toán phí ship theo bậc gom đơn & Khoản tiết kiệm (CR-PER02)
          _buildShippingEstimateSection(),
          const SizedBox(height: 14),

          // Tóm tắt tài chính
          _buildSection('💰 Tóm tắt tài chính', [
            _buildRow('Tiền món ăn', TimeHelper.formatVND(_tongTienMon)),
            _buildRow('Phí ship gốc (đi lẻ 1 người)', TimeHelper.formatVND(_phiShipGoc),
                color: AppColors.textSecondary),
            _buildRow(
              'Phí ship dự kiến (${_duToanShip.soThanhVienSauKhiThamGia} người)',
              _duToanShip.daDatFreeship
                  ? 'FREESHIP (0đ)'
                  : TimeHelper.formatVND(_duToanShip.phiShipDuKien),
              isBold: true,
              color: AppColors.success,
            ),
            if (_duToanShip.tienTietKiemDuKien > 0)
              _buildRow(
                '🎁 Hoàn lại ví lúc 10:00 (dự kiến)',
                '+${TimeHelper.formatVND(_duToanShip.tienTietKiemDuKien)}',
                isBold: true,
                color: AppColors.primary,
              ),
            const Divider(height: 16),
            _buildRow('💰 Tạm khóa ví tối đa', TimeHelper.formatVND(_soTienTamKhoa),
                isBold: true, color: AppColors.warning),
            const SizedBox(height: 4),
            _buildRow('Số dư ví hiện tại',
                TimeHelper.formatVND(soDu.toInt()),
                color: soDu >= _soTienTamKhoa ? AppColors.success : AppColors.error),
          ]),
          const SizedBox(height: 14),

          // Lựa chọn cài đặt (BẮT BUỘC)
          _buildSection('⚙️ Chọn chế độ đơn hàng (Bắt buộc)', [
            const Text('Điều gì xảy ra nếu phòng gom không đủ người?',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 12),
            _buildOptionCard(
              value: 'Chắc chắn ăn', icon: '🍱',
              title: 'Chắc chắn ăn',
              desc: 'Vẫn nhận đơn kể cả khi phải trả phí ship cao hơn nếu ít người gom',
            ),
            const SizedBox(height: 8),
            _buildOptionCard(
              value: 'Đảm bảo rẻ', icon: '💸',
              title: 'Đảm bảo rẻ',
              desc: 'Tự động hủy đơn nếu không đạt freeship. Hoàn tiền ngay lập tức.',
            ),
          ]),
          const SizedBox(height: 14),

          // Thông tin giao hàng
          _buildSection('🚗 Thông tin giao hàng tận nơi', [
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text('Địa chỉ nhận hàng cá nhân (Bắt buộc):',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
                ),
                const SizedBox(width: 6),
                Row(
                  children: [
                    GestureDetector(
                      onTap: _layGpsTuDong,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.my_location, size: 12, color: AppColors.primary),
                            SizedBox(width: 3),
                            Text('🎯 GPS', style: TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => Navigator.pushNamed(context, AppRoutes.locationHub),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.orange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.map, size: 12, color: AppColors.orange),
                            SizedBox(width: 3),
                            Text('🗺️ Bản đồ', style: TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _diaChiCtrl,
              decoration: InputDecoration(
                hintText: 'Nhập địa chỉ cụ thể (Tòa nhà, số phòng, số nhà)...',
                prefixIcon: const Icon(Icons.location_on, color: AppColors.primary),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                filled: true,
                fillColor: AppColors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: _diaChiCtrl.text.trim().isEmpty
                      ? const BorderSide(color: AppColors.error, width: 1.5)
                      : BorderSide.none,
                ),
              ),
              style: const TextStyle(fontSize: 13),
              onChanged: (_) => setState(() {}),
            ),
            if (_diaChiCtrl.text.trim().isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 4, left: 4),
                child: Text('⚠️ Bắt buộc nhập địa chỉ cụ thể để nhận hàng!',
                    style: TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.bold)),
              ),
            const SizedBox(height: 12),
            _buildRow('Ngày giao', TimeHelper.tinhNgayGiao()),
            _buildRow('Giờ giao dự kiến', '11:00 - 12:00'),
            _buildRow('Chốt đơn lúc', '10:00 sáng'),
            _buildRow('Trạng thái đơn', 'Chờ chốt'),
          ]),
          const SizedBox(height: 24),

          // Nút đặt hàng
          SizedBox(
            width: double.infinity, height: 56,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _datHang,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 2,
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Text('🔒 Đặt hàng & Tạm khóa tiền',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text('Khóa ${TimeHelper.formatVND(_soTienTamKhoa)} từ ví',
                        style: const TextStyle(fontSize: 11, color: Colors.white70)),
                    ]),
            ),
          ),
          const SizedBox(height: 16),
        ]),
      ),
    );
  }

  Widget _buildShippingEstimateSection() {
    final est = _duToanShip;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: est.daDatFreeship
              ? [const Color(0xFFECFDF5), const Color(0xFFD1FAE5)]
              : [const Color(0xFFEFF6FF), const Color(0xFFDBEAFE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (est.daDatFreeship ? AppColors.success : AppColors.primary)
              .withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                est.daDatFreeship ? Icons.celebration : Icons.savings_outlined,
                color: est.daDatFreeship ? AppColors.success : AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Dự toán tiết kiệm theo bậc GomĐơn',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: est.daDatFreeship ? AppColors.success : AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${est.soThanhVienSauKhiThamGia}/${ShippingEstimate.nguongFreeship} người',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: est.tyLeLapDay,
              minHeight: 8,
              backgroundColor: Colors.white,
              valueColor: AlwaysStoppedAnimation<Color>(
                est.daDatFreeship ? AppColors.success : AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            est.daDatFreeship
                ? '🎉 Phòng đã đạt mốc FREESHIP! Bạn tiết kiệm trọn ${TimeHelper.formatVND(est.phiShipGoc)} phí ship.'
                : 'Phòng hiện có ${est.soThanhVienHienTai} người → khi bạn tham gia sẽ là ${est.soThanhVienSauKhiThamGia} người '
                  '(ship còn ${TimeHelper.formatVND(est.phiShipDuKien)}). '
                  'Chỉ cần thêm ${est.conThieuDeFreeship} người nữa để FREESHIP 0đ!',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textPrimary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold,
            fontSize: 15, color: AppColors.textPrimary)),
        const SizedBox(height: 12),
        ...children,
      ]),
    );
  }

  Widget _buildRow(String label, String value, {bool isBold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: const TextStyle(color: AppColors.textSecondary)),
        Text(value, style: TextStyle(
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          color: color ?? AppColors.textPrimary,
        )),
      ]),
    );
  }

  Widget _buildOptionCard({
    required String value, required String icon,
    required String title, required String desc,
  }) {
    final isSelected = _luaChon == value;
    return GestureDetector(
      onTap: () => setState(() => _luaChon = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.cardBg : AppColors.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.textHint,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(children: [
          Text(icon, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isSelected ? AppColors.primary : AppColors.textPrimary,
            )),
            Text(desc, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ])),
          if (isSelected)
            const Icon(Icons.radio_button_checked, color: AppColors.primary)
          else
            const Icon(Icons.radio_button_unchecked, color: AppColors.textHint),
        ]),
      ),
    );
  }
}
