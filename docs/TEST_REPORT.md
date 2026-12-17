# 測試報告
M0：文件建立與git commit為LOCAL；遊戲功能PENDING未測試，不虛報。
M1起：功能/存檔/掛載/手機直橫向/Web部署版/效能FPS記憶體載入，記錄結果與未測項。

## M1 測試（2026-12-17，LOCAL）
- godot --headless --script tests/test_m1.gd：31 PASS / 0 FAIL（存讀檔、版本欄、17槽、七部位掛載、輸入抽象滑鼠/滾輪/鍵盤/觸控、主場景、字型 has_char MISSING=[]）。
- 字型四步：1掃描 scripts/scenes/project.godot 279字元重建子集；2 SAVE_ERR=0、.tres 161,481 bytes；3 has_char 全過 MISSING=[]；4 部署版 index.pck 複查 PENDING（尚無 repo/部署）。
- xvfb opengl3 渲染截圖 docs/m1_screenshot.png：中文正常、七部位可辨識。
- 未實測：手機瀏覽器實機、Web 匯出部署（本機無 export templates，需 CI/repo）。

## M2 測試（2026-12-17，LOCAL）
- godot --headless --script tests/test_m2.gd：53 PASS / 0 FAIL（17槽定義/核心映射、穿脫換裝、相容六路徑、史詩綁定/彈藥、付費不可解綁、肩掛解鎖一次、背包滿載暫存領取、3D同步增刪、擴充無模型、存檔v2 roundtrip、v1遷移、主場景裝備節點、字型 has_char MISSING=[]）。
- M1 回歸 tests/test_m1.gd：全過 TEST_RESULT fail=0；主場景 headless 啟動 exit 0。
- 字型四步：1掃描 scripts/scenes/project.godot 重建子集（tools/subset_font.py，485字元含ASCII）；2 SAVE_ERR=0、.tres 161,481→325,345 bytes 時間更新；3 has_char 475字元 MISSING=[]；4 部署版 index.pck 複查 PENDING（尚無 repo/部署）。
- xvfb opengl3 渲染截圖 docs/m2_screenshot.png：中文正常、預裝感測器/核心/步槍/雷達可見、右側17槽面板正常。
- 未實測：手機瀏覽器實機、Web 匯出部署（需 CI/repo）；正式付費/鑽石伺服器 PENDING，本機測試鑽石僅 LOCAL。

## M3 測試（2026-12-17，LOCAL）
- godot --headless --script tests/test_m3.gd：40 PASS / 0 FAIL（隊伍上限5/空隊伍/無敵人拒絕、裝備提升攻擊命中與技能解鎖、速度排序、AI推進至玩家回合、攻擊與技能彈藥消耗、能量/冷卻門檻、防禦、完整戰鬥至勝負、結算信用點數學/掉落/戰績/防重複、補給不為負與部分補充界限、存檔roundtrip、戰鬥UI開啟、字型 has_char MISSING=[]）。
- M1/M2 回歸：皆 TEST_RESULT fail=0；主場景 headless 啟動 exit 0。
- 字型四步：1掃描 scripts/scenes/project.godot 重建子集（600字元含ASCII）；2 SAVE_ERR=0、.tres 325,345→404,669 bytes 時間更新；3 has_char 590字元 MISSING=[]；4 部署版 index.pck 複查 PENDING（尚無 repo/部署）。
- xvfb opengl3 渲染截圖 docs/m3_screenshot.png：戰鬥選單中文正常、關卡/隊伍選擇可見。
- 未實測：手機瀏覽器實機、Web 匯出部署（需 CI/repo）；多人副本 M5 PENDING，AI 隊友為本機 AI 不冒充連線。

