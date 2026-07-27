/**
 * ============================================================
 * HELPER: Tính khoảng cách Haversine giữa 2 toạ độ địa lý
 * ============================================================
 * Công thức Haversine tính khoảng cách đường thẳng (as-the-crow-flies)
 * giữa hai điểm trên bề mặt trái đất tính theo đơn vị MÉT.
 *
 * Độ chính xác: ~0.5% (đủ dùng cho bán kính 1km trong đô thị)
 * Tài liệu tham khảo: https://en.wikipedia.org/wiki/Haversine_formula
 */

const EARTH_RADIUS_METERS = 6_371_000; // Bán kính trái đất (mét)

/**
 * Chuyển đổi từ độ (degrees) sang radian.
 */
function toRadians(degrees: number): number {
  return (degrees * Math.PI) / 180;
}

/**
 * Tính khoảng cách Haversine giữa 2 điểm địa lý.
 *
 * @param lat1 - Vĩ độ điểm 1 (độ thập phân, VD: 10.0341)
 * @param lng1 - Kinh độ điểm 1 (độ thập phân, VD: 105.7469)
 * @param lat2 - Vĩ độ điểm 2
 * @param lng2 - Kinh độ điểm 2
 * @returns Khoảng cách tính bằng MÉT
 *
 * @example
 * // Hub Viettel (10.0341, 105.7469) → Hub FPT (10.0290, 105.7800)
 * haversineDistance(10.0341, 105.7469, 10.0290, 105.7800) // ~3,100m
 */
export function haversineDistance(
  lat1: number,
  lng1: number,
  lat2: number,
  lng2: number
): number {
  const dLat = toRadians(lat2 - lat1);
  const dLng = toRadians(lng2 - lng1);

  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRadians(lat1)) *
      Math.cos(toRadians(lat2)) *
      Math.sin(dLng / 2) *
      Math.sin(dLng / 2);

  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

  return EARTH_RADIUS_METERS * c;
}
