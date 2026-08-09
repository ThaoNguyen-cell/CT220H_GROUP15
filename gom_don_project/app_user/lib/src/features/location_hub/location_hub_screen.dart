import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared/models/hub_model.dart';
import 'package:shared/services/time_helper.dart';
import 'location_hub_controller.dart';
import '../../core/app_colors.dart';
import '../../core/app_routes.dart';
import '../../core/utils/address_helper.dart';

/// Màn hình Định vị & Chọn Hub (OpenStreetMap + Quản lý Zoom & Định vị + Giả lập 9h30 Nới bán kính)
class LocationHubScreen extends StatefulWidget {
  const LocationHubScreen({super.key});

  @override
  State<LocationHubScreen> createState() => _LocationHubScreenState();
}

class _LocationHubScreenState extends State<LocationHubScreen>
    with SingleTickerProviderStateMixin {
  final _controller = LocationHubController();
  final _mapController = MapController();

  List<HubModel> _nearbyHubs = [];
  HubModel? _selectedHub;
  bool _isLoading = true;
  bool _checkingCache = true;
  LocationStatus _locationStatus = LocationStatus.success;
  bool _isInRadius = true;

  double? _userLat;
  double? _userLng;

  double _currentZoom = 14.5;

  final _diaChiChiTietCtrl = TextEditingController();

  // ── 🔥 GIẢ LẬP KÍCH HOẠT 9H30 NỚI BÁN KÍNH 1000M TRÊN BẢN ĐỒ ──
  // Bán kính 1000m chỉ kích hoạt từ 09:30 AM đến trước 10:00 AM.
  // Sau 10:00 AM (hoặc trước 09:30 AM), bán kính tự động trả về 500m cho chu kỳ mới.
  bool get _isAfter9h30 {
    final virtualNow = TimeHelper.now;
    final hour = virtualNow.hour;
    final minute = virtualNow.minute;
    if (hour == 9 && minute >= 30) return true;
    return false;
  }

  void _onTimeChanged() {
    if (mounted) setState(() {});
  }

  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    TimeHelper.timeNotifier.addListener(_onTimeChanged);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    _loadSavedAddress();
    WidgetsBinding.instance.addPostFrameCallback((_) => _khoiDong());
  }

  Future<void> _loadSavedAddress() async {
    final saved = await LocationHubController.layDiaChiChiTietDaLuu();
    if (saved != null && saved.isNotEmpty) {
      setState(() {
        _diaChiChiTietCtrl.text = saved;
      });
    }
  }

  @override
  void dispose() {
    TimeHelper.timeNotifier.removeListener(_onTimeChanged);
    _diaChiChiTietCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  /// Khởi động: xóa cache + hỏi quyền vị trí
  Future<void> _khoiDong() async {
    if (!mounted) return;
    await _controller.xoaHubDaLuu();
    setState(() => _checkingCache = false);

    final wantLocation = await _hienDialogViTri();
    _loadNearbyHubs(useGps: wantLocation);
  }

  /// Dialog hỏi người dùng chia sẻ vị trí
  Future<bool> _hienDialogViTri() async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.location_on, color: AppColors.primary, size: 36),
            ),
            const SizedBox(height: 16),
            const Text(
              'GomĐơn muốn truy cập vị trí của bạn',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 10),
            const Text(
              'Ứng dụng sẽ dùng vị trí GPS để tìm điểm nhận hàng (Hub) gần bạn nhất trong bán kính 500m.\n\nBạn có đồng ý không?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 4),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Không, cảm ơn', style: TextStyle(color: AppColors.textHint)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Cho phép'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _loadNearbyHubs({bool useGps = true}) async {
    setState(() {
      _isLoading = true;
      _locationStatus = LocationStatus.success;
    });

    final result = await _controller.layHubGanNhat(useGps: useGps);

    if (!mounted) return;

    final gotRealGps = result.status == LocationStatus.success;
    final hasNearbyInRadius = gotRealGps && result.hubs.length <= 3;

    setState(() {
      _nearbyHubs = result.hubs;
      _locationStatus = result.status;
      _isLoading = false;
      _isInRadius = hasNearbyInRadius;
      _userLat = result.userLat;
      _userLng = result.userLng;
      if (_selectedHub == null && _nearbyHubs.isNotEmpty) {
        _selectedHub = _nearbyHubs.first;
        if (_diaChiChiTietCtrl.text.isEmpty) {
          _diaChiChiTietCtrl.text = AddressHelper.reverseGeocode(_selectedHub!.viDo, _selectedHub!.kinhDo);
        }
      }
    });

    if (_userLat != null && _userLng != null) {
      try {
        _mapController.move(LatLng(_userLat!, _userLng!), 14.5);
      } catch (_) {}
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🎯 Đã cập nhật GPS mới: ${_userLat!.toStringAsFixed(4)}, ${_userLng!.toStringAsFixed(4)}'),
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.primary,
        ),
      );
    } else if (_selectedHub != null) {
      try {
        _mapController.move(LatLng(_selectedHub!.viDo, _selectedHub!.kinhDo), 14.5);
      } catch (_) {}
    }
  }

  /// Bay camera tới vị trí của User
  void _bayDenViTriCuaToi() {
    if (_userLat != null && _userLng != null) {
      try {
        _mapController.move(LatLng(_userLat!, _userLng!), 16.0);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎯 Đã căn giữa bản đồ về Vị Trí Của Bạn!'),
            duration: Duration(seconds: 2),
          ),
        );
      } catch (_) {}
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Chưa xác định được GPS vị trí của bạn'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _chonHub(HubModel hub) {
    final suggestedAddr = AddressHelper.reverseGeocode(hub.viDo, hub.kinhDo);
    setState(() {
      _selectedHub = hub;
      _diaChiChiTietCtrl.text = suggestedAddr;
    });
    try {
      _mapController.move(LatLng(hub.viDo, hub.kinhDo), 15.5);
    } catch (_) {}
  }

  void _zoomIn() {
    setState(() => _currentZoom = (_currentZoom + 1).clamp(3.0, 18.0));
    try {
      _mapController.move(_mapController.camera.center, _currentZoom);
    } catch (_) {}
  }

  void _zoomOut() {
    setState(() => _currentZoom = (_currentZoom - 1).clamp(3.0, 18.0));
    try {
      _mapController.move(_mapController.camera.center, _currentZoom);
    } catch (_) {}
  }

  /// Mở bản đồ TOÀN MÀN HÌNH (Fullscreen Map View)
  void _moBanDoToanManHinh() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.88,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              width: 40, height: 5,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.map, color: AppColors.primary),
                  const SizedBox(width: 8),
                  const Text(
                    'Bản đồ Chi tiết Cụm Gom & Vị trí',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _buildMapViewWidget(height: double.infinity, showFullscreenBtn: false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _xacNhanHub() async {
    if (_selectedHub == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ Vui lòng chọn một Hub gần bạn!')),
      );
      return;
    }
    if (_diaChiChiTietCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Vui lòng gõ địa chỉ giao hàng cụ thể (Tòa nhà, số nhà...) trước khi tiếp tục!'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    await _controller.luuHubDaChon(_selectedHub!.maHub);
    await LocationHubController.luuDiaChiChiTiet(
      _diaChiChiTietCtrl.text.trim(),
      lat: _userLat,
      lng: _userLng,
    );

    if (mounted) {
      Navigator.pushReplacementNamed(context, AppRoutes.home);
    }
  }

  Future<void> _handleBoQua() async {
    final defaultHub = _selectedHub ?? (_nearbyHubs.isNotEmpty ? _nearbyHubs.first : null);
    final hubId = defaultHub?.maHub ?? 'HUB001';
    final address = _diaChiChiTietCtrl.text.trim().isNotEmpty
        ? _diaChiChiTietCtrl.text.trim()
        : (defaultHub != null
            ? AddressHelper.reverseGeocode(defaultHub.viDo, defaultHub.kinhDo)
            : '166 Trần Hưng Đạo, P. An Cư, Q. Ninh Kiều, Cần Thơ');

    await _controller.luuHubDaChon(hubId);
    await LocationHubController.luuDiaChiChiTiet(
      address,
      lat: _userLat ?? 10.0290,
      lng: _userLng ?? 105.7720,
    );

    if (mounted) {
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      } else {
        Navigator.pushReplacementNamed(context, AppRoutes.home);
      }
    }
  }

  Future<void> _moiCaiDat() async {
    await Geolocator.openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingCache) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: _isLoading ? _buildLoadingState() : _buildContent(),
          ),
          _buildConfirmButton(),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────
  // HEADER
  // ────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 52, 16, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ScaleTransition(
            scale: _pulseAnim,
            child: const Icon(Icons.my_location, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Chọn điểm nhận hàng',
              style: TextStyle(
                  color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton.icon(
            onPressed: _handleBoQua,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.22),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              side: const BorderSide(color: Colors.white38),
            ),
            icon: const Icon(Icons.skip_next_rounded, size: 16),
            label: const Text('Bỏ qua', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: () => _loadNearbyHubs(useGps: true),
            icon: const Icon(Icons.refresh, color: Colors.white, size: 22),
            tooltip: 'Quét lại vị trí GPS',
          ),
        ]),
        const SizedBox(height: 10),
        _buildStatusChip(),
      ]),
    );
  }

  Widget _buildStatusChip() {
    String label;
    Color color;
    IconData icon;

    switch (_locationStatus) {
      case LocationStatus.success:
        if (_isInRadius) {
          label = '📍 GPS đã xác định — Hiện Hub gần bạn';
          color = Colors.green.shade300;
          icon = Icons.gps_fixed;
        } else {
          label = '📍 GPS hoạt động — Chọn Hub gần bạn trên bản đồ';
          color = Colors.orange.shade300;
          icon = Icons.gps_not_fixed;
        }
        break;
      case LocationStatus.permissionDenied:
        label = '⚠️ Quyền GPS bị từ chối — Chọn Hub thủ công';
        color = Colors.orange.shade300;
        icon = Icons.location_off;
        break;
      case LocationStatus.serviceDisabled:
        label = '⚠️ GPS đang tắt — Vui lòng bật GPS';
        color = Colors.red.shade300;
        icon = Icons.location_disabled;
        break;
      case LocationStatus.error:
        label = '⚠️ Lỗi định vị — Chọn Hub thủ công';
        color = Colors.orange.shade300;
        icon = Icons.wifi_tethering_error;
        break;
    }

    if (_isLoading) {
      return const Row(children: [
        SizedBox(
          width: 14, height: 14,
          child: CircularProgressIndicator(
            color: Colors.white70, strokeWidth: 2,
          ),
        ),
        SizedBox(width: 8),
        Text('🔍 Đang quét vị trí GPS...',
            style: TextStyle(color: Colors.white70, fontSize: 13)),
      ]);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label,
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w500)),
        ),
      ]),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        ScaleTransition(
          scale: _pulseAnim,
          child: Container(
            width: 80, height: 80,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.gps_fixed, color: AppColors.primary, size: 40),
          ),
        ),
        const SizedBox(height: 20),
        const Text('Đang lấy vị trí GPS...',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        const Text('Vui lòng đảm bảo GPS đang bật',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 24),
        const CircularProgressIndicator(color: AppColors.primary, strokeWidth: 3),
      ]),
    );
  }

  Widget _buildContent() {
    switch (_locationStatus) {
      case LocationStatus.serviceDisabled:
        return _buildServiceDisabledState();
      case LocationStatus.permissionDenied:
        return _buildPermissionDeniedState();
      case LocationStatus.error:
        return _buildErrorState();
      case LocationStatus.success:
        return _buildHubList();
    }
  }

  Widget _buildHubList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildMapViewWidget(height: 260),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(children: [
            Icon(
              _isInRadius ? Icons.near_me : Icons.list_alt,
              size: 16,
              color: AppColors.primary,
            ),
            const SizedBox(width: 6),
            Text(
              _isInRadius
                  ? '${_nearbyHubs.length} Hub gần bạn'
                  : 'Tất cả Hub — Chọn Hub gần nhất với bạn',
              style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13),
            ),
          ]),
        ),

        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            itemCount: _nearbyHubs.length,
            itemBuilder: (_, i) => _buildHubCard(_nearbyHubs[i], i),
          ),
        ),
      ],
    );
  }

  /// Bản đồ OpenStreetMap hiển thị Bán kính Động (500m ➔ 1000m) kèm Toggle Giả lập 9h30
  Widget _buildMapViewWidget({double height = 260, bool showFullscreenBtn = true}) {
    final centerLat = _userLat ?? _selectedHub?.viDo ?? (_nearbyHubs.isNotEmpty ? _nearbyHubs.first.viDo : 10.0341);
    final centerLng = _userLng ?? _selectedHub?.kinhDo ?? (_nearbyHubs.isNotEmpty ? _nearbyHubs.first.kinhDo : 105.7469);

    // ── BÁN KÍNH ĐỘNG TÍNH THEO THỜI GIAN HOẶC GIẢ LẬP ──
    final isExpandedRadius = _isAfter9h30;
    final currentRadiusMeters = isExpandedRadius ? 1000.0 : 500.0;

    return Container(
      height: height == double.infinity ? null : height,
      margin: height == double.infinity ? EdgeInsets.zero : const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: LatLng(centerLat, centerLng),
                initialZoom: _currentZoom,
                maxZoom: 18.0,
                minZoom: 3.0,
                onPositionChanged: (pos, hasGesture) {
                  if (hasGesture) {
                    _currentZoom = pos.zoom;
                  }
                },
                onLongPress: (tapPos, latLng) {
                  final reverseAddr = AddressHelper.reverseGeocode(latLng.latitude, latLng.longitude);
                  setState(() {
                    _userLat = latLng.latitude;
                    _userLng = latLng.longitude;
                    _diaChiChiTietCtrl.text = reverseAddr;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('📍 Đã cập nhật Vị trí & Địa chỉ: $reverseAddr'),
                      backgroundColor: Colors.blue.shade700,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gomdon.app_user',
                ),
                // Vòng tròn bán kính Hub (CircleLayer ĐỘNG)
                CircleLayer(
                  circles: _nearbyHubs.map((hub) {
                    final isSelected = _selectedHub?.maHub == hub.maHub;
                    return CircleMarker(
                      point: LatLng(hub.viDo, hub.kinhDo),
                      radius: currentRadiusMeters,
                      useRadiusInMeter: true,
                      color: isExpandedRadius
                          ? Colors.deepOrange.withValues(alpha: 0.22)
                          : isSelected
                              ? AppColors.primary.withValues(alpha: 0.22)
                              : Colors.orange.withValues(alpha: 0.10),
                      borderColor: isExpandedRadius
                          ? Colors.deepOrange
                          : isSelected
                              ? AppColors.primary
                              : Colors.orange.shade400,
                      borderStrokeWidth: isExpandedRadius ? 2.8 : (isSelected ? 2.5 : 1.5),
                    );
                  }).toList(),
                ),
                // Markers layer
                MarkerLayer(
                  markers: [
                    // MARKER NỔI BẬT CỦA USER
                    if (_userLat != null && _userLng != null)
                      Marker(
                        point: LatLng(_userLat!, _userLng!),
                        width: 140,
                        height: 62,
                        alignment: Alignment.topCenter,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade700,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white, width: 1.5),
                                boxShadow: const [
                                  BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2)),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.my_location, size: 11, color: Colors.white),
                                  SizedBox(width: 4),
                                  Text(
                                    '📍 Vị trí của bạn',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            ScaleTransition(
                              scale: _pulseAnim,
                              child: Container(
                                width: 22, height: 22,
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade600,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black45, blurRadius: 6),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    // Markers các Hub
                    ..._nearbyHubs.map((hub) {
                      final isSelected = _selectedHub?.maHub == hub.maHub;
                      return Marker(
                        point: LatLng(hub.viDo, hub.kinhDo),
                        width: isSelected ? 130 : 90,
                        height: 52,
                        alignment: Alignment.topCenter,
                        child: GestureDetector(
                          onTap: () => _chonHub(hub),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isSelected ? AppColors.primary : Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected ? Colors.white : AppColors.primary,
                                    width: 1.5,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                                  ],
                                ),
                                child: Text(
                                  hub.tenHub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? Colors.white : AppColors.primary,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.location_on,
                                color: isSelected ? AppColors.primary : Colors.redAccent,
                                size: isSelected ? 26 : 22,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),


            // Nút PHÓNG TO MỞ RỘNG toàn màn hình
            if (showFullscreenBtn)
              Positioned(
                top: 10,
                right: 10,
                child: GestureDetector(
                  onTap: _moBanDoToanManHinh,
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                    ),
                    child: const Icon(Icons.fullscreen, color: AppColors.textPrimary, size: 20),
                  ),
                ),
              ),

            // Bộ nút Định vị + Zoom In/Out
            Positioned(
              bottom: 12,
              right: 12,
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _zoomIn,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
                        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)],
                      ),
                      child: const Icon(Icons.add, size: 18, color: AppColors.textPrimary),
                    ),
                  ),
                  const Divider(height: 1, thickness: 1),
                  GestureDetector(
                    onTap: _zoomOut,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
                        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)],
                      ),
                      child: const Icon(Icons.remove, size: 18, color: AppColors.textPrimary),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FloatingActionButton.small(
                    heroTag: height == double.infinity ? 'fab_fullscreen' : 'fab_map',
                    onPressed: _bayDenViTriCuaToi,
                    backgroundColor: Colors.blue.shade600,
                    foregroundColor: Colors.white,
                    tooltip: 'Đến vị trí của tôi',
                    child: const Icon(Icons.my_location, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHubCard(HubModel hub, int index) {
    final isSelected = _selectedHub?.maHub == hub.maHub;
    final distM = _controller.tinhKhoangCachDenHub(hub);
    final distText = distM == null
        ? 'Không xác định'
        : distM >= 1000
            ? '${(distM / 1000).toStringAsFixed(1)} km'
            : '${distM.round()} m';

    return GestureDetector(
      onTap: () => _chonHub(hub),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.cardBg : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.transparent,
            width: 2,
          ),
          boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10, offset: const Offset(0, 3),
          )],
        ),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isSelected ? AppColors.primary : AppColors.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.business,
                color: isSelected ? Colors.white : AppColors.textSecondary),
          ),
          const SizedBox(width: 14),

          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hub.tenHub, style: TextStyle(
              fontWeight: FontWeight.bold, fontSize: 15,
              color: isSelected ? AppColors.primary : AppColors.textPrimary,
            )),
            const SizedBox(height: 4),
            Text(hub.diaChi.isNotEmpty ? hub.diaChi : 'Chưa cập nhật địa chỉ', style: const TextStyle(
                color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.straighten, size: 13, color: AppColors.accent),
                    const SizedBox(width: 4),
                    Text(
                      distM != null ? 'Cách bạn $distText' : distText,
                      style: TextStyle(
                        fontSize: 12,
                        color: distM == null ? AppColors.textHint : AppColors.accent,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.radar, size: 13, color: AppColors.textHint),
                    const SizedBox(width: 3),
                    Text(
                      'Bán kính ${_isAfter9h30 ? 1000 : hub.banKinhMacDinh}m',
                      style: TextStyle(
                        fontSize: 11,
                        color: _isAfter9h30 ? Colors.deepOrange : AppColors.textHint,
                        fontWeight: _isAfter9h30 ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ])),

          if (isSelected)
            const Icon(Icons.check_circle, color: AppColors.primary, size: 28),
        ]),
      ),
    );
  }

  Widget _buildPermissionDeniedState() {
    return _buildFallbackWithMessage(
      icon: Icons.location_off,
      iconColor: Colors.orange,
      title: 'Quyền GPS bị từ chối',
      subtitle: 'Bạn chưa cho phép truy cập vị trí.\nVui lòng cấp quyền để hệ thống tự động tìm Hub gần nhất.',
      actionLabel: '⚙️ Mở Cài Đặt',
      onAction: _moiCaiDat,
      showHubList: true,
    );
  }

  Widget _buildServiceDisabledState() {
    return _buildFallbackWithMessage(
      icon: Icons.location_disabled,
      iconColor: Colors.red,
      title: 'GPS đang tắt',
      subtitle: 'Vui lòng bật GPS (Vị trí) trên thiết bị\nrồi thử lại để hệ thống tìm Hub gần nhất.',
      actionLabel: '📡 Bật GPS',
      onAction: () async {
        await Geolocator.openLocationSettings();
        _loadNearbyHubs();
      },
      showHubList: true,
    );
  }

  Widget _buildErrorState() {
    return _buildFallbackWithMessage(
      icon: Icons.wifi_tethering_error,
      iconColor: AppColors.error,
      title: 'Không thể lấy vị trí',
      subtitle: 'Có lỗi xảy ra khi đọc GPS.\nBạn có thể chọn Hub thủ công bên dưới.',
      actionLabel: '🔄 Thử lại',
      onAction: _loadNearbyHubs,
      showHubList: true,
    );
  }

  Widget _buildFallbackWithMessage({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
    bool showHubList = false,
  }) {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: iconColor.withValues(alpha: 0.3)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: iconColor, size: 32),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(
                  color: iconColor, fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 4),
              Text(subtitle,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12, height: 1.5)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.open_in_new, size: 14),
                label: Text(actionLabel, style: const TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: iconColor,
                  side: BorderSide(color: iconColor),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ])),
          ]),
        ),

        if (showHubList && _nearbyHubs.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text('Chọn Hub thủ công',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textHint.withValues(alpha: 0.8))),
              ),
              const Expanded(child: Divider()),
            ]),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              itemCount: _nearbyHubs.length,
              itemBuilder: (_, i) => _buildHubCard(_nearbyHubs[i], i),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildConfirmButton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('📍 Địa chỉ nhận hàng cụ thể (Bắt buộc):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primaryDark)),
              GestureDetector(
                onTap: () async {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('🎯 Đang quét vị trí GPS hiện tại của bạn...')),
                  );
                  try {
                    final pos = await Geolocator.getCurrentPosition(
                      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
                    );
                    final gpsAddr = await AddressHelper.reverseGeocodeAsync(pos.latitude, pos.longitude);
                    setState(() {
                      _userLat = pos.latitude;
                      _userLng = pos.longitude;
                      _diaChiChiTietCtrl.text = gpsAddr;
                    });
                    try {
                      _mapController.move(LatLng(pos.latitude, pos.longitude), 16.0);
                    } catch (_) {}
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('🎯 Đã định vị vị trí thực tế: $gpsAddr'), backgroundColor: AppColors.primary),
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('⚠️ Lỗi GPS: $e'), backgroundColor: AppColors.warning),
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.my_location, size: 12, color: AppColors.primary),
                      SizedBox(width: 4),
                      Text('🎯 Định vị GPS', style: TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _diaChiChiTietCtrl,
            decoration: InputDecoration(
              hintText: 'Gõ tên đường, hẻm, số nhà, tòa nhà (Google Maps)...',
              prefixIcon: const Icon(Icons.edit_location_alt_rounded, color: AppColors.primary, size: 20),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: _diaChiChiTietCtrl.text.trim().isEmpty
                    ? const BorderSide(color: AppColors.error, width: 1.5)
                    : BorderSide.none,
              ),
            ),
            style: const TextStyle(fontSize: 13),
            onChanged: (_) => setState(() {}),
          ),

          // Gợi ý địa chỉ chuẩn Google Maps khi gõ
          if (_diaChiChiTietCtrl.text.isNotEmpty && AddressHelper.searchAddress(_diaChiChiTietCtrl.text).isNotEmpty) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 140),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6),
                  ],
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: AddressHelper.searchAddress(_diaChiChiTietCtrl.text).map((item) {
                    final addr = item['address'] as String;
                    final lat = item['lat'] as double;
                    final lng = item['lng'] as double;
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.location_on_outlined, size: 18, color: AppColors.primary),
                      title: Text(addr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                      onTap: () {
                        setState(() {
                          _diaChiChiTietCtrl.text = addr;
                          _userLat = lat;
                          _userLng = lng;
                        });
                        try {
                          _mapController.move(LatLng(lat, lng), 16.0);
                        } catch (_) {}
                      },
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
          if (_diaChiChiTietCtrl.text.trim().isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4, left: 4),
              child: Text('⚠️ Bắt buộc nhập địa chỉ nhận hàng cụ thể để hoàn tất!',
                  style: TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.bold)),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _handleBoQua,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    side: const BorderSide(color: AppColors.textHint),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  icon: const Icon(Icons.skip_next, size: 18),
                  label: const Text('Bỏ qua', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: (_selectedHub != null && _diaChiChiTietCtrl.text.trim().isNotEmpty) ? _xacNhanHub : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.textHint,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      _selectedHub != null
                          ? '✅ Chọn ${_selectedHub!.tenHub}'
                          : 'Chưa chọn Hub',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
