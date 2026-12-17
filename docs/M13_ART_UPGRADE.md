# M13 正式 3D 美術升級 V1.0

狀態：LOCAL 完成並部署；多人 MOCK 未變，正式連線/付費 CONNECTED 仍 PENDING。
手作精修模型（人工雕刻/手繪貼圖）PENDING，現為 Blender 程序化高細節原創造型。

## 現有模型問題清單（升級前）
- 部位多為倒角方塊拼裝，胸甲/大腿/前臂無收腰斜面，方塊感重。
- 肩部近球體、頭部比例偏小、腹部無分節、手指/腳踝結構簡化。
- 僅一種外型，武器為 Godot 程序化方塊造型。

## 新版美術規格（已實作）
- 正常人形略厚重：圓頂頭盔+面罩+下巴護甲+後腦散熱、收腰胸甲+立體胸肌甲+核心環、
  腹部分節裝甲、骨盆裙甲（前/側/後）、肩甲殼/層疊甲、上臂內構+肘軸+前臂收窄甲+腕關節+兩節手指、
  大腿收腰甲+膝軸膝甲+脛甲+腳踝+楔形腳掌腳跟、背包能源模組+燃料罐+雙推進器+散熱格柵。
- 自訂網格 tapered/wedge/fin（斜切/收腰/掃掠鰭）取代方塊拼裝；PBR 貼圖沿用 M9 程序化產生。
- 兩種外型（機庫「外型切換」，存檔保留）：A型 V字天線/圓弧肩/流線前臂脛甲/翼型背包；
  B型 獨角冠後掠鰭/三層疊肩/重裝前臂刃鰭/重脛甲大推進器/雙炮塔背包。
  即 2 種頭/肩/臂/腿/背包；武器 2 種 GLB：光束步槍 weapon_a、重型磁軌炮 weapon_b
  （裝備 shape=rifle/cannon 時自動載入，缺檔退回程序化）。
- 保留：16 基礎 Slot ID + 第17肩掛、七掛載點 Mount_* 位置、左右獨立、Robot ID/綁定規則、
  換色/高亮/裝備同步/存檔（新增 robot_variant 欄位，向後相容）。
- 機庫展示：重設視角改機器人焦點近景（yaw0.45/pitch0.3/zoom9.6），拖曳/雙指縮放/方向鍵不變，
  可檢視正面/側面/背面；選取高亮強度降低避免洗色。
- 面數：robot A 約14.9k tris、B 約12.9k、武器各約2-2.5k；貼圖256px內嵌，手機優先。
  LOD：戰鬥舞台沿用同一 GLB（單位少）；大量單位低模版 PENDING。

## 外部工具工作包（免費優先，供後續手作精修）
- Meshy/Tripo 提示詞（原創，勿抄版權角色）：
  "original anime sci-fi mecha robot, normal human proportions, layered angular armor,
   white blue red color scheme, V-fin antenna, glowing cyan eyes and chest core,
   backpack with twin thrusters and swept wings, T-pose, game-ready, clean topology"
  輸出 GLB；檢查面數/法線/UV/原點/軸向後，Blender 拆七部位、命名 Mount_*、對齊既有掛載座標再匯入。
- Blender 整理流程：匯入→比例對齊（全高約3.9單位）→拆件→材質命名 armor_<part>→
  匯出 GLB（Y-up）→放入 assets/models/→跑 test_m13 驗收。
- Three.js 整合方案（備選，未採用）：GLTFLoader 載入同一 GLB、依 Mount_* 節點掛裝備；
  本專案主引擎為 Godot，GLB 格式兩者通用，不需轉換。

## 驗收
test_m13：A/B 七掛載/命名節點/換色/武器GLB/16+1槽/切換後裝備同步/字型，全 PASS；
M1-M12 回歸 fail=0；字型四步含部署版 index.pck 複查。
