import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/shared.dart';
import 'package:shared/theme/app_colors.dart';

/// Màn hình Quản Lý Nạp / Rút Tiền & Hoàn Tiền Ví ĐỌC/GHI TRỰC TIẾP FIRESTORE CLOUD
class WalletManagementScreen extends StatefulWidget {
  const WalletManagementScreen({super.key});

  @override
  State<WalletManagementScreen> createState() => _WalletManagementScreenState();
}

class _WalletManagementScreenState extends State<WalletManagementScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _refundOrderCtrl = TextEditingController();
  final _refundAmountCtrl = TextEditingController();
  final _refundReasonCtrl = TextEditingController();

  Future<void> _approveWithdrawal(String docId) async {
    try {
      await _db.collection('wallet_requests').doc(docId).set({
        'trangThai': 'Đã thanh toán',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Đã phê duyệt và cập nhật Firestore cho lệnh $docId!'),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Lỗi cập nhật Firestore: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _submitRefund() async {
    final orderId = _refundOrderCtrl.text.trim();
    final amountText = _refundAmountCtrl.text.trim();
    final reason = _refundReasonCtrl.text.trim();

    if (orderId.isEmpty || amountText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ Vui lòng gõ mã đơn và số tiền cần hoàn!'), backgroundColor: Colors.red),
      );
      return;
    }

    final amount = int.tryParse(amountText) ?? 0;

    try {
      await _db.collection('refund_transactions').add({
        'orderId': orderId,
        'amount': amount,
        'reason': reason.isEmpty ? 'Hoàn tiền thủ công từ Admin' : reason,
        'status': 'Đã hoàn tiền vào ví',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Đã ghi nhận Firestore: Hoàn ${TimeHelper.formatVND(amount)} cho đơn $orderId!'),
          backgroundColor: Colors.green.shade700,
        ),
      );

      _refundOrderCtrl.clear();
      _refundAmountCtrl.clear();
      _refundReasonCtrl.clear();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Lỗi tạo lệnh trên Firestore: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _showRefundModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 20, right: 20, top: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.currency_exchange_rounded, color: AppColors.roleAdmin, size: 24),
                const SizedBox(width: 8),
                const Text('🔄 Hoàn tiền Ví cho Khách hàng (Firestore)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _refundOrderCtrl,
              decoration: InputDecoration(
                labelText: 'Mã đơn hàng (Ví dụ: DON_1001)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _refundAmountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Số tiền hoàn (VNĐ)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _refundReasonCtrl,
              decoration: InputDecoration(
                labelText: 'Lý do hoàn tiền (Ví dụ: Quán hủy đơn, sai món)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity, height: 50,
              child: ElevatedButton(
                onPressed: _submitRefund,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.roleAdmin,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('✅ XÁC NHẬN GHI VÀO FIRESTORE', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _refundOrderCtrl.dispose();
    _refundAmountCtrl.dispose();
    _refundReasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('💰 Quản Lý Ví & Rút Tiền (Firestore Live)', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleAdmin,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showRefundModal,
        icon: const Icon(Icons.currency_exchange_rounded),
        label: const Text('Tạo lệnh hoàn tiền ví', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.roleAdmin,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _db.collection('wallet_requests').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('❌ Lỗi Firestore: ${snapshot.error}', style: const TextStyle(color: Colors.red)));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppColors.roleAdmin));
          }

          final docs = snapshot.data?.docs ?? [];

          List<Map<String, dynamic>> requests = docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return {
              'docId': doc.id,
              'id': data['id'] ?? doc.id,
              'userType': data['userType'] ?? 'Thành viên',
              'name': data['name'] ?? data['userName'] ?? 'Người dùng',
              'soTien': data['soTien'] ?? data['amount'] ?? 0,
              'nganHang': data['nganHang'] ?? data['bankInfo'] ?? 'Ngân hàng',
              'thoiGian': data['thoiGian'] ?? 'Vừa gửi',
              'trangThai': data['trangThai'] ?? 'Chờ duyệt',
            };
          }).toList();

          final pendingCount = requests.where((r) => r['trangThai'] == 'Chờ duyệt').length;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Thẻ tổng quan số dư hệ thống
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 3)),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Tổng số yêu cầu rút tiền Firestore', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 4),
                            Text('${requests.length} Lệnh', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.roleAdmin)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(10)),
                        child: Text('$pendingCount Cần duyệt', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.amber.shade900)),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                const Text('📋 Lịch sử Yêu cầu Rút tiền (Firestore Live):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 12),

                if (requests.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        children: [
                          const Icon(Icons.account_balance_wallet_outlined, size: 60, color: Colors.grey),
                          const SizedBox(height: 12),
                          Text(
                            'Chưa có yêu cầu rút tiền nào trên Firestore.\n(Hệ thống tự động hiển thị ngay khi Quán/Tài xế bấm Rút tiền)',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...requests.map((req) => _buildWithdrawalCard(req)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildWithdrawalCard(Map<String, dynamic> req) {
    final docId = req['docId'] as String;
    final isPending = req['trangThai'] == 'Chờ duyệt';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${req['userType']} • ${req['id']}', style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isPending ? Colors.amber.shade100 : Colors.green.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  req['trangThai'],
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isPending ? Colors.amber.shade900 : Colors.green.shade900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(req['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 4),
          Text('Số tiền rút: ${TimeHelper.formatVND((req['soTien'] as num).toInt())}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.roleAdmin)),
          Text('Tài khoản nhận: ${req['nganHang']}', style: const TextStyle(fontSize: 12, color: Colors.black87)),
          Text('Thời gian gửi: ${req['thoiGian']}', style: const TextStyle(fontSize: 11, color: Colors.grey)),

          if (isPending) ...[
            const Divider(height: 20),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: () => _approveWithdrawal(docId),
                icon: const Icon(Icons.check_circle_rounded, size: 14),
                label: const Text('✅ Duyệt & Chuyển khoản', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
