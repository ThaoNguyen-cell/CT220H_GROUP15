import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared/shared.dart';
import 'package:shared/theme/app_colors.dart';
import 'firebase_options.dart';
import 'features/bulk_order/kitchen_dashboard_controller.dart';
import 'features/bulk_order/kitchen_dashboard_screen.dart';
import 'features/bulk_order/order_history_merchant_screen.dart';
import 'features/menu/menu_management_screen.dart';
import 'features/analytics/merchant_analytics_screen.dart';
import 'features/profile/merchant_profile_screen.dart';
import 'features/auth/merchant_login_screen.dart';
import 'features/auth/merchant_register_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseCoreService.initialize(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  TimeHelper.initFirestoreSync();
  runApp(const GomDonMerchantApp());
}

class GomDonMerchantApp extends StatelessWidget {
  const GomDonMerchantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GomĐơn - Quán ăn',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.roleMerchant,
          brightness: Brightness.light,
          surface: AppColors.background,
        ),
        scaffoldBackgroundColor: AppColors.background,
        useMaterial3: true,
      ),
      initialRoute: '/login',
      routes: {
        '/login': (context) => const MerchantLoginScreen(),
        '/register': (context) => const MerchantRegisterScreen(),
        '/home':  (context) => const MerchantHomeScreen(),
      },
      builder: (context, child) => child ?? const SizedBox(),
    );
  }
}

/// Màn hình chính của Phân hệ Chủ quán (Đa Tab BottomNavigationBar)
class MerchantHomeScreen extends StatefulWidget {
  const MerchantHomeScreen({super.key});

  @override
  State<MerchantHomeScreen> createState() => _MerchantHomeScreenState();
}

class _MerchantHomeScreenState extends State<MerchantHomeScreen> {
  int _currentIndex = 0;

  String get _merchantEmail {
    if (!FirebaseCoreService.isInitialized) return 'merchant1@gomdon.vn';
    try {
      return FirebaseAuth.instance.currentUser?.email ?? 'merchant1@gomdon.vn';
    } catch (_) {
      return 'merchant1@gomdon.vn';
    }
  }

  String get _maQuan => KitchenDashboardController.layMaQuanTuEmail(_merchantEmail);

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      KitchenDashboardScreen(maQuan: _maQuan),
      OrderHistoryMerchantScreen(maQuan: _maQuan),
      MenuManagementScreen(maQuan: _maQuan),
      MerchantAnalyticsScreen(maQuan: _maQuan),
      MerchantProfileScreen(maQuan: _maQuan),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppColors.roleMerchant,
          unselectedItemColor: Colors.grey.shade500,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          unselectedLabelStyle: const TextStyle(fontSize: 11),
          items: const [
            BottomNavigationBarStyleItem(
              icon: Icon(Icons.soup_kitchen_outlined),
              activeIcon: Icon(Icons.soup_kitchen_rounded),
              label: 'Quản Lý Bếp',
            ),
            BottomNavigationBarStyleItem(
              icon: Icon(Icons.history_outlined),
              activeIcon: Icon(Icons.history_rounded),
              label: 'Lịch Sử',
            ),
            BottomNavigationBarStyleItem(
              icon: Icon(Icons.restaurant_menu_outlined),
              activeIcon: Icon(Icons.restaurant_menu_rounded),
              label: 'Thực Đơn',
            ),
            BottomNavigationBarStyleItem(
              icon: Icon(Icons.bar_chart_outlined),
              activeIcon: Icon(Icons.bar_chart_rounded),
              label: 'Doanh Thu',
            ),
            BottomNavigationBarStyleItem(
              icon: Icon(Icons.storefront_outlined),
              activeIcon: Icon(Icons.storefront_rounded),
              label: 'Hồ Sơ Quán',
            ),
          ],
        ),
      ),
    );
  }
}

class BottomNavigationBarStyleItem extends BottomNavigationBarItem {
  const BottomNavigationBarStyleItem({
    required super.icon,
    required super.activeIcon,
    required super.label,
  });
}
