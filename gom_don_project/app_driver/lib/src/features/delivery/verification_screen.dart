import 'package:flutter/material.dart';
import 'package:shared/models/order_model.dart';
import 'package:shared/models/room_model.dart';
import 'package:shared/theme/app_colors.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'verification_controller.dart';
import '../../core/driver_auth_helper.dart';

/// Màn hình Xác thực giao hàng bằng PIN hoặc QR Code
class VerificationScreen extends StatefulWidget {
  final String? maPhong; // Có thể null để xem danh sách chuyến đã nhận

  const VerificationScreen({super.key, this.maPhong});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _controller = VerificationController();
  List<OrderModel> _orders = [];
  final Map<String, TextEditingController> _pinControllers = {};
  final Map<String, bool> _verified = {};
  final Map<String, bool> _pinLoading = {};
  final Set<String> _banGiaoSiiDoneRooms = {};
  bool _isLoading = true;
  String? _selectedRoom;
  // Danh sách phòng đầy đủ (RoomModel) — sắp xếp: chưa giao mới trước, đã xong xuống cuối
  List<RoomModel> _myAcceptedRooms = [];
  final _currency = NumberFormat('#,###', 'vi_VN');
  // PIN bàn giao sỉ riêng biệt theo từng phòng (lấy từ Firestore)
  final Map<String, String> _pinChuyenMap = {};

  @override
  void initState() {
    super.initState();
    _selectedRoom = widget.maPhong;
    _initData();
  }

  Future<void> _initData() async {
    setState(() => _isLoading = true);
    if (_selectedRoom != null) {
      await _loadOrders(_selectedRoom!);
    } else {
      await _loadMyAcceptedRooms();
    }
  }

  Future<void> _loadMyAcceptedRooms() async {
    try {
      final (maTaiXe, _) = await DriverAuthHelper.getCurrentDriverInfo();

      final snap1 = await FirebaseFirestore.instance
          .collection('rooms')
          .where('MaTaiXe', isEqualTo: maTaiXe)
          .get();

      final snap2 = await FirebaseFirestore.instance
          .collection('rooms')
          .where('maTaiXe', isEqualTo: maTaiXe)
          .get();

      // Gộp, loại trùng bằng ID
      final Map<String, QueryDocumentSnapshot> docMap = {};
      for (var doc in snap1.docs) docMap[doc.id] = doc;
      for (var doc in snap2.docs) docMap[doc.id] = doc;

      final rooms = docMap.values
          .map((doc) => RoomModel.fromJson({...doc.data() as Map<String, dynamic>, 'MaPhong': doc.id}))
          .where((r) => !r.laPhongPhu && (r.maPhongChinh == null || r.maPhongChinh!.trim().isEmpty))
          .toList();

      // Sắp xếp: Đang giao / Chờ giao lên trước, Đã giao xong mới xuống dưới
      rooms.sort((a, b) {
        final aDone = a.trangThaiPhong == 'Đã giao';
        final bDone = b.trangThaiPhong == 'Đã giao';
        if (aDone != bDone) return aDone ? 1 : -1; // chưa xong lên trước
        // Cùng nhóm → mới nhất lên trên (so sánh ngược)
        return b.thoiGianTao.compareTo(a.thoiGianTao);
      });

      setState(() {
        _myAcceptedRooms = rooms;
        _isLoading = false;
      });
    } catch (e) {
      print('Lỗi load danh sách phòng: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadOrders(String maPhong) async {
    final orders = await _controller.layDanhSachDonCuaPhong(maPhong);

    // Lấy mã PIN chào bàn giao sỉ từ Firestore
    await _loadRoomPin(maPhong);

    // Giải phóng controllers cũ
    _pinControllers.forEach((key, ctrl) => ctrl.dispose());
    _pinControllers.clear();
    _verified.clear();
    _pinLoading.clear();

    for (var o in orders) {
      _pinControllers[o.maDonHang] = TextEditingController();
      _verified[o.maDonHang] = o.trangThaiDonHang == 'Đã giao';
      _pinLoading[o.maDonHang] = false;
    }
    setState(() {
      _orders = orders;
      _isLoading = false;
    });
  }

  // ── Lấy PIN bàn giao sỉ của phòng từ Firestore ──────────────────────
  Future<void> _loadRoomPin(String maPhong) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('rooms').doc(maPhong).get();
      if (doc.exists) {
        final data = doc.data()!;
        final pin = data['MaPinChuyen'] ?? data['maPinChuyen'] ?? '';
        if (pin.toString().isNotEmpty) {
          setState(() => _pinChuyenMap[maPhong] = pin.toString());
          return;
        }
      }
    } catch (_) {}
    // Fallback: nếu không lấy được từ Firestore, để trống để bắt buộc nhập
    setState(() => _pinChuyenMap.putIfAbsent(maPhong, () => ''));
  }

