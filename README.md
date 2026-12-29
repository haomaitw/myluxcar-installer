<p align="center"><img src="docs/images/banner.png" alt="MyLuxCar 電腦安裝程式" width="100%"></p>

<p align="center">
<a href="https://github.com/haomaitw/myluxcar-installer/archive/refs/heads/main.zip"><b>下載安裝程式</b></a>　・　
<a href="#安裝步驟"><b>安裝步驟</b></a>　・　
<a href="#更新"><b>更新</b></a>　・　
<a href="#還原原廠介面"><b>還原原廠</b></a>　・　
<a href="#常見狀況"><b>常見狀況</b></a>　・　
<a href="https://github.com/haomaitw/myluxcar-community"><b>社群</b></a>
</p>

以電腦將 MyLuxCar 個人化介面安裝至車機。程式會自動取得正式版檔案、驗證簽章後直接傳入車機，不需另外下載或保存安裝包。

<img src="docs/images/flow.png" alt="準備、接線、下載、檢查連線、安裝、完成" width="100%">

> **目前狀態**：安裝程式已於 Windows 與 macOS 以模擬車機完成測試，仍在蒐集實車安裝結果。安裝前請先閱讀[注意事項](#注意事項)，完成後歡迎以[測試表單](https://github.com/haomaitw/myluxcar-community/issues/new/choose)回報。

## 適用範圍

| 項目 | 需求 |
|---|---|
| 車機 | 型號 HA200，且**已開啟電腦連線（ADB）** |
| 電腦 | Windows 10／11，或 macOS 12 以上（Apple 晶片與 Intel 皆可） |
| 傳輸線 | USB **A to A**，具資料傳輸功能；電腦僅有 USB-C 時，另備 USB-C 轉 USB-A 轉接頭 |
| 網路 | 電腦可連上網路，下載量約 60 MB |

## 安裝步驟

### 1. 準備

<img src="docs/images/step-1-prepare.png" alt="A to A 傳輸線、電腦、車輛停妥於 P 檔、網路" width="100%">

安裝期間請保持上電與 P 檔，不要換檔或下電。

### 2. 接上 A to A 傳輸線

一端接電腦，另一端接車機具資料傳輸功能的 USB 連接埠。

<img src="docs/images/step-2-cable.png" alt="電腦以 USB A to A 傳輸線連接車機" width="100%">

車機詢問是否允許連線時，請按「允許」。

<img src="docs/images/step-2-allow.png" alt="於車機畫面按允許" width="100%">

### 3. 下載並解壓縮

按本頁上方的「下載安裝程式」，或依下圖操作，再將檔案**完整解壓縮**。請勿直接在壓縮檔視窗內開啟。

<img src="docs/images/step-3-download.png" alt="按 Code，再按 Download ZIP" width="100%">

### 4. 檢查連線

此步驟不會變更車機。

| Windows | macOS |
|---|---|
| 連按兩下 `Windows-檢查連線.bat` | 開啟 `Mac-檢查連線.command` |

<img src="docs/images/step-4-check.png" alt="顯示連線與車機檢查皆通過" width="100%">

電腦尚未安裝 ADB 時，程式會自 Google 官方網站取得，不需自行輸入指令。

<details>
<summary><b>首次開啟遭系統阻擋時</b></summary>

- **Windows**：出現「Windows 已保護您的電腦」時，按「其他資訊」→「仍要執行」。
- **macOS**：至「系統設定 → 隱私權與安全性」，於頁面下方按「仍要打開」；或開啟「終端機」，輸入 `bash `（含空格），將 `tools/install-mac.sh` 拖入視窗後，再輸入一個空格與 `check`，按 Enter 執行檢查。安裝時省略 `check` 即可。

</details>

### 5. 安裝

| Windows | macOS |
|---|---|
| 連按兩下 `Windows-安裝.bat` | 開啟 `Mac-安裝.command` |

<img src="docs/images/step-5-install.png" alt="安裝進度，完成後顯示可以拔除傳輸線" width="100%">

- 顯示 **[4/4] 車機安裝中** 之後即可拔除傳輸線，車機會自行完成。
- 傳送途中若傳輸線鬆脫，重新接妥後再執行一次；已傳送的檔案不會重傳。
- 安裝若未成功，車機會自動恢復安裝前的狀態。

### 6. 完成

<img src="docs/images/step-6-done.png" alt="安裝完成後的車機首頁與儀表" width="100%">

手機 App：[iPhone](https://apps.apple.com/tw/app/myluxcar/id6838695106)、[Android](https://myluxcar.howard.taipei)。詳細操作見[使用說明書](https://myluxcar.howard.taipei/manual)。

## 更新

後續版本不需再接電腦。

| 項目 | 說明 |
|---|---|
| 手動檢查 | 個人化設定 › 系統 › 軟體更新 |
| 安裝時機 | P 檔手動安裝，或同意後於下電時自動安裝 |
| 設定與個人內容 | 更新後保留 |
| 更新後異常 | 自動退回上一版 |

## 還原原廠介面

接上傳輸線後，執行 `Windows-還原原廠.bat` 或 `Mac-還原原廠.command`，依提示輸入 `YES`。

<img src="docs/images/restore.png" alt="還原原廠介面的畫面" width="100%">

完成後請重新啟動車機。還原會移除本介面與其設定，原廠軟體不受影響。建議回原廠保養或更新原廠系統前先行還原。

## 常見狀況

| 訊息 | 處理方式 |
|---|---|
| 找不到適用的車機 | 確認車輛已上電；更換具資料傳輸功能的 A to A 線或另一個 USB 連接埠；確認車機已開啟電腦連線 |
| 車機尚未允許這台電腦連線 | 於車機畫面按「允許」後重新執行 |
| 請將車輛停妥並排入 P 檔 | 安裝僅能於 P 檔進行 |
| 車機比公開版本新 | 車機已是較新版本，不需安裝 |
| 無法取得安裝清單，或檔案無法完整下載 | 確認電腦網路；使用公司網路或 VPN 時，請改用一般家用網路或手機熱點後重新執行 |
| 安裝清單未通過簽章驗證 | 請勿繼續，重新下載本程式後再試 |
| 安裝未完成，車機已自動恢復原狀 | 桌面會產生安裝紀錄（不含車牌、車身號碼、位置與密碼），可於 [Issues](../../issues) 描述狀況；請勿公開張貼個人資料 |

更多說明見[常見問題](https://github.com/haomaitw/myluxcar-community/blob/main/docs/常見問題.md)。

## 運作方式與開放範圍

```
取得安裝清單 → 驗證簽章 → 逐檔下載並核對 SHA-256 → 傳入車機後立即刪除暫存 → 車機自行安裝
```

- 清單以 ECDSA P-256 簽署，公開金鑰為 `tools/release-key.pem`；清單或任一檔案遭更動，程式即停止。
- 安裝程式採 MIT 授權，可自行檢視其執行內容。
- 個人化介面本身**不屬於開放原始碼**；車輛模型以加密形式提供。本倉庫不含安裝包、金鑰或車輛模型。
- 圖片、MyLuxCar 名稱與標誌不在授權範圍。

參與方式見 [CONTRIBUTING](CONTRIBUTING.md)，安全問題見 [SECURITY](SECURITY.md)。

## 注意事項

- 本專案為獨立開發，與車輛製造商無任何關係；各商標屬其所有人。
- 安裝不變更車機系統分割區，亦不控制轉向、煞車或高壓電池。
- 請於安全地點停妥車輛後操作。安裝可能影響原廠保固認定，請自行評估。
