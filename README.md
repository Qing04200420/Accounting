# 安心記帳

一個以 Flutter 開發的本機優先個人記帳工具。

## 第一版功能

- 本機自動儲存，重新開啟後保留資料
- 現金、銀行、信用卡與電子支付帳戶
- 收入、支出、退款與帳戶間轉帳
- 自訂收支分類
- 信用卡結帳日、繳款日與欠款管理
- 每月分類預算、80% 警示與超支提示
- 定期帳單、逾期提示與信用卡繳款
- 月收支、淨資產與分類支出分析
- CSV 備份與還原
- 多證券戶、台股／ETF／海外標的持倉
- 買進、賣出、現金股利、股票股利與其他費用
- 移動加權平均成本、已實現／未實現損益與總報酬
- 台股手續費與交易稅估算，支援實際金額覆寫
- 證券戶綁定交割帳戶，並記錄買賣交割日
- 證交所 OpenAPI 上市股票／ETF 收盤價同步，進入投資頁每 6 小時自動檢查

## 啟動

```powershell
cd D:\Accounting\expense_tracker
D:\flutter\flutter\bin\flutter.bat pub get
powershell -ExecutionPolicy Bypass -File .\tool\run_web.ps1
```

證交所 OpenAPI 沒有提供瀏覽器 CORS 標頭，因此 Chrome 版由
`tool\run_web.ps1` 同時啟動本機代理與 Flutter；關閉 Flutter 後代理也會自動停止。
Android、iOS 與桌面版會直接連線到證交所，不需要代理。

投資頁的「更新收盤價」只會更新證交所上市標的。上櫃股票不在這個 API
資料集內，查無代號時會保留原本手動價格。

## 測試

```powershell
D:\flutter\flutter\bin\flutter.bat test
```

CSV 備份位於右上角選單的「資料與備份」。備份內容會複製到剪貼簿，請另存為 `.csv` 檔案。