## M4 測試（2026-12-17，LOCAL）
- godot --headless --script tests/test_m4.gd：59 PASS / 0 FAIL（背包查詢排序篩選、製造扣款與詞條、拆解回收與鎖定/付費/安裝中保護、批次拆解保留史詩與付費、升級等級與有效數值及戰鬥攻擊上升與+10上限、史詩3詞條重鑄保留鎖定、補給站彈藥/維修/買材料與部分補充不為負、背包擴充30→60與上限、九種交易 Transaction ID 重送防重複不重複扣款、存檔roundtrip與舊存檔遷移、工坊UI開啟、字型 has_char MISSING=[]）。
- M1/M2/M3 回歸：皆 TEST_RESULT fail=0。
- 字型四步：1掃描 scripts/scenes/project.godot 644字元重建子集；2 SAVE_ERR=0、.tres 404,669→437,469 bytes 時間更新；3 has_char 635字元 MISSING=[]；4 部署版 index.pck 複查 PENDING（尚無 repo/部署）。
- xvfb opengl3 渲染截圖 docs/m4_screenshot.png：工坊介面中文正常、資源與背包管理可見。
- 未實測：手機瀏覽器實機、Web 匯出部署（需 CI/repo）；正式交易/鑽石伺服器 PENDING，本機材料/信用點僅 LOCAL。

## M5 本地 MOCK 測試（2026-12-17，MOCK）
- godot --headless --script tests/test_m5.gd：43 PASS / 0 FAIL（房間 2-7 人與真人數邊界、AI 補位數與座位種類、Boss 依人數縮放、三部位破壞效果與已破壞拒絕、70% 召喚/35% 狂暴階段、模擬真人斷線接管/重連恢復/AI 補位不可斷線、本機斷線 AI 接管打完整場與接管回合計數、玩家手動完整流程、結算信用點/核心碎片/特殊掉落/貢獻表 AI 不計獎勵、dungeon_run_id 防重複不重複發獎、未結束結算拒絕、snapshot JSON roundtrip、MOCK UI 開啟、字型 has_char MISSING=[]）。
- M1/M2/M3/M4 回歸：皆 TEST_RESULT fail=0；主場景 headless 啟動 exit 0。
- 字型四步：1掃描 scripts/scenes/project.godot 705字元重建子集；2 SAVE_ERR=0、.tres 437,469→475,905 bytes 時間更新；3 has_char MISSING=[]；4 部署版 index.pck 複查 PENDING（尚無 repo/部署）。
- xvfb opengl3 渲染截圖 docs/m5_screenshot.png：MOCK 明示、房間/真人數選擇中文正常無豆腐字。
- 未實測：手機瀏覽器實機、Web 部署；正式多人連線 PENDING（Colyseus 主機未部署，MOCK 不冒充連線）。

## M6 巨型機甲測試（2026-12-17，LOCAL）
- godot --headless --script tests/test_m6.gd：61 PASS / 0 FAIL（初始 LOCKED 與跳階拒絕、解鎖扣款/藍圖/不可重複/tx 防重複、組裝四階段材料只扣一次/Mech ID/基礎模組/第二台拒絕、啟動與改名 ID 不變、材料不足不推進、模組製造換裝數值/未擁有拒絕/tx 重複拒絕、戰鬥近戰射擊技能耗能/Boss 階段2 50%/震擊階段鎖/閃避減傷耗能、完整勝利與敗北結算防重複戰績、搖桿死區歸一化、存檔 roundtrip、專用機庫與戰鬥場景開啟、字型 has_char MISSING=[]）。
- M1/M2/M3/M4/M5 回歸：皆 TEST_RESULT fail=0；主場景 headless 啟動 exit 0。
- 字型四步：1掃描 scripts/scenes/project.godot 788字元重建子集；2 SAVE_ERR=0、.tres 475,905→544,033 bytes 時間更新；3 has_char MISSING=[]；4 部署版 index.pck 複查 PENDING（尚無 repo/部署）。
- xvfb opengl3 渲染截圖 docs/m6_screenshot.png：第三人稱機甲與 Boss 泰坦可見、血條/搖桿/戰鬥按鈕中文正常無豆腐字（修正主 UI 疊加與提示重疊後重截驗證）。
- 未實測：手機瀏覽器實機觸控、Web 部署；機甲多人 M7 PENDING。

