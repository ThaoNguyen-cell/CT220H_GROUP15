import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/theme/app_colors.dart';

/// Màn hình Đăng ký Đối tác Tài xế (Driver Registration)
class DriverRegisterScreen extends StatefulWidget {
  const DriverRegisterScreen({super.key});

  @override
  State<DriverRegisterScreen> createState() => _DriverRegisterScreenState();
}

class _DriverRegisterScreenState extends State<DriverRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _hoTenCtrl = TextEditingController();
  final _sdtCtrl = TextEditingController();
  final _bienSoCtrl = TextEditingController();
  final _loaiXeCtrl = TextEditingController(text: 'Honda Wave Alpha');
  final _gplxCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _isLoading = false;
  bool _obscurePass = true;
  String? _errorMsg;

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      final email = _emailCtrl.text.trim();
      final pass = _passCtrl.text.trim();
      final hoTen = _hoTenCtrl.text.trim();
      final sdt = _sdtCtrl.text.trim();
      final bienSo = _bienSoCtrl.text.trim();
      final loaiXe = _loaiXeCtrl.text.trim();
      final gplx = _gplxCtrl.text.trim();

      // 1. Tạo tài khoản trên Firebase Auth
      UserCredential userCred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: pass,
      );

      final uid = userCred.user?.uid ?? 'TX_${DateTime.now().millisecondsSinceEpoch}';
      final maTaiXe = 'TX_${uid.substring(0, 5).toUpperCase()}';

      // 2. Ghi hồ sơ Tài xế lên Cloud Firestore với trạng thái "Chờ duyệt"
      await FirebaseFirestore.instance.collection('drivers').doc(maTaiXe).set({
        'uid': uid,
        'maTaiXe': maTaiXe,
        'hoTen': hoTen,
        'soDienThoai': sdt,
        'bienSoXe': bienSo,
        'loaiXe': loaiXe,
        'gplx': gplx,
        'email': email,
        'role': 'driver',
        'trangThaiApp': 'Chờ duyệt',
        'trangThaiChuyen': '⚪ Chưa cấp phép',
        'danhGia': 0.0,
        'soChuyenHoanThanh': 0,
        'ngayDangKy': '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      // 3. Thông báo đăng ký thành công
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: AppColors.roleDriver, size: 28),
              SizedBox(width: 8),
              Text('Đăng ký thành công!'),
            ],
          ),
          content: Text(
            'Hồ sơ Đối tác Tài xế của "$hoTen" đã được gửi thành công!\n\n'
            'Trạng thái: ⏳ CHỜ DUYỆT HỒ SƠ\n'
            'Admin sẽ xác minh Giấy phép lái xe & Biển số xe để cấp phép nhận chuyến!',
            style: const TextStyle(fontSize: 13),
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context); // Trở về màn đăng nhập
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.roleDriver,
                foregroundColor: Colors.white,
              ),
              child: const Text('VỀ MÀN HÌNH ĐĂNG NHẬP'),
            ),
          ],
        ),
      );
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMsg = e.message ?? 'Đăng ký thất bại!');
    } catch (e) {
      setState(() => _errorMsg = 'Lỗi đăng ký: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _hoTenCtrl.dispose();
    _sdtCtrl.dispose();
    _bienSoCtrl.dispose();
    _loaiXeCtrl.dispose();
    _gplxCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🚗 Đăng Ký Đối Tác Tài Xế', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleDriver,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.roleDriver.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: AppColors.roleDriver, size: 24),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Tham gia đội ngũ Tài xế GomĐơn để nhận chuyến gom hàng cố định khu vực Cần Thơ với thu nhập ổn định.',
                        style: TextStyle(fontSize: 12, color: Colors.black87),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              if (_errorMsg != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(10)),
                  child: Text(_errorMsg!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                ),
                const SizedBox(height: 16),
              ],

              const Text('Thông tin cá nhân & Phương tiện', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 10),

              TextFormField(
                controller: _hoTenCtrl,
                decoration: InputDecoration(
                  labelText: 'Họ và Tên Tài xế *',
                  prefixIcon: const Icon(Icons.person_outline_rounded, color: AppColors.roleDriver),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.isEmpty ? 'Vui lòng nhập họ tên!' : null,
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _sdtCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Số điện thoại liên hệ *',
                  prefixIcon: const Icon(Icons.phone_android_rounded, color: AppColors.roleDriver),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.length < 9 ? 'Số điện thoại không hợp lệ!' : null,
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _bienSoCtrl,
                decoration: InputDecoration(
                  labelText: 'Biển số xe *',
                  hintText: 'Ví dụ: 65B1 - 888.99',
                  prefixIcon: const Icon(Icons.pin_outlined, color: AppColors.roleDriver),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.isEmpty ? 'Vui lòng nhập biển số xe!' : null,
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _loaiXeCtrl,
                decoration: InputDecoration(
                  labelText: 'Loại phương tiện',
                  hintText: 'Ví dụ: Honda Wave Alpha',
                  prefixIcon: const Icon(Icons.two_wheeler_rounded, color: AppColors.roleDriver),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _gplxCtrl,
                decoration: InputDecoration(
                  labelText: 'Số Giấy phép lái xe (GPLX)',
                  hintText: 'Ví dụ: A1 - 650098765',
                  prefixIcon: const Icon(Icons.card_membership_rounded, color: AppColors.roleDriver),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),

              const SizedBox(height: 20),
              const Text('Tài khoản đăng nhập App Tài xế', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 10),

              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email đăng nhập *',
                  prefixIcon: const Icon(Icons.email_outlined, color: AppColors.roleDriver),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || !val.contains('@') ? 'Email không hợp lệ!' : null,
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _passCtrl,
                obscureText: _obscurePass,
                decoration: InputDecoration(
                  labelText: 'Mật khẩu *',
                  prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.roleDriver),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePass ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _obscurePass = !_obscurePass),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.length < 6 ? 'Mật khẩu phải từ 6 ký tự!' : null,
              ),

              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _handleRegister,
                  icon: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Icon(Icons.how_to_reg_rounded),
                  label: Text(
                    _isLoading ? 'ĐANG GỬI HỒ SƠ...' : 'GỬI HỒ SƠ ĐĂNG KÝ TÀI XẾ',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.roleDriver,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
