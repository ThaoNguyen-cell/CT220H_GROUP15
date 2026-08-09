import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/theme/app_colors.dart';

/// Màn hình Đăng ký Đối tác Quán ăn (Merchant Registration)
class MerchantRegisterScreen extends StatefulWidget {
  const MerchantRegisterScreen({super.key});

  @override
  State<MerchantRegisterScreen> createState() => _MerchantRegisterScreenState();
}

class _MerchantRegisterScreenState extends State<MerchantRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tenQuanCtrl = TextEditingController();
  final _sdtCtrl = TextEditingController();
  final _diaChiCtrl = TextEditingController();
  final _tuyenGiaoCtrl = TextEditingController(text: 'Tuyến Ninh Kiều - Cái Răng');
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
      final tenQuan = _tenQuanCtrl.text.trim();
      final sdt = _sdtCtrl.text.trim();
      final diaChi = _diaChiCtrl.text.trim();
      final tuyenGiao = _tuyenGiaoCtrl.text.trim();

      // 1. Tạo tài khoản trên Firebase Auth
      UserCredential userCred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: pass,
      );

      final uid = userCred.user?.uid ?? 'QA_${DateTime.now().millisecondsSinceEpoch}';
      final maQuan = 'QA_${uid.substring(0, 5).toUpperCase()}';

      // 2. Ghi hồ sơ Quán ăn lên Cloud Firestore với trạng thái "Chờ duyệt"
      await FirebaseFirestore.instance.collection('merchants').doc(maQuan).set({
        'maQuan': maQuan,
        'uid': uid,
        'tenQuan': tenQuan,
        'soDienThoai': sdt,
        'diaChi': diaChi,
        'tuyenGiaoHang': tuyenGiao,
        'email': email,
        'tyLeChietKhau': 0.15,
        'danhGia': 0.0,
        'trangThai': 'Chờ duyệt',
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
              Icon(Icons.check_circle_rounded, color: AppColors.roleMerchant, size: 28),
              SizedBox(width: 8),
              Text('Đăng ký thành công!'),
            ],
          ),
          content: Text(
            'Hồ sơ Quán ăn "$tenQuan" đã được gửi lên hệ thống GomĐơn.\n\n'
            'Trạng thái: ⏳ CHỜ DUYỆT\n'
            'Admin sẽ phê duyệt hồ sơ của bạn trong thời gian sớm nhất!',
            style: const TextStyle(fontSize: 13),
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context); // Trở về màn đăng nhập
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.roleMerchant,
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
    _tenQuanCtrl.dispose();
    _sdtCtrl.dispose();
    _diaChiCtrl.dispose();
    _tuyenGiaoCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🏪 Đăng Ký Đối Tác Quán Ăn', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleMerchant,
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
                  color: AppColors.roleMerchant.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: AppColors.roleMerchant, size: 24),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Sau khi đăng ký, hồ sơ sẽ được Admin phê duyệt trước khi Quán chính thức mở bán trên GomĐơn.',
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

              const Text('Thông tin Quán ăn', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 10),

              TextFormField(
                controller: _tenQuanCtrl,
                decoration: InputDecoration(
                  labelText: 'Tên Quán ăn *',
                  prefixIcon: const Icon(Icons.storefront_rounded, color: AppColors.roleMerchant),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.isEmpty ? 'Vui lòng nhập tên quán!' : null,
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _sdtCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Số điện thoại liên hệ *',
                  prefixIcon: const Icon(Icons.phone_android_rounded, color: AppColors.roleMerchant),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.length < 9 ? 'Số điện thoại không hợp lệ!' : null,
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _diaChiCtrl,
                decoration: InputDecoration(
                  labelText: 'Địa chỉ cụ thể *',
                  hintText: 'Ví dụ: 166 Trần Hưng Đạo, P. An Cư, Q. Ninh Kiều',
                  prefixIcon: const Icon(Icons.location_on_rounded, color: AppColors.roleMerchant),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) => val == null || val.isEmpty ? 'Vui lòng nhập địa chỉ quán!' : null,
              ),

              const SizedBox(height: 14),

              TextFormField(
                controller: _tuyenGiaoCtrl,
                decoration: InputDecoration(
                  labelText: 'Tuyến giao hàng chủ đạo',
                  prefixIcon: const Icon(Icons.alt_route_rounded, color: AppColors.roleMerchant),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),

              const SizedBox(height: 20),
              const Text('Tài khoản đăng nhập App Chủ Quán', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 10),

              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email đăng nhập *',
                  prefixIcon: const Icon(Icons.email_outlined, color: AppColors.roleMerchant),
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
                  prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.roleMerchant),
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
                    _isLoading ? 'ĐANG GỬI HỒ SƠ...' : 'GỬI HỒ SƠ ĐĂNG KÝ QUÁN',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.roleMerchant,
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
