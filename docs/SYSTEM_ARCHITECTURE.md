# 系統架構
選型：Godot 4.7.2 + GDScript + Compatibility + 單執行緒Web匯出（畫面/多人擴充/上架優先，使用者確認）。Blender/GLB資產管線。多人Colyseus權威伺服器（M5），帳號資產Supabase PostgreSQL+Auth（M5+），M1-M4本機存檔預留ID。
理由：完整引擎UI/動畫/物理/匯出Android iOS PC；Three.js載入快但需自補引擎功能，僅作展示備案。
目錄：scenes/ scripts/(core,data,ui,combat,input) assets/(models,textures,fonts) data/ tests/ docs/
模組：DataModel、SaveSystem、EquipmentSystem、Inventory、Combat、InputAbstraction、NetworkAdapter（MOCK→CONNECTED）、PaymentAdapter（PENDING）。
協作：Muse總控，外部工具產出回交檢查；免費優先，付費/公開/帳號需使用者同意。
部署：GitHub Actions Web→Pages（workflow使用者貼上，App無workflows權限）；未來Cloudflare/Vercel評估。
