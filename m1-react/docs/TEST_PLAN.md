# 測試計畫

`npm test`（Vitest）覆蓋：設定驗證、存檔/讀取/重置/匯出匯入/失敗不覆蓋、ID 穩定、升級扣資源與容量、容量上限、編隊上限與擁有檢查、刪除關聯檢查。瀏覽器實測：Playwright headless Chromium 手機尺寸截圖與操作（首次建立、改名、升級、新增、編隊、重整恢復）。十項驗收逐項 PASS/FAIL/BLOCKED/NOT TESTED，未測不標 PASS。

M2：`tests/m2.test.ts`（槽位/混搭/背包/相容/綁定/彈藥/肩掛/遷移）+ `tests/e2e_m2.mjs`（GLB 載入、裝備操作、混搭截圖、重整恢復）。
