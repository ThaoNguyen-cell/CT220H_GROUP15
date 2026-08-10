import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'cutoff_service.dart';

/// Hàm tiện ích xử lý thời gian - Logic cốt lõi của GomĐơn
/// Hỗ trợ Mock Time cho phép Tester / Dev điều chỉnh thời gian giả lập
class TimeHelper {
  TimeHelper._();

  static const int _gioChot = 10; // 10h00 sáng

  /// Khoảng thời gian chênh lệch giả lập do Dev/Tester tùy chỉnh
  static Duration customOffset = Duration.zero;

  /// ValueNotifier phát tín hiệu khi thời gian giả lập thay đổi để UI làm mới lập tức
  static final ValueNotifier<DateTime> timeNotifier = ValueNotifier(now);

  /// Lắng nghe đồng bộ thời gian từ Firestore real-time
  static bool _isSyncInitialized = false;

  static void initFirestoreSync() {
    if (_isSyncInitialized) return;
    _isSyncInitialized = true;
    try {
      FirebaseFirestore.instance
          .collection('system_settings')
          .doc('mock_time')
          .snapshots()
          .listen((doc) {
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final offsetMs = data['customOffsetMs'] as int? ?? 0;
          customOffset = Duration(milliseconds: offsetMs);
          timeNotifier.value = now;
          if (daQua10h) {
            CutOffService.kiemTraVaChotDonFirestore();
          }
        }
      }, onError: (e) {
        print('⚠️ Lỗi lắng nghe mock_time: $e');
      });
    } catch (e) {
      print('⚠️ Lỗi khởi tạo sync MockTime: $e');
    }
  }

  /// Lấy thời gian hiện tại (đã cộng offset giả lập nếu có)
  static DateTime get now => DateTime.now().add(customOffset);

  /// Kiểm tra xem có đang dùng thời gian giả lập hay không
  static bool get isMocked => customOffset != Duration.zero;

  /// Điều chỉnh thời gian giả lập tới mốc DateTime mong muốn & đồng bộ toàn hệ thống
  static Future<void> setMockTime(DateTime targetTime) async {
    final newOffset = targetTime.difference(DateTime.now());
    await _applyAndPushOffset(newOffset);
  }

  /// Điều chỉnh nhanh giờ và phút trong ngày hôm nay
  static Future<void> setMockHourMinute(int hour, int minute) async {
    final realNow = DateTime.now();
    final target = DateTime(realNow.year, realNow.month, realNow.day, hour, minute);
    await setMockTime(target);
  }

  /// Khôi phục về thời gian thực của thiết bị
  static Future<void> resetToRealTime() async {
    await _applyAndPushOffset(Duration.zero);
  }

  static Future<void> _applyAndPushOffset(Duration offset) async {
    customOffset = offset;
    timeNotifier.value = now;
    if (daQua10h) {
      CutOffService.kiemTraVaChotDonFirestore();
    }
    try {
      await FirebaseFirestore.instance
          .collection('system_settings')
          .doc('mock_time')
          .set({
        'customOffsetMs': offset.inMilliseconds,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      print('⚠️ Không thể push mock_time lên Firestore: $e');
    }
  }

  /// Kiểm tra xem hiện tại có trước giờ chốt đơn (10h00) không
  static bool get truocGioChot {
    final current = now;
    return current.hour < _gioChot;
  }

  /// Tính NgayGiao:
  /// - Nếu < 10h00: giao hôm nay
  /// - Nếu >= 10h00: giao ngày mai
  static String tinhNgayGiao() {
    final current = now;
    final ngayGiao = truocGioChot ? current : current.add(const Duration(days: 1));
    return '${ngayGiao.year}-${_pad(ngayGiao.month)}-${_pad(ngayGiao.day)}';
  }

  /// Lấy ngày của PHIÊN HIỆN TẠI — LUÔN là ngày thực tế hôm nay (DateTime.now()).
  /// Phiên GomĐơn = từ 10h hôm qua đến 10h hôm nay.
  /// KHÔNG phụ thuộc mock time vì đây là ngày để tìm phòng, không phải ngày để đặt đơn.
  static String layNgayPhienHienTai() {
    final realNow = DateTime.now();
    return '${realNow.year}-${_pad(realNow.month)}-${_pad(realNow.day)}';
  }

  /// Lấy danh sách các ngày cần quét khi tìm phòng gom đơn.
  /// Bao gồm:
  ///   1. Ngày thực tế hôm nay (luôn có — các phòng tạo trong ngày)
  ///   2. Ngày giao (có thể là ngày mai nếu > 10h) — để bắt kịp phòng đặt sớm ngày mai
  /// Trả về Set<String> để đảm bảo không trùng lặp.
  static Set<String> layDanhSachNgayPhien() {
    final hienTai = layNgayPhienHienTai();
    final ngayGiao = tinhNgayGiao();
    return {hienTai, ngayGiao};
  }

  /// Tính thời điểm chốt đơn (10h00 hôm nay hoặc ngày mai)
  static DateTime tinhThoiDiemChot() {
    final current = now;
    final ngayChot = truocGioChot ? current : current.add(const Duration(days: 1));
    return DateTime(ngayChot.year, ngayChot.month, ngayChot.day, _gioChot, 0, 0);
  }

  /// Tính Duration còn lại đến giờ chốt (chỉ đếm ngược, không nhảy sang ngày mai)
  static Duration tinhThoiGianConLai() {
    if (daQua10h) return Duration.zero;
    final current = now;
    final thoiDiemChot = DateTime(current.year, current.month, current.day, _gioChot, 0, 0);
    final remaining = thoiDiemChot.difference(current);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Format Duration thành chuỗi HH:mm:ss
  static String formatCountdown(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  /// Format tiền VND: 45000 → "45.000đ"
  static String formatVND(int amount) {
    final str = amount.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buffer.write('.');
      buffer.write(str[i]);
    }
    return '$bufferđ';
  }

  /// Kiểm tra còn trong khoảng cảnh báo (< 30 phút trước 10h)
  static bool get gangDenGioChot {
    if (daQua10h) return false;
    final remaining = tinhThoiGianConLai();
    return remaining.inMinutes < 30 && remaining.inMinutes > 0;
  }

  /// Kiểm tra đã quá mốc 09:30 AM chưa (Mốc nới rộng bán kính từ 500m -> 1000m & gộp Hub)
  static bool get daQua9h30 {
    final current = now;
    if (current.hour > 9) return true;
    if (current.hour == 9 && current.minute >= 30) return true;
    return false;
  }

  /// Kiểm tra đã quá giờ chốt (10:00 AM) trong ngày hôm nay
  static bool get daQua10h {
    final current = now;
    // Đã quá 10h nếu giờ hiện tại >= 10:00
    return current.hour >= _gioChot;
  }

  static String formatHHmm(DateTime dt) =>
      '${_pad(dt.hour)}:${_pad(dt.minute)}';

  static String formatDate(DateTime dt) =>
      '${_pad(dt.day)}/${_pad(dt.month)}/${dt.year}';

  static String _pad(int value) => value.toString().padLeft(2, '0');
}