  // ── Xác nhận PIN ─────────────────────────────────────
  Future<void> _xacNhanPin(OrderModel order) async {
    final pin = _pinControllers[order.maDonHang]?.text.trim() ?? '';
    if (pin.isEmpty) {
      _showSnack('Vui lòng nhập mã PIN 4 số!', isError: true);
      return;
    }

    setState(() => _pinLoading[order.maDonHang] = true);
    final ok =
        await _controller.xacNhanhPin(order.maDonHang, pin, order.maXacThuc);
    setState(() {
      _pinLoading[order.maDonHang] = false;
      if (ok) _verified[order.maDonHang] = true;
    });

    if (!mounted) return;
    if (ok) {
      _pinControllers[order.maDonHang]?.clear();
      _showSnack('✅ Đã giao thành công cho ${order.tenKhachHang}!');
    } else {
      _showSnack('❌ Mã PIN không chính xác!', isError: true);
    }
  }

  // ── Giả lập quét QR ──────────────────────────────────────────────
  Future<void> _quetMaQR(OrderModel order) async {
    final qrCode = await showDialog<String>(
      context: context,
      builder: (context) {
        String inputVal = '';
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(children: const [
            Icon(Icons.qr_code_scanner, color: AppColors.primary, size: 28),
            SizedBox(width: 10),
            Text('Quét mã QR', style: TextStyle(fontWeight: FontWeight.bold)),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Khách hàng ${order.tenKhachHang} sẽ hiện mã QR trên điện thoại.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 16),
              // Mock QR input
              TextField(
                autofocus: true,
                onChanged: (val) => inputVal = val,
                keyboardType: TextInputType.number,
                maxLength: 10,
                decoration: InputDecoration(
                  labelText: 'Nhập nội dung mã QR',
                  hintText: '${order.maXacThuc} hoặc ${order.maDonHang}',
                  prefixIcon: const Icon(Icons.qr_code),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: AppColors.primary, width: 2),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '💡 Demo: Nhập PIN "${order.maXacThuc}" hoặc mã đơn "${order.maDonHang}" để test.',
                  style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue.shade700,
                      fontStyle: FontStyle.italic),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child:
                  const Text('Hủy', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, inputVal),
              icon: const Icon(Icons.qr_code_scanner, size: 18),
              label: const Text('Xác nhận quét'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        );
      },
    );

    if (qrCode != null && qrCode.isNotEmpty) {
      setState(() => _pinLoading[order.maDonHang] = true);
      final ok = await _controller.xacNhanQR(
          order.maDonHang, qrCode, order.maXacThuc);
      setState(() {
        _pinLoading[order.maDonHang] = false;
        if (ok) _verified[order.maDonHang] = true;
      });
      if (!mounted) return;
      _showSnack(
        ok
            ? '🎉 Quét QR thành công! Đã giao cho ${order.tenKhachHang}'
            : '❌ Mã QR không hợp lệ!',
        isError: !ok,
      );
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor:
          isError ? Colors.red.shade700 : Colors.green.shade700,
      behavior: SnackBarBehavior.floating,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }
  String _formatRoomName(String maPhong) {
    if (maPhong.contains('CR01')) return 'KDC Hồng Loan';
    if (maPhong.contains('CR02')) return 'KCN Hưng Phú 1';
    if (maPhong.contains('CR03')) return 'KCN Hưng Phú 2';
    if (maPhong.contains('NK01')) return 'Vincom Xuân Khánh';
    if (maPhong.contains('NK02')) return 'ĐH Cần Thơ (Khu II)';
    if (maPhong.contains('HUB001')) return 'Tòa nhà Viettel';
    if (maPhong.contains('HUB002')) return 'Co.opMart Hưng Lợi';
    if (maPhong.contains('HUB003')) return 'FPT Software';
    if (maPhong.length > 8) return 'Chuyến #${maPhong.substring(maPhong.length - 4)}';
    return 'Chuyến $maPhong';
  }

  // ── Build ─────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    // Tính tỉ lệ giao hàng
    final total = _orders.length;
    final done = _verified.values.where((v) => v).length;
    final progress = total == 0 ? 0.0 : done / total;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _selectedRoom != null
              ? 'Giao hàng: ${_formatRoomName(_selectedRoom!)}'
              : 'Chuyến xe của tôi',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        elevation: 0,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        leading: _selectedRoom != null && widget.maPhong == null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() {
                    _selectedRoom = null;
                    _orders.clear();
                    _isLoading = true;
                  });
                  _initData();
                },
              )
            : null,
        bottom: _selectedRoom != null && total > 0
            ? PreferredSize(
                preferredSize: const Size.fromHeight(6),
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.white30,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : null,
      ),
      body: _isLoading
          ? const Center(
              child:
                  CircularProgressIndicator(color: AppColors.primary))
          : _selectedRoom != null
              ? _buildOrderListView(done, total)
              : _buildRoomSelectionView(),
    );
  }

  // ── Tab: Chọn phòng ────────────────────────────────────────
  Widget _buildRoomSelectionView() {
    if (_myAcceptedRooms.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.directions_car_filled_outlined,
                  size: 90, color: Colors.grey.shade300),
              const SizedBox(height: 20),
              const Text(
                'Bạn chưa nhận chuyến nào hôm nay!',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'Vào "Danh sách chuyến xe" để nhận chuyến trước.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14, color: Colors.grey.shade500),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Quay lại danh sách'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // "Đang giao" / "Chờ giao" = phòng chưa hoàn tất giao cho 100% khách (trangThaiPhong != 'Đã giao')
    // "Đã hoàn thành" = phòng tài xế đã xác nhận giao xong 100% tất cả các đơn cho khách (trangThaiPhong == 'Đã giao')
    final pendingRooms = _myAcceptedRooms.where((r) => r.trangThaiPhong != 'Đã giao').toList();
    final doneRooms = _myAcceptedRooms.where((r) => r.trangThaiPhong == 'Đã giao').toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // ── Info banner ────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.primary.withOpacity(0.08), AppColors.primary.withOpacity(0.04)],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primary.withOpacity(0.15)),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.local_shipping, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${pendingRooms.length} chuyến đang giao • ${doneRooms.length} đã xong',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Chọn chuyến để bắt đầu xác nhận giao hàng',
                    style: TextStyle(fontSize: 12, color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ]),
        ),

        // ── Chưa giao xong ──────────────────────────────
        if (pendingRooms.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Container(width: 3, height: 14, color: AppColors.primary,
                  margin: const EdgeInsets.only(right: 8)),
              Text('Đang giao (${pendingRooms.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.primary)),
            ]),
          ),
          ...pendingRooms.map((room) => _buildRoomCard(room, isDone: false)),
        ],

        // ── Đã hoàn thành ────────────────────────────────
        if (doneRooms.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Row(children: [
              Container(width: 3, height: 14, color: Colors.grey.shade400,
                  margin: const EdgeInsets.only(right: 8)),
              Text('Đã hoàn thành (${doneRooms.length})',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.grey.shade500)),
            ]),
          ),
          ...doneRooms.map((room) => _buildRoomCard(room, isDone: true)),
        ],
      ],
    );
  }

  Widget _buildRoomCard(RoomModel room, {required bool isDone}) {
    final timeLabel = _formatRoomTime(room.thoiGianTao);
    final isBepDone = room.trangThaiBep == 'Đã bàn giao';

    return AnimatedOpacity(
      opacity: isDone ? 0.55 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Card(
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: isDone ? 0 : 2,
        color: isDone ? Colors.grey.shade100 : Colors.white,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: isDone ? null : () {
            setState(() {
              _selectedRoom = room.maPhong;
              _isLoading = true;
            });
            _loadOrders(room.maPhong);
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: isDone
                      ? Colors.grey.shade200
                      : AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isDone ? Icons.check_circle_outline : Icons.inventory_2,
                  color: isDone ? Colors.grey.shade400 : AppColors.primary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _formatRoomName(room.maPhong),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: isDone ? Colors.grey.shade500 : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (room.tenQuan != null && room.tenQuan!.isNotEmpty)
                      Text(
                        '🍜 ${room.tenQuan}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDone ? Colors.grey.shade400 : Colors.grey.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Row(children: [
                      Icon(Icons.access_time, size: 12,
                          color: isDone ? Colors.grey.shade400 : Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text(
                        timeLabel,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDone ? Colors.grey.shade400 : Colors.grey.shade600,
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
              // Badge trạng thái
              if (isDone)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle, size: 13, color: Colors.grey.shade500),
                    const SizedBox(width: 4),
                    Text('Đã xong',
                        style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade500,
                            fontWeight: FontWeight.bold)),
                  ]),
                )
              else
                Builder(builder: (context) {
                  final bepStatus = room.trangThaiBep;
                  final isSanSangGiao = bepStatus == 'Sẵn sàng giao' || bepStatus == 'Xong';
                  final isDangChuanBi = bepStatus == 'Đang chuẩn bị' || bepStatus == 'Đang nấu';

                  Color badgeBg = Colors.orange.shade50;
                  Color badgeBorder = Colors.orange.shade200;
                  Color badgeText = Colors.orange.shade700;
                  IconData badgeIcon = Icons.schedule;
                  String badgeLabel = 'Đang chờ';

                  if (isBepDone) {
                    badgeBg = Colors.blue.shade50;
                    badgeBorder = Colors.blue.shade300;
                    badgeText = Colors.blue.shade700;
                    badgeIcon = Icons.local_shipping;
                    badgeLabel = 'Đã lấy hàng';
                  } else if (isSanSangGiao) {
                    badgeBg = Colors.green.shade50;
                    badgeBorder = Colors.green.shade300;
                    badgeText = Colors.green.shade700;
                    badgeIcon = Icons.check_circle_outline;
                    badgeLabel = 'Quán sẵn sàng';
                  } else if (isDangChuanBi) {
                    badgeBg = Colors.orange.shade50;
                    badgeBorder = Colors.orange.shade300;
                    badgeText = Colors.deepOrange;
                    badgeIcon = Icons.soup_kitchen;
                    badgeLabel = 'Quán đang làm';
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: badgeBorder),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(badgeIcon, size: 12, color: badgeText),
                          const SizedBox(width: 4),
                          Text(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 11,
                              color: badgeText,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 4),
                      const Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.primary),
                    ],
                  );
                }),
            ]),
          ),
        ),
      ),
    );
  }

  /// Format thời gian tạo phòng thành chuỗi hiển thị thân thiện
  String _formatRoomTime(String thoiGianTao) {
    if (thoiGianTao.isEmpty) return 'Không rõ giờ';
    try {
      final dt = DateTime.parse(thoiGianTao).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return 'Vừa nhận';
      if (diff.inMinutes < 60) return 'Nhận ${diff.inMinutes} phút trước';
      if (diff.inHours < 24) {
        final hh = dt.hour.toString().padLeft(2, '0');
        final mm = dt.minute.toString().padLeft(2, '0');
        return 'Nhận lúc $hh:$mm';
      }
      return 'Nhận ${dt.day}/${dt.month}';
    } catch (_) {
      return thoiGianTao;
    }
  }

  // ── Tab: Danh sách đơn của phòng ─────────────────────────────────
  Widget _buildOrderListView(int done, int total) {
    if (_orders.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long, size: 60, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            const Text('Không có đơn hàng nào trong phòng này.',
                style: TextStyle(color: Colors.grey, fontSize: 15)),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Summary bar
        _buildProgressSummary(done, total),
        const SizedBox(height: 12),

        // Thẻ Bàn giao cả chuyến sỉ tại Quán (Master Trip Handoff)
        Builder(builder: (context) {
          final isBanGiaoDone = _selectedRoom != null && _banGiaoSiiDoneRooms.contains(_selectedRoom);

          if (isBanGiaoDone) {
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.green.shade300),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.green.shade600,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('✅ ĐÃ NHẬN BÀN GIAO SỈ TỪ BẾP QUÁN',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.green)),
                        SizedBox(height: 2),
                        Text('Đã đối soát PIN Bàn giao sỉ thành công • Sẵn sàng đi giao tới Hub',
                            style: TextStyle(fontSize: 11, color: Colors.black87)),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.orange.shade300),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('🏬 LẤY HÀNG SỈ TẠI BẾP', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.deepOrange)),
                    Text('Bàn giao cả đợt qua PIN Chuyến / QR Quán', style: TextStyle(fontSize: 11, color: Colors.black87)),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    String pinVal = '';
                    final pinDung = _pinChuyenMap[_selectedRoom] ?? '1234';
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('🔑 Bàn giao Chuyến Sỉ tại Quán'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Nhập Mã PIN Chuyến do Bếp/Chủ quán cung cấp:', style: TextStyle(fontSize: 13)),
                            const SizedBox(height: 10),
                            TextField(
                              autofocus: true,
                              keyboardType: TextInputType.number,
                              onChanged: (v) => pinVal = v,
                              decoration: const InputDecoration(hintText: 'Nhập mã PIN 4 số', border: OutlineInputBorder()),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '💡 Demo: Mã PIN Bàn Giao Quán là "$pinDung"',
                                style: TextStyle(fontSize: 12, color: Colors.blue.shade800, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                            child: const Text('Xác nhận bàn giao'),
                          ),
                        ],
                      ),
                    );


                    if (ok == true && pinVal.isNotEmpty) {
                      // Lấy PIN thực của phòng từ map (từ Firestore)
                      final pinDung = _pinChuyenMap[_selectedRoom] ?? '';
                      final res = await _controller.xacNhanPinChuyen(_selectedRoom!, pinVal, pinDung);
                      if (res) {
                        setState(() {
                          _banGiaoSiiDoneRooms.add(_selectedRoom!);
                        });
                        _showSnack('🎉 Đã nhận bàn giao thành công cả chuyến sỉ từ Bếp!');
                      } else {
                        _showSnack('❌ Mã PIN Chuyến không đúng!', isError: true);
                      }
                    }
                  },
                  icon: const Icon(Icons.qr_code_scanner, size: 16),
                  label: const Text('Bàn giao sỉ'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepOrange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 12),
        ..._orders.map((o) => _buildOrderCard(o)),
      ],
    );
  }

  Widget _buildProgressSummary(int done, int total) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: done == total
              ? [Colors.green.shade600, Colors.green.shade800]
              : [AppColors.primary, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryItem('Tổng đơn', total.toString()),
          _buildSummaryItem('Đã giao', done.toString()),
          _buildSummaryItem('Còn lại', '${total - done}'),
          _buildSummaryItem(
            'Tiến độ',
            '${(done / total * 100).toStringAsFixed(0)}%',
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value) {
    return Column(children: [
      Text(value,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold)),
      Text(label,
          style:
              const TextStyle(color: Colors.white70, fontSize: 11)),
    ]);
  }

  // ── Card đơn hàng ─────────────────────────────────────────────────
  Widget _buildOrderCard(OrderModel order) {
    final isVerified = _verified[order.maDonHang] ?? false;
    final isLoading = _pinLoading[order.maDonHang] ?? false;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isVerified ? Colors.green.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isVerified
              ? Colors.green.shade400
              : Colors.grey.shade100,
          width: isVerified ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // ── Header: tên khách + trạng thái ──────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(children: [
                  CircleAvatar(
                    backgroundColor: isVerified
                        ? Colors.green.shade100
                        : AppColors.primary.withOpacity(0.1),
                    radius: 22,
                    child: Text(
                      order.tenKhachHang.isNotEmpty
                          ? order.tenKhachHang[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isVerified
                            ? Colors.green.shade700
                            : AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(order.tenKhachHang,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                      Text(
                        '📞 ${order.soDienThoaiKhach}',
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 12),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '📍 ${order.diaChiChiTiet.isNotEmpty ? order.diaChiChiTiet : "Địa chỉ cá nhân"}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                ]),
              ),
              if (isVerified) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.green.shade600,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(children: [
                    Icon(Icons.check, size: 14, color: Colors.white),
                    SizedBox(width: 4),
                    Text('Đã giao',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ]),
                ),
              ],
            ],
          ),
          const Divider(height: 16),

          // ── Chi tiết món & Thời gian đặt ──────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text('Quán: ${order.tenQuan}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Text('🕒 Đặt lúc: ${order.thoiGianDatHienThi}',
                  style: const TextStyle(fontSize: 11, color: Colors.black87, fontWeight: FontWeight.w500)),
            ],
          ),
          const SizedBox(height: 6),
          ...order.danhSachMonAn.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(right: 8, top: 1),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(
                    child: Text(item.tenMon,
                        style: const TextStyle(
                            fontWeight: FontWeight.w500, fontSize: 14)),
                  ),
                  Text('x${item.soLuong}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(width: 12),
                  Text(
                    '${_currency.format(item.thanhTien)}đ',
                    style: TextStyle(
                        fontSize: 12, color: Colors.grey.shade600),
                  ),
                ]),
              )),

          // Ghi chú món
          ...order.danhSachMonAn
              .where((i) =>
                  i.ghiChuMon != null && i.ghiChuMon!.isNotEmpty)
              .map((i) => Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(children: [
                      const Icon(Icons.notes, size: 13,
                          color: Colors.orange),
                      const SizedBox(width: 6),
                      Text(
                        '${i.tenMon}: "${i.ghiChuMon}"',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.deepOrange),
                      ),
                    ]),
                  )),

          // ── Phần xác nhận (chỉ hiện nếu chưa giao) ──────────
          if (!isVerified) ...[
            const Divider(height: 20),
            Row(children: [
              // PIN input
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _pinControllers[order.maDonHang],
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 8),
                  decoration: InputDecoration(
                    hintText: '••••',
                    hintStyle: TextStyle(
                        color: Colors.grey.shade300,
                        letterSpacing: 8,
                        fontSize: 20),
                    prefixIcon: const Icon(Icons.lock_outline, size: 20),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: AppColors.primary, width: 2),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Nút xác nhận PIN
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: isLoading
                        ? null
                        : () => _xacNhanPin(order),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Text('Nhập PIN',
                            style: TextStyle(
                                fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            // Nút quét QR
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                onPressed: () => _quetMaQR(order),
                icon: const Icon(Icons.qr_code_scanner,
                    color: AppColors.primary, size: 20),
                label: const Text('📲 Quét mã QR của khách',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ] else ...[
            // Khi đã giao xong
            const SizedBox(height: 10),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(children: [
                Icon(Icons.verified, color: Colors.green, size: 18),
                SizedBox(width: 8),
                Text(
                  'Đã xác nhận giao hàng thành công!',
                  style: TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 13),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  void dispose() {
    for (var c in _pinControllers.values) {
      c.dispose();
    }
    super.dispose();
  }
}
