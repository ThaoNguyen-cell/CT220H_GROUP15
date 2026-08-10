/**
 * ============================================================
 * CLOUD FUNCTION: dynamicHubPooling
 * ============================================================
 * Thuật toán: Dynamic Hub-Pooling (Bin Packing trên không gian)
 * Trigger   : Cloud Scheduler — chạy lúc 09:30 ICT mỗi ngày
 *             (= 02:30 UTC, cron: "30 2 * * *")
 *
 * Luồng xử lý:
 *  Bước 1 → Lọc phòng đạt chuẩn (skip), lấy pendingRooms (thiếu)
 *  Bước 2 → Với mỗi cặp phòng A-B: kiểm tra khoảng cách + sức chứa
 *  Bước 3 → Nếu thỏa mãn: Transaction gộp phòng + dịch chuyển đơn hàng
 *  Bước 4 → Orphan rooms → Phân loại: "Chắc chắn ăn" chốt Thành công, "Đảm bảo rẻ" hủy + hoàn tiền
 * ============================================================
 */

import * as admin from "firebase-admin";
import { haversineDistance } from "./helpers/haversine";

// ─────────────────────────────────────────────────────────────
// HELPER: Hoàn tiền tạm khóa vào ví khách hàng
// ─────────────────────────────────────────────────────────────
async function _hoanTienVi(
  db: admin.firestore.Firestore,
  don: Record<string, unknown>
): Promise<void> {
  try {
    const maKhach = ((don["MaKhachHang"] ?? don["maKhachHang"] ?? "") as string);
    const soTien = (don["SoTienTamKhoa"] ?? don["soTienTamKhoa"] ?? 0) as number;
    if (!maKhach || soTien <= 0) return;

    const userRef = db.collection("users").doc(maKhach);
    const userSnap = await userRef.get();
    if (!userSnap.exists) return;

    const currentBalance = ((userSnap.data()!["SoDuVi"] ?? 0) as number);
    await userRef.update({
      SoDuVi: currentBalance + soTien,
      soDuVi: currentBalance + soTien,
    });

    const maDon = ((don["MaDonHang"] ?? don["maDonHang"] ?? "") as string);
    const nowTs = Date.now();
    const nowDate = new Date(nowTs + 7 * 60 * 60 * 1000);
    const pad = (n: number) => n.toString().padStart(2, "0");
    await db.collection("wallet_transactions")
      .doc(`TX_HOAN_DAMBAORE_${nowTs}`)
      .set({
        maGiaoDich: `TX_HOAN_DAMBAORE_${nowTs}`,
        maKhachHang: maKhach,
        loaiGiaoDich: "hoan_tien_huy",
        soTien,
        noiDung: 'Hoàn tiền đơn "Đảm bảo rẻ" (Phòng không đủ người gộp)',
        thoiGian: `${pad(nowDate.getHours())}:${pad(nowDate.getMinutes())} - ${pad(nowDate.getDate())}/${pad(nowDate.getMonth() + 1)}/${nowDate.getFullYear()}`,
        maDonHang: maDon,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

    console.log(`  💰 Hoàn ${soTien}đ → ví ${maKhach} (đơn ${maDon})`);
  } catch (err) {
    console.error("  ⚠️ Lỗi hoàn tiền ví:", err);
  }
}

// ─────────────────────────────────────────────────────────────
// CONSTANTS
// ─────────────────────────────────────────────────────────────
const MAX_ORDERS_PER_ROOM = 10; // Số đơn tối đa 1 phòng
const MIN_SUCCESS_ORDERS = 6;   // Ngưỡng tự chốt không cần gộp
const MERGE_RADIUS_METERS = 1000; // Bán kính quét tối đa (m)

// ─────────────────────────────────────────────────────────────
// TYPES (ánh xạ từ Firestore sang TypeScript)
// ─────────────────────────────────────────────────────────────
interface RoomDoc {
  id: string;           // Document ID (= MaPhong)
  MaHubGoc: string;
  MaQuan: string;       // BUG #1 FIX: Mã quán ăn — chỉ gộp phòng cùng quán
  SoThanhVien: number;
  TrangThaiPhong: string;
  NgayGiao: string;
  DanhSachHubGop: string[];
  BanKinhHienTai: number;
}

interface HubCoord {
  maHub: string;
  viDo: number;   // Latitude
  kinhDo: number; // Longitude
}

// ─────────────────────────────────────────────────────────────
// HELPER: Lấy tọa độ Hub từ Firestore (cache theo maHub)
// ─────────────────────────────────────────────────────────────
async function getHubCoordinates(
  db: admin.firestore.Firestore,
  maHub: string,
  hubCache: Map<string, HubCoord>
): Promise<HubCoord | null> {
  // Tra cache trước để tránh đọc Firestore nhiều lần
  if (hubCache.has(maHub)) {
    return hubCache.get(maHub)!;
  }

  try {
    const hubDoc = await db.collection("hubs").doc(maHub).get();
    if (!hubDoc.exists) {
      console.warn(`⚠️ Hub không tồn tại trong Firestore: ${maHub}`);
      return null;
    }
    const data = hubDoc.data()!;
    const coord: HubCoord = {
      maHub,
      viDo: data["ViDo"] as number,
      kinhDo: data["KinhDo"] as number,
    };
    hubCache.set(maHub, coord);
    return coord;
  } catch (err) {
    console.error(`❌ Lỗi đọc Hub ${maHub}:`, err);
    return null;
  }
}

// ─────────────────────────────────────────────────────────────
// BƯỚC 4: Thực thi gộp phòng bằng Firestore Transaction
// ─────────────────────────────────────────────────────────────
/**
 * Gộp Phòng B vào Phòng A:
 *   - Phòng A: cộng dồn SoThanhVien, thêm MaHubGoc B vào DanhSachHubGop
 *   - Đơn hàng: cập nhật MaPhong từ ID_B → ID_A
 *   - Phòng B: đánh dấu TrangThaiPhong = 'Đã gộp'
 */
async function mergeRooms(
  db: admin.firestore.Firestore,
  roomA: RoomDoc,
  roomB: RoomDoc
): Promise<void> {
  console.log(`🔀 Bắt đầu gộp: ${roomB.id} → ${roomA.id}`);

  // 1. Truy vấn TRƯỚC transaction: lấy tất cả đơn của Phòng B
  //    (Firestore transaction chỉ hỗ trợ document reads, không query)
  const ordersSnapshot = await db
    .collection("orders")
    .where("MaPhong", "==", roomB.id)
    .get();

  const orderRefs = ordersSnapshot.docs.map((doc) => doc.ref);
  console.log(
    `   📦 Phòng ${roomB.id} có ${orderRefs.length} đơn cần chuyển sang ${roomA.id}`
  );

  // 2. Chạy Transaction
  await db.runTransaction(async (transaction) => {
    const roomARef = db.collection("rooms").doc(roomA.id);
    const roomBRef = db.collection("rooms").doc(roomB.id);

    // ── Cập nhật Phòng A ──────────────────────────────────
    transaction.update(roomARef, {
      SoThanhVien: admin.firestore.FieldValue.increment(roomB.SoThanhVien),
      DanhSachHubGop: admin.firestore.FieldValue.arrayUnion(roomB.MaHubGoc),
      BanKinhHienTai: MERGE_RADIUS_METERS, // Mở rộng bán kính sang 1000m
    });

    // ── Đổi trạng thái Phòng B sang “Thành công” và đánh dấu là phòng PHỤ ──────
    transaction.update(roomBRef, {
      TrangThaiPhong: "Thành công",
      trangThaiPhong: "Thành công",
      MaPhongChinh: roomA.id,
      maPhongChinh: roomA.id,
    });

    // ── Chuyển đơn hàng từ B → A ──────────────────────────
    for (const orderRef of orderRefs) {
      transaction.update(orderRef, {
        MaPhong: roomA.id,
      });
    }
  });

  console.log(
    `✅ Gộp thành công: ${roomB.id} → ${roomA.id} ` +
      `(+${roomB.SoThanhVien} thành viên, ${orderRefs.length} đơn đã chuyển)`
  );
}

// ─────────────────────────────────────────────────────────────
// HÀM CHÍNH: runDynamicHubPooling
// ─────────────────────────────────────────────────────────────
/**
 * Thuật toán Bin-Packing: Gộp các phòng thiếu người trong bán kính 1km.
 * Được gọi bởi Cloud Scheduler lúc 09:30 ICT hằng ngày.
 */
export async function runDynamicHubPooling(): Promise<void> {
  const db = admin.firestore();

  // Ngày hôm nay theo múi giờ UTC+7 (Asia/Ho_Chi_Minh)
  const nowVN = new Date(Date.now() + 7 * 60 * 60 * 1000);
  const todayStr = nowVN.toISOString().split("T")[0]; // VD: "2026-07-21"

  console.log(`\n${"=".repeat(60)}`);
  console.log(`🚀 [dynamicHubPooling] Bắt đầu lúc ${new Date().toISOString()}`);
  console.log(`   Ngày xử lý (ICT): ${todayStr}`);
  console.log("=".repeat(60));

  // ────────────────────────────────────────────────────────
  // INPUT: Truy vấn tất cả phòng "Đang gom" hôm nay
  // ────────────────────────────────────────────────────────
  let allRooms: RoomDoc[];
  try {
    const snapshot = await db
      .collection("rooms")
      .where("TrangThaiPhong", "==", "Đang gom")
      .where("NgayGiao", "==", todayStr)
      .get();

    allRooms = snapshot.docs.map((doc) => ({
      id: doc.id,
      MaQuan: (doc.data()["MaQuan"] ?? doc.data()["maQuan"] ?? "") as string, // BUG #1 FIX
      ...(doc.data() as Omit<RoomDoc, "id" | "MaQuan">),
    }));
    console.log(`📂 Tổng số phòng "Đang gom" hôm nay: ${allRooms.length}`);
  } catch (err) {
    console.error("❌ Lỗi truy vấn rooms:", err);
    return;
  }

  if (allRooms.length === 0) {
    console.log("ℹ️ Không có phòng nào đang gom hôm nay. Kết thúc.");
    return;
  }

  // ────────────────────────────────────────────────────────
  // BƯỚC 1: Phân loại phòng
  // ────────────────────────────────────────────────────────
  const pendingRooms: RoomDoc[] = [];

  for (const room of allRooms) {
    if (room.SoThanhVien >= MIN_SUCCESS_ORDERS) {
      // Phòng đạt ngưỡng → bỏ qua, giữ nguyên (sẽ xử lý lúc 10:00)
      console.log(
        `  ✅ Phòng ${room.id} đạt ngưỡng (${room.SoThanhVien}/${MIN_SUCCESS_ORDERS}) → Bỏ qua gộp`
      );
    } else {
      // Phòng thiếu người → cần gộp
      pendingRooms.push(room);
      console.log(
        `  ⏳ Phòng ${room.id} thiếu người (${room.SoThanhVien}/${MIN_SUCCESS_ORDERS}) → Thêm vào pending`
      );
    }
  }

  console.log(
    `\n📋 Pending rooms cần xử lý gộp: ${pendingRooms.length} phòng`
  );

  if (pendingRooms.length === 0) {
    console.log("ℹ️ Tất cả phòng đều đạt chuẩn. Không cần gộp.");
    return;
  }

  // ────────────────────────────────────────────────────────
  // Cache tọa độ Hub (tránh đọc Firestore lặp lại)
  // ────────────────────────────────────────────────────────
  const hubCache = new Map<string, HubCoord>();

  // Set theo dõi phòng đã được gộp (không xét lại)
  const processedRoomIds = new Set<string>();

  // ────────────────────────────────────────────────────────
  // BƯỚC 2 & 3: Duyệt từng cặp phòng A-B
  // ────────────────────────────────────────────────────────
  let mergeCount = 0;

  for (let i = 0; i < pendingRooms.length; i++) {
    const roomA = pendingRooms[i];

    // Bỏ qua nếu phòng A đã được gộp vào phòng khác
    if (processedRoomIds.has(roomA.id)) continue;

    console.log(`\n🔍 Xét Phòng A: ${roomA.id} (Hub: ${roomA.MaHubGoc}, ${roomA.SoThanhVien} thành viên)`);

    // Lấy tọa độ Hub A
    const coordA = await getHubCoordinates(db, roomA.MaHubGoc, hubCache);
    if (!coordA) {
      console.warn(`  ⚠️ Không lấy được tọa độ Hub ${roomA.MaHubGoc} → Bỏ qua Phòng ${roomA.id}`);
      continue;
    }

    let merged = false;

    for (let j = i + 1; j < pendingRooms.length; j++) {
      const roomB = pendingRooms[j];

      // Bỏ qua nếu phòng B đã được xử lý
      if (processedRoomIds.has(roomB.id)) continue;

      // ── Điều kiện 0: Cùng quán ăn (BUG #1 FIX) ───────────────
      if (roomA.MaQuan !== roomB.MaQuan) {
        console.log(
          `  ❌ Phòng ${roomB.id}: Khác quán ăn (${roomA.MaQuan} ≠ ${roomB.MaQuan}) → Không gộp`
        );
        continue;
      }

      // ── Điều kiện 1: Sức chứa (Bin Packing) ───────────────────
      const combinedMembers = roomA.SoThanhVien + roomB.SoThanhVien;
      if (combinedMembers > MAX_ORDERS_PER_ROOM) {
        console.log(
          `  ❌ Phòng ${roomB.id}: Vượt sức chứa (${roomA.SoThanhVien} + ${roomB.SoThanhVien} = ${combinedMembers} > ${MAX_ORDERS_PER_ROOM})`
        );
        continue;
      }

      // ── Điều kiện 1: Khoảng cách Haversine ───────────────
      const coordB = await getHubCoordinates(db, roomB.MaHubGoc, hubCache);
      if (!coordB) {
        console.warn(`  ⚠️ Không lấy được tọa độ Hub ${roomB.MaHubGoc} → Bỏ qua Phòng ${roomB.id}`);
        continue;
      }

      const distanceMeters = haversineDistance(
        coordA.viDo,
        coordA.kinhDo,
        coordB.viDo,
        coordB.kinhDo
      );

      console.log(
        `  📏 Phòng ${roomB.id} (Hub: ${roomB.MaHubGoc}): ` +
          `${Math.round(distanceMeters)}m, ` +
          `tổng thành viên: ${combinedMembers}`
      );

      if (distanceMeters > MERGE_RADIUS_METERS) {
        console.log(
          `  ❌ Khoảng cách ${Math.round(distanceMeters)}m > ${MERGE_RADIUS_METERS}m → Không gộp`
        );
        continue;
      }

      // ── Cả 2 điều kiện thỏa → Thực thi Gộp ─────────────
      console.log(
        `  ✅ Thỏa điều kiện! Khoảng cách: ${Math.round(distanceMeters)}m, ` +
          `Tổng: ${combinedMembers}/${MAX_ORDERS_PER_ROOM} → Tiến hành gộp`
      );

      try {
        await mergeRooms(db, roomA, roomB);

        // Cập nhật SoThanhVien của roomA trong bộ nhớ cục bộ
        // để tránh gộp quá sức chứa ở các vòng lặp tiếp theo
        roomA.SoThanhVien += roomB.SoThanhVien;
        roomA.DanhSachHubGop = [...roomA.DanhSachHubGop, roomB.MaHubGoc];

        // Đánh dấu cả A và B đã được xử lý
        processedRoomIds.add(roomB.id);
        mergeCount++;
        merged = true;

        // Tiếp tục xét Phòng A với các phòng C, D...
        // (Nếu Phòng A vẫn còn chỗ trống sau khi gộp B)
        if (roomA.SoThanhVien >= MIN_SUCCESS_ORDERS) {
          console.log(
            `  🎯 Phòng ${roomA.id} đã đạt ngưỡng (${roomA.SoThanhVien}) sau khi gộp → Dừng tìm thêm`
          );
          break;
        }
      } catch (err) {
        console.error(
          `❌ Transaction gộp ${roomB.id} → ${roomA.id} thất bại:`,
          err
        );
        // Không đánh dấu processed → sẽ retry ở lần chạy sau hoặc Admin can thiệp
      }
    }

    // Đánh dấu Phòng A đã được xử lý (dù có gộp hay không)
    if (merged) {
      processedRoomIds.add(roomA.id);
    }
  }

  // ────────────────────────────────────────────────────────
  // BƯỚC 5: Orphan Rooms — Phòng không thể gộp
  // ────────────────────────────────────────────────────────
  const orphanRooms = pendingRooms.filter(
    (room) => !processedRoomIds.has(room.id)
  );

  if (orphanRooms.length > 0) {
    console.log(`\n${"⚠️ ".repeat(20)}`);
    console.log(
      `[CẢNH BÁO] Có ${orphanRooms.length} phòng không đủ điều kiện gộp. Xử lý đơn theo nghiệp vụ...`
    );

    for (const orphan of orphanRooms) {
      console.warn(
        `  [ORPHAN] Phòng ${orphan.id} (Hub: ${orphan.MaHubGoc}, ` +
          `${orphan.SoThanhVien} thành viên, Quán: ${orphan.MaQuan})`
      );

      // Lấy tất cả đơn trong orphan room
      let donSnapshot: admin.firestore.QuerySnapshot;
      try {
        donSnapshot = await db.collection("orders")
          .where("MaPhong", "==", orphan.id)
          .get();
      } catch (err) {
        console.error(`  ❌ Lỗi lấy đơn phòng ${orphan.id}:`, err);
        continue;
      }

      const donChoChot = donSnapshot.docs.filter((d) => {
        const st = (d.data()["TrangThaiDonHang"] ?? d.data()["trangThaiDonHang"] ?? "") as string;
        return st === "Chờ chốt" || st === "Đang gom";
      });

      const donChacChanAn = donChoChot.filter((d) => {
        const lc = (d.data()["LuaChonCaiDat"] ?? d.data()["luaChonCaiDat"] ?? "Chắc chắn ăn") as string;
        return lc === "Chắc chắn ăn";
      });
      const donDamBaoRe = donChoChot.filter((d) => {
        const lc = (d.data()["LuaChonCaiDat"] ?? d.data()["luaChonCaiDat"] ?? "") as string;
        return lc === "Đảm bảo rẻ";
      });

      console.log(
        `  📊 Đơn Chắc chắn ăn: ${donChacChanAn.length}, Đảm bảo rẻ: ${donDamBaoRe.length}`
      );

      if (donChacChanAn.length > 0) {
        // Phòng có người "Chắc chắn ăn" → Chốt thành công dù thiếu người
        const batchOk = db.batch();
        batchOk.update(db.collection("rooms").doc(orphan.id), {
          TrangThaiPhong: "Thành công",
        });
        for (const don of donChacChanAn) {
          batchOk.update(don.ref, {
            TrangThaiDonHang: "Đang giao",
            trangThaiDonHang: "Đang giao",
          });
        }
        // Hủy đơn "Đảm bảo rẻ" trong cùng phòng
        for (const don of donDamBaoRe) {
          batchOk.update(don.ref, {
            TrangThaiDonHang: "Đã hủy tự động",
            trangThaiDonHang: "Đã hủy tự động",
          });
        }
        await batchOk.commit();

        // Hoàn tiền đơn "Đảm bảo rẻ"
        for (const don of donDamBaoRe) {
          await _hoanTienVi(db, don.data());
        }
        console.log(
          `  ✅ Phòng ${orphan.id}: Chốt THÀNH CÔNG ` +
          `(${donChacChanAn.length} giao, ${donDamBaoRe.length} hoàn tiền)`
        );
      } else {
        // Tất cả là "Đảm bảo rẻ" → Hủy phòng + hoàn toàn bộ
        const batchFail = db.batch();
        batchFail.update(db.collection("rooms").doc(orphan.id), {
          TrangThaiPhong: "Thất bại",
        });
        for (const don of donDamBaoRe) {
          batchFail.update(don.ref, {
            TrangThaiDonHang: "Đã hủy tự động",
            trangThaiDonHang: "Đã hủy tự động",
          });
        }
        await batchFail.commit();

        for (const don of donDamBaoRe) {
          await _hoanTienVi(db, don.data());
        }
        console.log(
          `  ❌ Phòng ${orphan.id}: THẤT BẠI ` +
          `(${donDamBaoRe.length} đơn "Đảm bảo rẻ" đã hoàn tiền)`
        );
      }
    }
    console.log("⚠️ ".repeat(20));
  }

  // ────────────────────────────────────────────────────────
  // TỔNG KẾT
  // ────────────────────────────────────────────────────────
  console.log(`\n${"=".repeat(60)}`);
  console.log("📊 KẾT QUẢ CHẠY dynamicHubPooling:");
  console.log(`   Tổng phòng "Đang gom" hôm nay : ${allRooms.length}`);
  console.log(`   Phòng đạt ngưỡng (skip)        : ${allRooms.length - pendingRooms.length}`);
  console.log(`   Phòng pending ban đầu           : ${pendingRooms.length}`);
  console.log(`   Số lần gộp thành công           : ${mergeCount}`);
  console.log(`   Phòng orphan (cần Admin xét)    : ${orphanRooms.length}`);
  console.log(`   Hoàn thành lúc                  : ${new Date().toISOString()}`);
  console.log("=".repeat(60) + "\n");
}
