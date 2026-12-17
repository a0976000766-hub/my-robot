# Three.js 模型展示版

與 Godot 主遊戲共用同一批 GLB（robot / robot_b / weapon_a / weapon_b），
由 CI 在部署時複製到 `build/web/three/`，網址：
https://a0976000766-hub.github.io/my-robot/three/

功能：GLTFLoader 載入、七部位（頭/軀幹/左臂/右臂/左腿/右腿/背包）
逐一 A/B 型混搭（依 Mount_* 節點組裝）、右手武器與第17肩掛替換、
裝甲換色、OrbitControls 拖曳旋轉/雙指縮放/平移、自動旋轉、重設視角。
Three.js 0.160 經 jsDelivr CDN 載入（免費）；模型為本專案原創資產。
本頁為展示/裝備替換驗證，不含遊戲數值、存檔與多人（主遊戲在 Godot 版）。
