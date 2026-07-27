/**
 * ============================================================
 * FIREBASE CLOUD FUNCTIONS — GomĐơn
 * ============================================================
 * Entrypoint: Export tất cả Cloud Functions của hệ thống.
 *
 * Functions đã đăng ký:
 *  1. dynamicHubPooling  → Scheduled: 09:30 ICT hằng ngày
 *                          Thuật toán Bin-Packing gộp phòng gom đơn
 * ============================================================
 */

import * as admin from "firebase-admin";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { runDynamicHubPooling } from "./dynamicHubPooling";

// ─────────────────────────────────────────────────────────────
// Khởi tạo Firebase Admin SDK (chỉ 1 lần duy nhất)
// ─────────────────────────────────────────────────────────────
admin.initializeApp();

// ─────────────────────────────────────────────────────────────
// FUNCTION 1: dynamicHubPooling
// ─────────────────────────────────────────────────────────────
/**
 * Cloud Scheduler Function: Chạy lúc 09:30 ICT mỗi ngày.
 *
 * Cron expression: "30 2 * * *"
 *   - 02:30 UTC  = 09:30 ICT (UTC+7 — múi giờ Việt Nam)
 *   - Chạy mỗi ngày (*)
 *
 * Vùng: asia-southeast1 (Singapore — gần Cần Thơ nhất)
 * Timeout: 540s (9 phút) — đủ cho batch lớn
 * Memory : 256MB — đủ cho thuật toán với vài trăm phòng
 *
 * Để test thủ công:
 *   firebase functions:shell
 *   > dynamicHubPooling()
 *
 * Để chạy emulator:
 *   npm run serve
 */
export const dynamicHubPooling = onSchedule(
  {
    schedule: "30 2 * * *",       // Cron: 09:30 ICT (= 02:30 UTC)
    timeZone: "Asia/Ho_Chi_Minh", // Đặt timezone rõ ràng cho Cloud Scheduler
    region: "asia-southeast1",    // Singapore region
    timeoutSeconds: 540,          // Tối đa 9 phút
    memory: "256MiB",
    retryCount: 3,                // Tự retry 3 lần nếu lỗi
  },
  async (_event) => {
    try {
      await runDynamicHubPooling();
    } catch (err) {
      // Log lỗi nghiêm trọng — Cloud Logging sẽ bắt được và alert Admin
      console.error("💥 [CRITICAL] dynamicHubPooling crashed:", err);
      // Re-throw để Cloud Functions đánh dấu invocation là FAILED
      // và trigger retry logic
      throw err;
    }
  }
);

// ─────────────────────────────────────────────────────────────
// Ghi chú deploy
// ─────────────────────────────────────────────────────────────
// Deploy lần đầu:
//   cd functions && npm install && npm run build
//   cd .. && firebase deploy --only functions
//
// Xem logs:
//   firebase functions:log --only dynamicHubPooling
//
// Test emulator (giả lập trigger thủ công):
//   firebase emulators:start --only functions,firestore
