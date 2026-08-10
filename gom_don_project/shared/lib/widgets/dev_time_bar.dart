import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/firebase_core.dart';
import '../services/time_helper.dart';
import '../test/mock_data.dart';

/// Widget Thanh Điều Chỉnh Thời Gian Giả Lập (Dev Mock Time Bar)
/// Chỉ hiển thị khi chạy ở chế độ Debug (`kDebugMode`).
/// Hỗ trợ Kéo - Thả (Drag & Drop) di chuyển tự do trên toàn bộ màn hình.
class DevTimeBar extends StatefulWidget {
  final Widget child;

  const DevTimeBar({super.key, required this.child});

  @override
  State<DevTimeBar> createState() => _DevTimeBarState();
}

class _DevTimeBarState extends State<DevTimeBar> {
  bool _isExpanded = false;
  Offset? _position;

  @override
  Widget build(BuildContext context) {
    // Không hiển thị trên bản Production
    if (!kDebugMode) {
      return widget.child;
    }

    final screenSize = MediaQuery.of(context).size;
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;

    // Vị trí mặc định: Góc dưới bên phải
    final double defaultLeft = (screenWidth - 240).clamp(10.0, screenWidth - 100);
    final double defaultTop = (screenHeight - 120).clamp(40.0, screenHeight - 60);

    final currentLeft = _position?.dx ?? defaultLeft;
    final currentTop = _position?.dy ?? defaultTop;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Overlay(
        initialEntries: [
          OverlayEntry(
            builder: (context) => widget.child,
          ),
          OverlayEntry(
            builder: (context) => Positioned(
              left: currentLeft,
              top: currentTop,
              child: SafeArea(
                child: ValueListenableBuilder<DateTime>(
                  valueListenable: TimeHelper.timeNotifier,
                  builder: (context, virtualTime, _) {
                    final isMocked = TimeHelper.isMocked;
                    final gangChot = TimeHelper.gangDenGioChot;
                    final daQua10h = TimeHelper.daQua10h;

                    Color badgeColor = Colors.green;
                    String statusText = 'Trước 10h (Giao hôm nay)';
                    if (daQua10h) {
                      badgeColor = Colors.purple;
                      statusText = 'Sau 10h (Giao ngày mai)';
                    } else if (gangChot) {
                      badgeColor = Colors.orange;
                      statusText = 'Sát 10h (< 30 phút)';
                    }

                    return Material(
                      color: Colors.transparent,
                      child: GestureDetector(
                        onPanUpdate: (details) {
                          setState(() {
                            final newX = (currentLeft + details.delta.dx).clamp(0.0, screenWidth - 100);
                            final newY = (currentTop + details.delta.dy).clamp(20.0, screenHeight - 50);
                            _position = Offset(newX, newY);
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.grey[900]?.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white24, width: 1),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: _isExpanded ? (screenWidth * 0.85).clamp(280.0, 360.0) : null,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Thanh tiêu đề kéo thả & thu gọn/mở rộng
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.drag_indicator_rounded, color: Colors.white54, size: 16),
                                    const SizedBox(width: 4),
                                    GestureDetector(
                                      onTap: () => setState(() => _isExpanded = !_isExpanded),
                                      behavior: HitTestBehavior.opaque,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: badgeColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            isMocked ? '⏱️ DEV TIME' : '🕒 REAL TIME',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: badgeColor.withValues(alpha: 0.3),
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(color: badgeColor, width: 1),
                                            ),
                                            child: Text(
                                              '${_twoDigits(virtualTime.hour)}:${_twoDigits(virtualTime.minute)}:${_twoDigits(virtualTime.second)}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 11,
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            _isExpanded ? Icons.keyboard_arrow_down : Icons.tune,
                                            color: Colors.white70,
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),

                                // Nội dung mở rộng
                                if (_isExpanded) ...[
                                  const Divider(color: Colors.white24, height: 16),
                                  Text(
                                    'Trạng thái: $statusText',
                                    style: TextStyle(
                                      color: badgeColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Ngày giao: ${TimeHelper.tinhNgayGiao()}',
                                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                                  ),
                                  const SizedBox(height: 8),

                                  // Nút chọn nhanh kịch bản
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      _buildPresetChip(
                                        label: '08:30 Bình thường',
                                        color: Colors.green,
                                        onTap: () => TimeHelper.setMockHourMinute(8, 30),
                                      ),
                                      _buildPresetChip(
                                        label: '09:45 Sát 10h',
                                        color: Colors.orange,
                                        onTap: () => TimeHelper.setMockHourMinute(9, 45),
                                      ),
                                      _buildPresetChip(
                                        label: '10:05 Qua 10h',
                                        color: Colors.purple,
                                        onTap: () => TimeHelper.setMockHourMinute(10, 5),
                                      ),
                                      if (isMocked)
                                        _buildPresetChip(
                                          label: '🔄 Reset Giờ Thực',
                                          color: Colors.blue,
                                          onTap: () => TimeHelper.resetToRealTime(),
                                        ),
                                      // Nút reset phòng test — đặt lại "Thành công" → "Đang gom"
                                      _buildPresetChip(
                                        label: '🏠 Reset Phòng Dev',
                                        color: Colors.teal,
                                        onTap: () => _resetPhongDevTest(context),
                                      ),
                                      // Nút đồng bộ tọa độ Hub lên Firestore
                                      _buildPresetChip(
                                        label: '🗺️ Sync Hubs',
                                        color: Colors.indigo,
                                        onTap: () => _syncHubsToFirestore(context),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 8),
                                  // Slider điều chỉnh giờ thủ công
                                  Row(
                                    children: [
                                      const Text('Giờ: ', style: TextStyle(color: Colors.white70, fontSize: 11)),
                                      Expanded(
                                        child: SliderTheme(
                                          data: SliderTheme.of(context).copyWith(
                                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                                            trackHeight: 3,
                                          ),
                                          child: Slider(
                                            value: virtualTime.hour.toDouble().clamp(0.0, 23.0),
                                            min: 0,
                                            max: 23,
                                            divisions: 23,
                                            label: '${virtualTime.hour}h',
                                            activeColor: badgeColor,
                                            onChanged: (value) {
                                              TimeHelper.setMockHourMinute(value.round(), virtualTime.minute);
                                            },
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${virtualTime.hour}h',
                                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color, width: 1),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// Đồng bộ tọa độ Hub từ MockData lên Firestore (dùng khi test gộp phòng)
  Future<void> _syncHubsToFirestore(BuildContext context) async {
    if (!FirebaseCoreService.isInitialized) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ Firebase chưa kết nối!'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }
    try {
      final db = FirebaseFirestore.instance;
      int count = 0;
      for (final hub in MockData.mockHubs) {
        await db.collection('hubs').doc(hub.maHub).set(
          hub.toJson(),
          SetOptions(merge: true),
        );
        count++;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Đã sync $count Hubs lên Firestore (HUB_CR01↔HUB_CR02 = 700m)!'),
            backgroundColor: Colors.indigo,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      print('❌ Lỗi sync hubs: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Lỗi sync Hubs: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _resetPhongDevTest(BuildContext context) async {
    // 1. Chỉnh giờ giả lập sang 9h45
    await TimeHelper.setMockHourMinute(9, 45);

    // 2. Reset MockData
    for (int i = 0; i < MockData.mockRooms.length; i++) {
      MockData.mockRooms[i] = MockData.mockRooms[i].copyWith(
        trangThaiPhong: 'Đang gom',
        banKinhHienTai: 500,
        danhSachHubGop: [],
      );
    }

    // 3. Reset Firestore
    if (FirebaseCoreService.isInitialized) {
      try {
        final db = FirebaseFirestore.instance;
        final roomSnap = await db.collection('rooms').get();
        final batch = db.batch();

        for (var doc in roomSnap.docs) {
          batch.update(doc.reference, {
            'TrangThaiPhong': 'Đang gom',
            'trangThaiPhong': 'Đang gom',
            'BanKinhHienTai': 500,
            'banKinhHienTai': 500,
            'DanhSachHubGop': [],
            'danhSachHubGop': [],
          });
        }

        final orderSnap = await db.collection('orders').get();
        for (var doc in orderSnap.docs) {
          batch.update(doc.reference, {
            'TrangThaiDonHang': 'Chờ chốt',
            'trangThaiDonHang': 'Chờ chốt',
          });
        }

        await batch.commit();
      } catch (e) {
        print('❌ Lỗi _resetPhongDevTest Firestore: $e');
      }
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Đã reset toàn bộ phòng & đơn hàng về "Đang gom" (9h45)! Hãy bấm "Làm mới" trên Home.'),
          backgroundColor: Colors.teal,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  String _twoDigits(int n) => n.toString().padLeft(2, '0');
}
