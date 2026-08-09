import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared/shared.dart';
import 'package:shared/theme/app_colors.dart';
import 'firebase_options.dart';
import 'features/hub_management/hub_management_screen.dart';
import 'features/financial_reconciliation/reconciliation_screen.dart';
import 'features/auth/admin_login_screen.dart';
import 'features/merchant_management/merchant_management_screen.dart';
import 'features/driver_management/driver_management_screen.dart';
import 'features/mock_data_seeder.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseCoreService.initialize(
      options: DefaultFirebaseOptions.currentPlatform);
  TimeHelper.initFirestoreSync();
  runApp(const GomDonAdminApp());
}

class GomDonAdminApp extends StatelessWidget {
  const GomDonAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GomĐơn - Quản trị',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.roleAdmin,
          brightness: Brightness.light,
          surface: AppColors.background,
        ),
        scaffoldBackgroundColor: AppColors.background,
        useMaterial3: true,
      ),
      initialRoute: '/login',
      routes: {
        '/login': (context) => const AdminLoginScreen(),
        '/home':  (context) => const AdminHomeScreen(),
        '/hub-management': (context) => const HubManagementScreen(),
        '/reconciliation': (context) => const ReconciliationScreen(),
        '/merchant-management': (context) => const MerchantManagementScreen(),
        '/driver-management': (context) => const DriverManagementScreen(),
      },
      builder: (context, child) {
        return DevTimeBar(child: child ?? const SizedBox());
      },
    );
  }
}

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _fadeAnim =
        CurvedAnimation(parent: _animController, curve: Curves.easeIn);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  bool _isSeedingData = false;

  // ── Nạp dữ liệu thực tế lên Cloud Firestore ──────────────
  Future<void> _seedCloudFirestoreData() async {
    setState(() => _isSeedingData = true);
    try {
      await MockDataSeeder.seedAllData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔥 ĐÃ NẠP TẤT CẢ DOCUMENTS THẬT LÊN CLOUD FIRESTORE THÀNH CÔNG!\n'
              '→ Quán ăn, Tài xế, Hubs, Rooms, Ví đã có dữ liệu real-time trên Cloud.'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Lỗi nạp Firestore: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSeedingData = false);
    }
  }

  // ── Đăng xuất ───────────────────────────────────────────
  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: CustomScrollView(
          slivers: [
            // ── App Bar ───────────────────────────────────────────
            SliverAppBar(
              expandedHeight: 200,
              floating: false,
              pinned: true,
              backgroundColor: AppColors.roleAdmin,
              foregroundColor: Colors.white,
              actions: [
                IconButton(
                  icon: const Icon(Icons.logout_rounded),
                  tooltip: 'Đăng xuất',
                  onPressed: _signOut,
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                title: const Text('GomĐơn Admin',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 18)),
                background: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.roleAdminDark,
                        AppColors.roleAdmin,
                      ],
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 30),
                        Container(
                          width: 70, height: 70,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_rounded,
                            size: 40, color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Bảng Điều Khiển Quản Trị',
                          style: TextStyle(
                              color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // ── Nội dung ─────────────────────────────────────────
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // Firebase status
                  _buildStatusBanner(),
                  const SizedBox(height: 12),

                  // Nạp dữ liệu Cloud Firestore Button Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.roleAdmin.withValues(alpha: 0.3)),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.roleAdmin.withValues(alpha: 0.08),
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
                            Icon(Icons.cloud_upload_rounded, color: AppColors.roleAdmin, size: 22),
                            SizedBox(width: 8),
                            Text(
                              'Khởi Tạo Documents Lên Cloud Firestore',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.roleAdmin),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Đẩy toàn bộ dữ liệu chuẩn (6 Quán ăn, 4 Tài xế, 4 Hubs, 3 Phòng gom, 3 Lệnh ví) trực tiếp lên Cloud Firestore để các màn hình real-time hiển thị đầy đủ ngay lập tức.',
                          style: TextStyle(fontSize: 12, color: Colors.black87),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: ElevatedButton.icon(
                            onPressed: _isSeedingData ? null : _seedCloudFirestoreData,
                            icon: _isSeedingData
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : const Icon(Icons.bolt_rounded, size: 18),
                            label: Text(
                              _isSeedingData ? 'ĐANG NẠP LÊN FIRESTORE...' : '🔥 NẠP DỮ LIỆU THẬT LÊN FIRESTORE CLOUD',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.roleAdmin,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Section: Chức năng chính
                  const Text('⚙️ Chức năng quản lý',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.textDark)),
                  const SizedBox(height: 12),

                  _buildFeatureCard(
                    context,
                    icon: Icons.location_city_rounded,
                    title: '🗺️ Quản lý Hub cố định',
                    description:
                        'Thêm / Xóa / Bật-Tắt cụm điểm giao hàng (Hub). '
                        'Mỗi Hub là tòa nhà nơi khách tập trung nhận đồ.',
                    color: AppColors.roleAdmin,
                    onTap: () =>
                        Navigator.pushNamed(context, '/hub-management'),
                    badge: 'Firestore',
                  ),
                  const SizedBox(height: 12),

                  _buildFeatureCard(
                    context,
                    icon: Icons.bar_chart_rounded,
                    title: '📊 Đối soát Tài chính',
                    description:
                        'Xem lịch sử toàn bộ đơn hàng, lọc theo ngày, '
                        'xuất báo cáo Excel (2 sheet: đơn hàng + tổng kết quán).',
                    color: AppColors.success,
                    onTap: () =>
                        Navigator.pushNamed(context, '/reconciliation'),
                    badge: 'Excel',
                  ),
                  const SizedBox(height: 12),

                  _buildFeatureCard(
                    context,
                    icon: Icons.storefront_rounded,
                    title: '🏪 Quản lý Duyệt Quán ăn & Thực đơn',
                    description:
                        'Duyệt Quán ăn mới đăng ký mở bán, xem thực đơn '
                        'và tạm khóa Quán ăn vi phạm chất lượng.',
                    color: Colors.orange.shade800,
                    onTap: () =>
                        Navigator.pushNamed(context, '/merchant-management'),
                    badge: 'Quán ăn',
                  ),
                  const SizedBox(height: 12),

                  _buildFeatureCard(
                    context,
                    icon: Icons.two_wheeler_rounded,
                    title: '🚗 Quản lý & Phê duyệt Tài xế',
                    description:
                        'Duyệt hồ sơ Tài xế mới, xem trạng thái Tài xế đang rảnh '
                        'hoặc đang đi giao chuyến real-time.',
                    color: Colors.blue.shade700,
                    onTap: () =>
                        Navigator.pushNamed(context, '/driver-management'),
                    badge: 'Tài xế',
                  ),

                  const SizedBox(height: 24),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBanner() {
    final isFirebase = FirebaseCoreService.isInitialized;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isFirebase ? Colors.green.shade50 : Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFirebase
              ? Colors.green.shade200
              : Colors.orange.shade200,
        ),
      ),
      child: Row(children: [
        Icon(
          isFirebase ? Icons.cloud_done : Icons.cloud_off,
          color: isFirebase ? AppColors.success : Colors.orange,
          size: 22,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isFirebase
                    ? '🟢 Kết nối Firebase thành công'
                    : '🟡 Chưa kết nối Firebase (Chế độ Mock)',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isFirebase
                        ? Colors.green.shade700
                        : Colors.orange.shade700),
              ),
              Text(
                isFirebase
                    ? 'Dữ liệu đọc/ghi trực tiếp lên Firestore.'
                    : 'Đặt google-services.json vào android/app/ để kết nối.',
                style: TextStyle(
                    fontSize: 11,
                    color: isFirebase
                        ? Colors.green.shade600
                        : Colors.orange.shade600),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _buildFeatureCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String description,
    required Color color,
    required VoidCallback onTap,
    String? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.12),
              blurRadius: 16,
              offset: const Offset(0, 6),
            )
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 6, height: 90,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(16)),
              ),
            ),
            const SizedBox(width: 16),
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: AppColors.textDark)),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(badge,
                              style: TextStyle(
                                  fontSize: 10,
                                  color: color,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 4),
                    Text(description,
                        style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Icon(Icons.arrow_forward_ios, size: 14, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
