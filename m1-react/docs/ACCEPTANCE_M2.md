# M2 十項驗收報告（2026-12-18 實測）

原驗收方式：逐項實測，PASS／FAIL／BLOCKED／NOT TESTED，未測不標 PASS。

1. 專案安裝及啟動：PASS — npm run build 成功（tsc + vite），vite preview 啟動 e2e 連通。
2. 16+1 槽完整：PASS — 單元測試 17 Slot ID 齊全、左右臂獨立；e2e 裝備頁顯示 16+1 槽。
3. 七部位 A/B/C 外觀同步：PASS — e2e MODELS A/B/C/weapon_a/weapon_b 全載入；換 B 型頭 + C 型背包後 PARTS_MIX head:B/backpack:C 其餘 A，截圖 docs/m2_react_hangar_mix.png 實際渲染可見混搭機器人。
4. 背包共用與容量：PASS — 單元測試容量只計未裝備、背包滿不可卸下、同一實例不可重複裝備、刪機器人裝備回背包不遺失；e2e 背包 24/30。
5. 相容性檢查：PASS — L 型尺寸、重量超限、能量不足皆被擋並顯示原因（e2e 磁軌炮按鈕停用附原因）；裝備後總能力加總正確。
6. 綁定與解綁：PASS — 史詩光束步槍首次裝備綁定、綁定他人不可裝、解綁扣測試資源後可裝他人；稀有以下不綁定。
7. 彈藥與補給：PASS — 史詩武器彈藥 30、消耗至 0 本體不消失、部分補給 10 發依量扣資源、無彈藥裝備拒絕補給。
8. 第 17 肩掛槽：PASS — 未解鎖不可裝、解鎖扣 100 測試資源（LOCAL/MOCK）且每台一次、解鎖後肩掛飛彈莢艙裝備成功（e2e 實操作）。
9. 存檔遷移 v1→v2：PASS — 單元測試遷移保留玩家/基地/機器人/編隊並補發裝備；adapter load 與匯入 v1 備份自動遷移；壞備份拒絕；e2e 重整後混搭裝備恢復。
10. 響應式、PENDING、測試報告：PASS — 390×844 截圖（機庫/裝備頁）、7 項 PENDING（M3~M7）停用按鈕、無 PAGEERROR；Vitest 23/23（M1 9 + M2 14）。

部署：程式推送 GitHub 後，/m1/ 上線仍需使用者將 docs/WORKFLOW_web-build.yml 全文貼到
.github/workflows/web-build.yml（GitHub App 無 Workflows 權限）；workflow 已含 React 建置與
A/B/武器 GLB 複製到 m1/models。未貼前部署狀態 BLOCKED，不宣稱已上線。
C 型為 Tripo 免費公開非商用測試模型，正式上架前須移除或取得授權。
實體手機觸控待使用者驗證（NOT TESTED）。
