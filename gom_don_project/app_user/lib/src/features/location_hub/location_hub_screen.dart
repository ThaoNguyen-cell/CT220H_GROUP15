import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared/models/hub_model.dart';
import 'location_hub_controller.dart';
import '../../core/app_colors.dart';
import '../../core/app_routes.dart';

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

  // ── 🔥 GIẢ LẬP KÍCH HOẠT 9H30 NỚI BÁN KÍNH 1000M TRÊN BẢN ĐỒ ──
  bool _isSimulating9h30 = false;

  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _khoiDong());
  }

  @override
  void dispose() {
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
    setState(() => _selectedHub = hub);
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

  /// Bật/Tắt Giả Lập Mở Rộng Bán Kính 9h30 (500m ➔ 1000m)
  void _toogleGiaLap9h30() {
    setState(() {
      _isSimulating9h30 = !_isSimulating9h30;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isSimulating9h30
              ? '🔥 Đã kích hoạt Giả lập 9h30: Mở rộng bán kính 1000m (Hiển thị các Hub Giao Nhau!)'
              : '⏰ Trở về chế độ Trước 9h30: Bán kính mặc định 500m (Các Hub Độc Lập)',
        ),
        backgroundColor: _isSimulating9h30 ? Colors.deepOrange : AppColors.primary,
        duration: const Duration(seconds: 3),
      ),
    );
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
    await _controller.luuHubDaChon(_selectedHub!.maHub);
    if (mounted) {
      Navigator.pushReplacementNamed(context, AppRoutes.home);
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
      padding: const EdgeInsets.fromLTRB(20, 56, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ScaleTransition(
            scale: _pulseAnim,
            child: const Icon(Icons.my_location, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Chọn điểm nhận hàng',
              style: TextStyle(
                  color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            onPressed: () => _loadNearbyHubs(useGps: true),
            icon: const Icon(Icons.refresh, color: Colors.white),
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
    final currentRadiusMeters = _isSimulating9h30 ? 1000.0 : 500.0;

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
                  setState(() {
                    _userLat = latLng.latitude;
                    _userLng = latLng.longitude;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('📍 Đã cập nhật Vị trí của bạn đến điểm vừa chọn trên bản đồ!'),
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
                      color: _isSimulating9h30
                          ? Colors.deepOrange.withValues(alpha: 0.22)
                          : isSelected
                              ? AppColors.primary.withValues(alpha: 0.22)
                              : Colors.orange.withValues(alpha: 0.10),
                      borderColor: _isSimulating9h30
                          ? Colors.deepOrange
                          : isSelected
                              ? AppColors.primary
                              : Colors.orange.shade400,
                      borderStrokeWidth: _isSimulating9h30 ? 2.8 : (isSelected ? 2.5 : 1.5),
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

            // 🔥 BADGE ĐỘNG TRÊN BẢN ĐỒ — CHẠM ĐỂ THỬ NỚI BÁN KÍNH 500M ➔ 1000M LÚC 9H30
            Positioned(
              top: 10,
              left: 10,
              child: GestureDetector(
                onTap: _toogleGiaLap9h30,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: _isSimulating9h30 ? Colors.deepOrange.shade600 : Colors.white.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _isSimulating9h30 ? Colors.white : Colors.orange.shade400,
                      width: 1.5,
                    ),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isSimulating9h30 ? Icons.bolt : Icons.access_time_filled,
                        size: 14,
                        color: _isSimulating9h30 ? Colors.white : AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _isSimulating9h30
                            ? '🔥 Sau 9h30: Bán kính 1000m (Gộp Hub) ⚡'
                            : '⏰ Trước 9h30: Bán kính 500m (Chạm để xem Nới 1000m ⚡)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _isSimulating9h30 ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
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
            Row(children: [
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
              const SizedBox(width: 10),
              const Icon(Icons.radar, size: 13, color: AppColors.textHint),
              const SizedBox(width: 3),
              Text('Bán kính ${_isSimulating9h30 ? 1000 : hub.banKinhMacDinh}m',
                style: TextStyle(
                  fontSize: 11,
                  color: _isSimulating9h30 ? Colors.deepOrange : AppColors.textHint,
                  fontWeight: _isSimulating9h30 ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ]),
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
    return Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: double.infinity, height: 54,
        child: ElevatedButton(
          onPressed: _selectedHub != null ? _xacNhanHub : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppColors.textHint,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Text(
            _selectedHub != null
                ? '✅ Xác nhận: ${_selectedHub!.tenHub}'
                : 'Chưa chọn Hub — Vui lòng chọn',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
