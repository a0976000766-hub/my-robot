# 架構

- `src/config.ts`：設定檔載入/驗證/失敗 fallback。
- `src/storage.ts`：`StorageAdapter` 介面與 `LocalStorageAdapter`，模組不得直接操作 localStorage。未來可新增 SupabaseAdapter（M1 未連接）。
- `src/domain.ts`：玩家/機器人/基地升級/編隊純邏輯，可單元測試。
- `src/ThreeScene.tsx`：Three.js 七部位白模機庫。
- `src/App.tsx`：響應式介面與狀態串接。
資料流：設定檔 → domain 規則 → adapter 存檔 → UI。
