# M1 十項驗收報告（2026-12-18 實測）

1. 專案安裝及啟動：PASS — npm install（112 packages）、vite preview 啟動、npm run build 成功。
2. 十大文件及設定檔：PASS — docs/ 10 份、public/configs/ 4 份，build 後 dist/configs 齊全。
3. 首次自動建立 PlayerAccount：PASS — e2e 首次進入即建立並顯示機庫，單元測試覆蓋。
4. 改名 ID 不變：PASS — 單元測試（玩家/機器人）。
5. 存檔/重整/重置/備份：PASS — 單元測試 + e2e 重整後 Lv.2 與資源 200 恢復。
6. 升級扣資源增容量：PASS — 300→200，容量 1→2（單元+e2e）。
7. 初始容量1、升級後新增第二台：PASS — 單元+e2e 清單 2/2。
8. 編隊上限與擁有檢查：PASS — 單元測試（上限5、未擁有拒絕、刪除檢查編隊）；e2e 編隊 2/5。
9. 七部位白模與操作：PASS — e2e PARTS 七部位齊全、手機尺寸截圖顯示白模、無 PAGEERROR；OrbitControls 單指/雙指/滑鼠/滾輪（實體手機觸控待使用者驗證）。
10. 響應式、PENDING、測試報告：PASS — 390×844 截圖、8 項 PENDING 停用按鈕、本報告。

部署：程式已推 GitHub（遠端 42872ee），但 /m1/ 目前 404 — GitHub App 無 Workflows 權限，需使用者將 docs/WORKFLOW_web-build.yml 貼到 .github/workflows/web-build.yml 後 CI 才會建置並部署 /m1/。部署狀態 BLOCKED（待貼 workflow），不宣稱已上線。
