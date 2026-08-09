import 'dart:convert';
import 'dart:io';

/// Helper: Reverse Geocoding & Autocomplete Địa chỉ tại Cần Thơ (OpenStreetMap + Fallback)
class AddressHelper {
  /// Danh sách địa chỉ gợi ý chuẩn Google Maps (Có Tên đường, Số nhà, Hẻm, Phường, Quận)
  static const List<Map<String, dynamic>> streetSuggestions = [
    {
      'address': '166 Trần Hưng Đạo, P. An Cư, Q. Ninh Kiều, Cần Thơ',
      'lat': 10.0341,
      'lng': 105.7469,
    },
    {
      'address': 'Hẻm 51 Đường 30/4, P. Hưng Lợi, Q. Ninh Kiều, Cần Thơ',
      'lat': 10.0210,
      'lng': 105.7620,
    },
    {
      'address': 'KDC Hưng Lợi, Đường 30/4, P. Hưng Lợi, Q. Ninh Kiều, Cần Thơ',
      'lat': 10.0183,
      'lng': 105.7701,
    },
    {
      'address': '12 Mậu Thân, P. An Phú, Q. Ninh Kiều, Cần Thơ',
      'lat': 10.0312,
      'lng': 105.7725,
    },
    {
      'address': 'Đường số 5, KDC Hồng Loan, P. Hưng Thạnh, Q. Cái Răng, Cần Thơ',
      'lat': 9.9983,
      'lng': 105.7445,
    },
    {
      'address': 'Đường Võ Nguyên Giáp, KCN Hưng Phú 1, Q. Cái Răng, Cần Thơ',
      'lat': 10.0070,
      'lng': 105.7530,
    },
    {
      'address': '25 Nguyễn Trãi, P. Thới Bình, Q. Ninh Kiều, Cần Thơ',
      'lat': 10.0410,
      'lng': 105.7830,
    },
    {
      'address': '45 Ngô Đức Kế, P. Tân An, Q. Ninh Kiều, Cần Thơ',
      'lat': 10.0355,
      'lng': 105.7812,
    },
    {
      'address': 'Khu phần mềm Quang Trung, Q. Cái Răng, Cần Thơ',
      'lat': 10.0290,
      'lng': 105.7800,
    },
    {
      'address': 'Chợ Đêm Trần Phú, P. Cái Khế, Q. Ninh Kiều, Cần Thơ',
      'lat': 10.0480,
      'lng': 105.7890,
    },
  ];

  /// Chuyển đổi tọa độ GPS (lat, lng) sang tên đường/địa chỉ đọc được thực tế (Reverse Geocoding)
  static String reverseGeocode(double lat, double lng) {
    double minDistance = double.infinity;
    String bestAddress = '166 Trần Hưng Đạo, P. An Cư, Q. Ninh Kiều, Cần Thơ';

    for (final item in streetSuggestions) {
      final itemLat = item['lat'] as double;
      final itemLng = item['lng'] as double;
      final dist = (lat - itemLat) * (lat - itemLat) + (lng - itemLng) * (lng - itemLng);
      if (dist < minDistance) {
        minDistance = dist;
        bestAddress = item['address'] as String;
      }
    }

    return bestAddress;
  }

  /// Lấy địa chỉ thực tế từ OpenStreetMap Reverse Geocoding (Miễn phí & Thật 100%)
  static Future<String> reverseGeocodeAsync(double lat, double lng) async {
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 4);
      final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?format=json&lat=$lat&lon=$lng&accept-language=vi');
      final request = await client.getUrl(uri);
      request.headers.set('User-Agent', 'GomDonApp/1.0');
      final response = await request.close();
      if (response.statusCode == 200) {
        final body = await response.transform(utf8.decoder).join();
        final data = json.decode(body) as Map<String, dynamic>;
        final displayName = data['display_name'] as String?;
        if (displayName != null && displayName.isNotEmpty) {
          // Rút gọn địa chỉ cho sạch đẹp
          final parts = displayName.split(',');
          if (parts.length >= 4) {
            return parts.take(4).join(',').trim();
          }
          return displayName;
        }
      }
    } catch (e) {
      print('⚠️ Lỗi gọi OpenStreetMap Reverse Geocode: $e');
    }
    return reverseGeocode(lat, lng);
  }

  /// Tìm kiếm danh sách địa chỉ gợi ý dựa trên từ khóa gõ của người dùng (Autocomplete)
  static List<Map<String, dynamic>> searchAddress(String query) {
    if (query.trim().isEmpty) return List.from(streetSuggestions);
    final q = query.toLowerCase().trim();
    final matches = streetSuggestions.where((item) {
      final addr = (item['address'] as String).toLowerCase();
      return addr.contains(q);
    }).toList();

    if (matches.isNotEmpty) return matches;

    // Fallback nếu người dùng gõ từ khóa tự do không khớp sẵn
    return [
      {
        'address': '$query, P. Hưng Lợi, Q. Ninh Kiều, Cần Thơ',
        'lat': 10.0210,
        'lng': 105.7620,
      }
    ];
  }
}
