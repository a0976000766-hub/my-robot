# 免費資源可用性實測與授權記錄（2026-12-18）

原則：免費優先；不能用的不宣稱可用。以下皆為當日實際下載/API 測試結果。

| 資源 | 實測結果 | 授權 | 可否直接用 |
|---|---|---|---|
| Kenney | ✅ 下載 Space Kit zip 成功（6.68MB，1702 檔，含 GLB 與 License.txt；需瀏覽器 UA/Referer，裸 curl 會被擋） | CC0（包內 License.txt 明載，商用可、免標註、勿用 Kenney logo） | ✅ 可 |
| Poly Haven | ✅ 官方 API（免金鑰，需自報 User-Agent）搜尋+下載 metal_plate 1K 四張 PBR 圖成功 | 全站 CC0，商用可、免標註（網站禁止爬蟲，請用 API） | ✅ 可 |
| ambientCG | ✅ API 查詢 + 下載 MetalPlates013 1K-JPG zip 成功（7.0MB，含 Color/NormalGL/Roughness/Metalness） | CC0 1.0，商用可、免標註 | ✅ 可 |
| OpenGameArt | ✅ 下載 CC0 素材檔成功（eyelander.png，568 bytes） | **逐素材不同**（CC0/CC-BY/GPL 混雜），下載前必須逐一確認該素材授權；優先只用 CC0 | ⚠️ 逐一確認後可 |
| Sketchfab | ⚠️ 搜尋/授權 metadata 免登入可查（實測 CC0 機器人模型授權欄位）；**下載回 HTTP 401**，需 Sketchfab 帳號登入/OAuth token | 逐模型不同（CC0/CC-BY/NC/Standard…），CC-BY 需標註作者+來源 | ❌ 目前無帳號，不能下載；有帳號後逐模型確認授權才可用 |

## 本專案實際使用記錄
- **M18 新B型「重裝突擊」裝甲細節貼圖**：ambientCG `MetalPlates013`（CC0）
  - 來源：https://ambientcg.com/view?id=MetalPlates013
  - 處理：Color 去色提亮作細節乘算層、NormalGL/Roughness/Metalness 縮至 512px，
    以 base64 JSON 存 `tools/blender/textures/metal_detail_b64.json`（CI 可重建）
  - 授權：CC0 1.0 Universal，商用可、免標註
- B型模型本身為 Blender 程序化自製（`tools/blender/build_models.py` build_robot_b），無外部模型。
- C型為 Tripo 免費版生成：公開、**非商用**，僅造型測試，正式上架前須移除或取得授權。
- 字型 Noto Sans CJK TC（OFL），見 `assets/fonts/PROVENANCE.md`。