## M7 機甲多人 MOCK + 排行榜測試（2026-12-17，MOCK）
- godot --headless --script tests/test_m7.gd：54 PASS / 0 FAIL（機甲未啟動拒絕、房間 2-4 台與真人數邊界、AI 補位與座位種類、本機座位用機甲模組數值與 Mech ID、Boss 依台數縮放、護盾核心減半與破壞解除、炮塔破壞降攻、已破壞部位拒絕、70% 召喚/35% 狂暴、斷線接管/重連 snapshot/AI 補位不可斷線、本機斷線 AI 接管打完整場、結算獎勵與 run_id 防重複不重複發獎、AI 不計獎勵、snapshot JSON、結算上榜名次、排行榜三榜種子排序/提交最佳分保留/場次累計/負分與超上限拒絕/賽季結算重置、存檔 roundtrip、M7 UI 開啟、字型 has_char MISSING=[]）。
- M1-M6 回歸：皆 TEST_RESULT fail=0。
- 字型四步：1掃描 scripts/scenes/project.godot 835字元重建子集；2 SAVE_ERR=0、.tres 544,033→582,173 bytes 時間更新；3 has_char MISSING=[]；4 部署版 index.pck 複查 PENDING（尚無 repo/部署）。
- xvfb opengl3 渲染截圖 docs/m7_screenshot.png：MOCK 明示、房間台數/真人數/排行榜入口中文正常無豆腐字。
- 未實測：手機實機、Web 部署；正式多人/排行榜/付費 PENDING（營運規劃見 docs/M7_OPERATIONS_PLAN.md，未部署未付費）。

## M8（2026-12-17）
tests/test_m8.gd 37 PASS / 0 FAIL（七掛載、機器人/機甲/Boss mesh 細節量與發光節點、換色高亮保留、裝備細節同步、3D 舞台 6 單位列陣/攻擊治療演出/擊破倒地、特效工廠建立與自動釋放、主場景全息環微塵吊架燈、字型 has_char）。M1-M7 回歸全 fail=0，主場景 headless exit 0。截圖 docs/m8_screenshot.png、m8_battle_screenshot.png、m8_mech_screenshot.png（xvfb opengl3 實渲染目視確認：機庫全息環與分層裝甲、戰鬥舞台雙方列陣、機甲戰鬥格線場景與傷害數字；首版核心環方向錯誤與面板遮舞台已修正重截）。字型四步：掃描 889 字元重建子集、SAVE_ERR=0、.tres 582,173→630,641 bytes、has_char MISSING=[]，部署版 index.pck 複查見部署紀錄。
M8 部署驗證：遠端 commit 0cdfcad，Actions 部署後網站 HTTP 200，index.pck 702,840→780,032 bytes；下載部署版 index.pck 以 --main-pack 載入字型，887 字元 has_char MISSING=[]，字型四步全過。

## M9 測試（2026-12-17，LOCAL）
- Blender 4.5.16 生成 GLB：robot 1,146,444 bytes/10,936 tris、mech 928,200/10,384、boss 855,008/8,968；PBR 貼圖像素驗證（albedo 均值 216、normal 均值約 128/127/252）。
- tests/test_m9.gd：45 PASS / 0 FAIL（GLB 存在載入、缺檔回 null、七掛載點與位置、命名節點、面朝 +z、PBR albedo/normal/roughness/metallic 貼圖、換色高亮、多實例材質獨立、機甲/Boss 節點、主場景、字型 has_char）。
- M1-M8 回歸：全 TEST_RESULT fail=0（M8 mesh 門檻依合併後數量調整）。
- 字型四步：1掃描 899 字元重建子集；2 SAVE_ERR=0、.tres 637,457 bytes；3 has_char MISSING=[]；4 部署版 index.pck 複查見部署紀錄。
- xvfb opengl3 截圖 docs/m9_screenshot.png、m9_battle_screenshot.png、m9_mech_screenshot.png 目視確認顏色與面板細節（首版貼圖全黑因 colorspace 設定清空像素，已修正重產）。
- 未實測：手機實機 FPS（GLB 約 3 萬三角面+貼圖）、CI Blender 生成（需使用者貼新版 workflow）。

## M11 立繪（2026-12-18）
test_m11 14 PASS（四立繪512解碼、單位對應、機庫掛載、特寫切換、字型）；M1-M10回歸全 fail=0；截圖目視機庫/戰鬥對話立繪正常。

## M12（2026-12-18）
- test_m12：24 PASS / 0 FAIL（工坊元件節點17項、mesh 165、主場景掛載、全息旋轉、吊鉤搖晃、字型）。
- M1-M11 回歸全 TEST_RESULT fail=0。截圖 docs/m12_screenshot.png 目視確認等角工坊。
