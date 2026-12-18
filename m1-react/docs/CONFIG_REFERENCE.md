# 設定檔參考

- `public/configs/base_upgrade.json`：各基地等級機庫容量與升級成本（上限由此決定）。
- `game_settings.json`：編隊上限、初始測試資源、存檔鍵、schemaVersion、預設玩家名。
- `hangar_settings.json`：初始容量、相機距離/高度。
- `robot_settings.json`：預設機器人名、七核心部位清單。
載入失敗/欄位缺失/數值不合法時使用內建預設並在畫面警告，不得寫死重複數值於程式邏輯。
- `public/configs/equipment.json`：背包容量、重量上限、基礎能量、解綁/肩掛解鎖/彈藥補給費用（LOCAL/MOCK 測試資源）。
