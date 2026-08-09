import 'package:flutter/material.dart';
import 'package:shared/models/wallet_transaction_model.dart';
import 'package:shared/test/mock_data.dart';
import '../../core/app_colors.dart';
import '../../core/utils/time_helper.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared/services/firebase_core.dart';
import '../auth/login_controller.dart';

/// Màn hình Lịch sử Giao dịch Ví (Nhật ký Tạm khóa, Hoàn tiền ship, Nạp tiền)
class WalletHistoryScreen extends StatefulWidget {
  const WalletHistoryScreen({super.key});

  @override
  State<WalletHistoryScreen> createState() => _WalletHistoryScreenState();
}

class _WalletHistoryScreenState extends State<WalletHistoryScreen> {
  List<WalletTransactionModel> _transactions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    setState(() => _isLoading = true);
    final user = LoginController.currentUser;

    if (user != null && FirebaseCoreService.isInitialized) {
      try {
        final snap1 = await FirebaseFirestore.instance
            .collection('wallet_transactions')
            .where('maKhachHang', isEqualTo: user.maKhachHang)
            .get();

        final snap2 = await FirebaseFirestore.instance
            .collection('wallet_transactions')
            .where('MaKhachHang', isEqualTo: user.maKhachHang)
            .get();

        final Map<String, QueryDocumentSnapshot> docMap = {};
        for (var d in snap1.docs) {
          docMap[d.id] = d;
        }
        for (var d in snap2.docs) {
          docMap[d.id] = d;
        }

        if (docMap.isNotEmpty) {
          final txs = docMap.values.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            // Lấy createdAt timestamp để sort chính xác
            final createdAt = data['createdAt'];
            int createdMs = 0;
            if (createdAt is Timestamp) {
              createdMs = createdAt.millisecondsSinceEpoch;
            } else if (createdAt is int) {
              createdMs = createdAt;
            } else {
              // Fallback: lấy từ doc ID có dạng TX_LOCK_1786271122755
              final parts = doc.id.split('_');
              final lastPart = parts.last;
              createdMs = int.tryParse(lastPart) ?? 0;
            }
            return (
              tx: WalletTransactionModel(
                maGiaoDich: doc.id,
                maKhachHang: data['maKhachHang'] ?? data['MaKhachHang'] ?? user.maKhachHang,
                loaiGiaoDich: data['loaiGiaoDich'] ?? data['LoaiGiaoDich'] ?? 'hoan_tien_ship',
                soTien: (data['soTien'] ?? data['SoTien'] ?? 0.0).toDouble(),
                noiDung: data['noiDung'] ?? data['NoiDung'] ?? '',
                thoiGian: data['thoiGian'] ?? data['ThoiGian'] ?? '',
                maDonHang: data['maDonHang'] ?? data['MaDonHang'],
              ),
              createdMs: createdMs,
            );
          }).toList();

          // Ưu tiên mới nhất lên đầu (hoàn tiền → thực tế → tạm khóa)
          txs.sort((a, b) {
            if (a.createdMs != b.createdMs) {
              return b.createdMs.compareTo(a.createdMs); // Mới nhất lên đầu
            }
            // Nếu cùng timestamp: hoàn tiền > thực tế > tạm khóa
            const priority = {'hoan_tien_ship': 0, 'hoan_tien_huy_don': 0, 'nap_tien': 1, 'da_thanh_toan': 2, 'tam_khoa': 3};
            final pa = priority[a.tx.loaiGiaoDich] ?? 99;
            final pb = priority[b.tx.loaiGiaoDich] ?? 99;
            return pa.compareTo(pb);
          });

          setState(() {
            _transactions = txs.map((e) => e.tx).toList();
            _isLoading = false;
          });
          return;
        }
      } catch (e) {
        print('Lỗi layLichSuGiaoDich Firestore: $e');
      }
    }

    setState(() {
      _transactions = MockData.mockWalletTransactions;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Lịch sử giao dịch ví 💳',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _loadTransactions,
              color: AppColors.primary,
              child: _transactions.isEmpty
                  ? _buildEmpty()
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _transactions.length,
                      itemBuilder: (_, i) => _buildTransactionCard(_transactions[i]),
                    ),
            ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      children: const [
        SizedBox(height: 120),
        Center(
          child: Column(
            children: [
              Icon(Icons.history_rounded, size: 70, color: AppColors.textHint),
              SizedBox(height: 12),
              Text('Chưa có lịch sử giao dịch',
                  style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTransactionCard(WalletTransactionModel tx) {
    final isNegative = tx.loaiGiaoDich == 'tam_khoa' || tx.loaiGiaoDich == 'da_thanh_toan';
    final amountColor = tx.loaiGiaoDich == 'da_thanh_toan'
        ? AppColors.primary
        : (isNegative ? Colors.deepOrange : AppColors.success);
    final prefix = isNegative ? '-' : '+';
    final iconData = _getIcon(tx.loaiGiaoDich);
    final badgeLabel = _getBadgeLabel(tx.loaiGiaoDich);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon loại giao dịch
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: amountColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(iconData, color: amountColor, size: 22),
          ),
          const SizedBox(width: 12),

          // Chi tiết giao dịch
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: amountColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeLabel,
                        style: TextStyle(
                            fontSize: 10,
                            color: amountColor,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    Text(
                      '$prefix${TimeHelper.formatVND(tx.soTien.toInt())}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: amountColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  tx.noiDung,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: AppColors.textPrimary),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '🕒 ${tx.thoiGian}',
                      style: const TextStyle(
                          color: AppColors.textHint, fontSize: 11),
                    ),
                    if (tx.maDonHang != null)
                      Text(
                        'Mã đơn: ${tx.maDonHang}',
                        style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w500),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _getIcon(String type) {
    switch (type) {
      case 'tam_khoa':
        return Icons.lock_clock_outlined;
      case 'da_thanh_toan':
        return Icons.verified_user_rounded;
      case 'hoan_tien_ship':
        return Icons.local_shipping_outlined;
      case 'hoan_tien_huy_don':
        return Icons.assignment_return_outlined;
      case 'nap_tien':
      default:
        return Icons.add_card_rounded;
    }
  }

  String _getBadgeLabel(String type) {
    switch (type) {
      case 'tam_khoa':
        return '🔒 TẠM KHÓA THANH TOÁN';
      case 'da_thanh_toan':
        return '✅ ĐÃ THANH TOÁN THỰC TẾ';
      case 'hoan_tien_ship':
        return '🎁 HOÀN TIỀN SHIP TIẾT KIỆM';
      case 'hoan_tien_huy_don':
        return '💸 HOÀN TIỀN 100%';
      case 'nap_tien':
      default:
        return '💳 NẠP TIỀN VÍ';
    }
  }
}
