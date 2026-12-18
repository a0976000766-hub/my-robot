# Three.js 主場景版（M17）

網址：https://a0976000766-hub.github.io/my-robot/three/
Godot 版保留於主站 https://a0976000766-hub.github.io/my-robot/

功能：
- 工坊機庫 3D 場景（Three.js 程序化建模：等角底座、天車吊臂、全息投影柱、
  維修台、焊接機械臂、貨櫃、堆高機、安全欄杆、藍圖螢幕、漂浮微塵）
- A/B/C 七部位（頭/軀幹/左臂/右臂/左腿/右腿/背包）逐一混搭，依 Mount_* 組裝；
  C 型為 Tripo 測試模型（免費非商用），以 base64 內嵌頁面解碼載入
- 右手武器＋第17肩掛替換、裝甲換色、OrbitControls 旋轉/縮放/平移
- 格子戰鬥：10x7 地形（森林防+10/山地防+20/水域不可通行）、點藍格移動、
  攻擊射程1-4、飛彈齊射3-6、反擊、敵AI、HP條、對話框、傷害數字、勝負判定

Three.js 0.160 經 jsDelivr CDN 載入（免費）。不含存檔/多人/付費。

M17（2026-12-18）：修 C型 base64 換行 SyntaxError 致無機器人；預設全身構圖、面板可收合（手機預設收合）、戰鬥相機直式拉遠。Playwright headless 390x844 實渲染截圖驗證（docs/m17_workshop.png、docs/m17_battle.png）。
