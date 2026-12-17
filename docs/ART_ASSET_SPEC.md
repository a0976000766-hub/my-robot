# 美術資產
風格統一高品質科幻，低模程序化先行逐步替換自製模組。
來源優先：Kenney CC0、Poly Haven CC0、ambientCG/KayKit逐包確認、Quaternius逐包保存授權頁確認、OpenGameArt只CC0（CC-BY署名、避GPL/SA）。
每資產記錄來源/授權/版本/修改。模型面數/貼圖控制手機效能，GLB，統一材質色票，七核心掛載點命名 mount_head/torso/arm_l/arm_r/leg_l/leg_r/backpack/shoulder。
機庫2/2.5D+3D展示，戰鬥策略，機甲第三人稱。

## M8 程序化美術升級（2026-12-17，LOCAL）
統一美術語言：深藍機庫 + 青色發光飾條 + 橘色點綴；裝甲一律分層（主板+斜切下緣+發光飾條+刻線，art_kit.armor_plate），關節深色、金屬關節軸、發光核心/面甲為視覺焦點。所有模型程序化生成、無外部資產授權問題；正式手作 GLB 模型與 PBR 貼圖仍 PENDING，替換時保留七掛載點與命名節點（CoreGlow/EyeGlow/ThrusterFlame 等）。效能：單機機器人約百餘 mesh、CPUParticles 短命特效、OmniLight 僅少數，手機 Web 可負荷（實機 FPS 待使用者驗證）。

## M11 立繪（2026-12-18）
來源：Muse內建免費圖片生成，原創設計（白藍紅主角機、深藍短髮駕駛員、綠白友軍機、黑紅敵指揮機），非版權角色。2x2圖集裁切為512x512 WebP（q82，合計約185KB），base64內嵌portraits_data.gd，portraits.gd解碼快取。修改：裁切/壓縮/內嵌。
