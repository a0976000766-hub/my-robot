# 存檔系統

經 LocalStorageAdapter 存取。成功存檔 saveVersion 遞增；schemaVersion 供遷移。讀取做完整性檢查；寫入先寫暫存鍵驗證後才覆蓋主鍵，失敗不覆蓋有效資料。支援重置、匯出 JSON、匯入（驗證格式後才套用）。重整後恢復上次存檔。未來以同一介面擴充雲端 adapter；M1 無正式登入/雲端同步。
