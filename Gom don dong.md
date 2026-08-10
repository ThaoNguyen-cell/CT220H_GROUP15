# ✅ Cloud Function `dynamicHubPooling` — Walkthrough

## Cấu trúc file đã tạo

```
gom_don_project/
└── functions/
    ├── package.json                ← Node 20, firebase-admin v12, firebase-functions v5
    ├── tsconfig.json               ← TypeScript strict, ES2020, output → lib/
    └── src/
        ├── index.ts                ← Entrypoint: đăng ký Scheduler trigger
        ├── dynamicHubPooling.ts    ← Thuật toán Bin-Packing cốt lõi
        └── helpers/
            └── haversine.ts        ← Pure function tính khoảng cách (mét)
```

---

## Luồng thuật toán chi tiết

```mermaid
flowchart TD
    A([Trigger: 09:30 ICT]) --> B[Query rooms\nTrangThaiPhong='Đang gom'\nNgayGiao=hôm nay]
    B --> C{SoThanhVien\n>= 6?}
    C -- Có --> D[Skip ✅\nChờ xử lý 10:00]
    C -- Không --> E[pendingRooms]
    E --> F[Duyệt cặp A-B]
    F --> G{A+B <= 10\nđơn?}
    G -- Không --> H[Thử B tiếp theo]
    G -- Có --> I{Haversine\n<= 1000m?}
    I -- Không --> H
    I -- Có --> J[Transaction:\nGộp B vào A\nChuyển orders\nB = Đã gộp]
    J --> K{A đã >= 6?}
    K -- Có --> L[Dừng tìm\ncho A]
    K -- Không --> H
    H --> M{Còn phòng\nkhác?}
    M -- Có --> F
    M -- Không --> N{Còn orphan\nrooms?}
    N -- Có --> O[⚠️ Log CẢNH BÁO\nChờ Admin xử lý]
    N -- Không --> P([Kết thúc])
    O --> P
    L --> P
```

---

## Chi tiết từng file

### `haversine.ts`
Pure TypeScript function, **không có dependency**.
- Input: `(lat1, lng1, lat2, lng2)` — độ thập phân
- Output: khoảng cách tính bằng **mét**
- Độ chính xác: ~0.5% (đủ cho bán kính 1km đô thị)

### `dynamicHubPooling.ts`
| Thành phần | Mô tả |
|---|---|
| `getHubCoordinates()` | Đọc Firestore + cache `Map<maHub, {viDo, kinhDo}>` để tránh đọc lặp |
| `mergeRooms()` | Firestore Transaction atomic: update A + update B + update N đơn cùng lúc |
| `runDynamicHubPooling()` | Hàm chính: query → phân loại → Bin-Packing → log tổng kết |

**Thiết kế đặc biệt:**
- `processedRoomIds: Set<string>` — theo dõi phòng đã xử lý, tránh gộp lại
- Cập nhật `roomA.SoThanhVien` **in-memory** sau mỗi lần gộp → Phòng A có thể tiếp tục gộp thêm B, C, D... (multi-merge) mà không vượt sức chứa
- Đọc orders **ngoài** Transaction, chỉ ghi **trong** Transaction → tránh giới hạn 10 document reads/transaction của Firestore

### `index.ts`
```typescript
export const dynamicHubPooling = onSchedule({
  schedule: "30 9 * * *",        // 09:30 ICT (timezone đã set)
  timeZone: "Asia/Ho_Chi_Minh",  // ← Quan trọng! Dùng ICT trực tiếp
  region: "asia-southeast1",     // Singapore
  timeoutSeconds: 540,
  memory: "256MiB",
  retryCount: 3,
}, ...)
```

---

## Firestore field mapping

| Cloud Function (TS) | Dart Model | Firestore key |
|---|---|---|
| `TrangThaiPhong` | `trangThaiPhong` | `TrangThaiPhong` |
| `NgayGiao` | `ngayGiao` | `NgayGiao` |
| `SoThanhVien` | `soThanhVien` | `SoThanhVien` |
| `MaHubGoc` | `maHubGoc` | `MaHubGoc` |
| `DanhSachHubGop` | `danhSachHubGop` | `DanhSachHubGop` |
| `BanKinhHienTai` | `banKinhHienTai` | `BanKinhHienTai` |
| `ViDo` | `viDo` | `ViDo` |
| `KinhDo` | `kinhDo` | `KinhDo` |
| `MaPhong` (orders) | `maPhong` | `MaPhong` |

---

## Hướng dẫn Deploy

### Bước 1: Cài dependencies
```bash
cd "c:\GOM DON PROJECT\gom_don_project\functions"
npm install
```

### Bước 2: Build TypeScript
```bash
npm run build
```

### Bước 3: Deploy lên Firebase
```bash
cd ..
firebase deploy --only functions
```

### Xem logs sau khi deploy
```bash
firebase functions:log --only dynamicHubPooling
```

---

## Test thủ công (không cần đợi 09:30)

```bash
# Khởi động emulator
firebase emulators:start --only functions,firestore

# Trong shell riêng
firebase functions:shell
> dynamicHubPooling()
```

---

## Các trạng thái phòng sau khi chạy

| Trạng thái | Giá trị `TrangThaiPhong` | Khi nào |
|---|---|---|
| Đang gom | `"Đang gom"` | Khách hàng đang đặt vào |
| Đã gộp | `"Đã gộp"` | Phòng B sau khi bị merge vào A |
| Chờ chốt | `"Thành công"` | Phòng A sau khi đủ >= 6 người (trigger 10:00) |
| Thất bại | `"Thất bại"` | Orphan room Admin xử lý |
