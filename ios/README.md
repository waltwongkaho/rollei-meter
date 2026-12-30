# RolleiMeter — Rollei 35 估焦相機專用測光＋免 LiDAR 測距 iOS App

專為 **Rollei 35 / 35 S / 35 T / 35 B**（以及 Minox 35 等估焦旁軸相機）打造的原生 SwiftUI 工具 App，特別針對**無 LiDAR 掃描儀的基本版 iPhone（包含基本版 iPhone 18）**設計 4 種實用的免硬體深度測距引擎，幫助你在 **f/2.8 / f/3.5 大光圈近距離拍攝**時快速取得可靠的焦距、景深範圍與 EV 曝光參數。

---

## 核心特色

1. **AVFoundation 實時硬體測光 + Match-Needle 指針**
   - 直接讀取 iPhone 相機硬體曝光參數計算 `EV₁₀₀ = log₂(N² / t) - log₂(ISO / 100)`，並結合 Y 平面亮度取樣支援 **點測光／中央重點／平均測光**。
   - 支援 **Rollei 35 真實機械檔位**：
     - **Rollei 35 S / SE**：Sonnar 40mm `f/2.8–f/22`、`1/2–1/500s + B`
     - **Rollei 35 / T / TE**：Tessar 40mm `f/3.5–f/22`、`1/2–1/500s + B`
     - **Rollei 35 B / LED**：Triotar 40mm `f/3.5–f/22`、`1/30–1/500s`
     - **Minox 35 GT / GL**：35mm `f/2.8–f/16`
   - 內建經典 **Rollei 追針（Match-Needle）偏差尺**、曝光鎖定、曝光補償與 `40mm` 手震安全快門警示（`< 1/30s`）。

2. **專為基本版 iPhone（無 LiDAR）打造的 4 種測距模式**
   | 模式 | 最佳距離 | 原理 | 適用場景 |
   | --- | --- | --- | --- |
   | **AF 鏡片測距** | `0.9–3.5 m` | 讀取 `AVCaptureDevice.lensPosition`，套用一次性 3–4 點捲尺校準的 `1/d` 線性回歸曲線 | **大光圈近距人像／街拍靜物首選**（單手一按即測） |
   | **AR 平面測距** | `0.9–6.0 m` | ARKit World Tracking 視覺慣性平面／特徵點射線投射（**不需 LiDAR**） | 桌面、牆面、地板交界、環境建築 |
   | **雙點視差測距** | `1.0–10 m` | 鎖定 A 點 → 橫移約 15–25cm → 鎖定 B 點，計算 3D 雙射線交點三角測距 | 懸空招牌、無平面背景、半空主體 |
   | **傾角地面測距** | `1.5–15 m` | CoreMotion 陀螺儀俯角公式 `d = h / tan(θ)` | **極低光／夜晚**（AF 與 AR 失效時仍穩定） |
   | **比例尺測距** | 任意距離 | 可拖曳高度參考框（人頭 `0.24m` / 成人 `1.70m` / 門框 `2.05m`）+ 相機實際 vFOV | 隔玻璃、遠距離、無對焦特徵時快速估算 |

   > *若日後在具備 LiDAR 的 Pro 機型執行，App 會自動偵測並額外啟用 `LiDAR 深度` 模式。*

3. **Rollei 35 鏡筒對數景深尺 + 超焦距警示**
   - 實時顯示清晰景深範圍（`Near – Far`）、總景深公分數、超焦距 `H`，並直接提示「**鏡筒轉至 X.Xm**」。
   - 可切換嚴格彌散圓 **`0.025mm`**（大光圈拍攝更保守）或標準 **`0.030mm`**。
   - 若距離小於 `0.9m` 最近對焦距離，或目前測距誤差大於景深半寬，會即時亮起紅燈警示。

4. **40mm 取景參考框線 + 底片紀錄簿**
   - 在 iPhone 廣角預覽上疊加對應焦段的虛線參考框，輔助構圖。
   - 一鍵記錄每格張數、光圈、快門、EV、距離、景深範圍，支援匯出 **CSV**。

---

## 在 Mac 上編譯並安裝到 iPhone 18

1. 安裝 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（只需一次）：
   ```bash
   brew install xcodegen
   ```
2. 進入專案目錄產生 Xcode 專案：
   ```bash
   cd RolleiMeter
   xcodegen generate
   open RolleiMeter.xcodeproj
   ```
3. 在 Xcode 中：
   - 選取 `RolleiMeter` Target → **Signing & Capabilities** → 勾選 *Automatically manage signing* 並選擇你的 Apple ID / Team（免費個人帳號即可部署到自己的 iPhone，每 7 天續簽一次）。
   - 將 `Bundle Identifier` 改為你的唯一識別碼（例如 `com.yourname.rolleimeter`）。
   - 連接 iPhone 並按 **⌘R** 執行。
4. 執行單元測試（驗證曝光、景深、校準回歸與三角測距數學）：
   - 按 **⌘U** 執行 `RolleiMeterTests/OpticalMathTests.swift`。

> **重要提醒**：此專案在 Linux 環境建立，已完整撰寫 SwiftUI/AVFoundation/ARKit 原始碼與數學驗證，但尚未經過 macOS Xcode 實際編譯。首次在 Xcode 開啟時如有新 SDK 的微調警告，依 Xcode 提示自動修正即可。

---

## 首次使用校準步驟（强烈建議！）

因為 Apple 官方文件明確指出不同 iPhone 單體之間的 `lensPosition` 並不完全一致，建議拿到實機後花 30 秒完成一次性校準：
1. 在「AF 鏡片測距」模式點擊右上方「**校準**」。
2. 用捲尺分別量出手機背面到有紋理目標（例如印刷海報、書櫃、門板）的距離：`0.9m`、`1.5m`、`2.5m`、`4.0m`。
3. 確認對焦穩定後各按一次「採樣」。
4. 看到擬合品質 **`R² ≥ 0.96`** 後按「儲存校準曲線」，之後即永久保存在本機。

### 大光圈（f/2.8）實拍小貼士
- **40mm f/2.8 在 `0.9m` 處景深只有約 `7–8cm`**：這類極近距離建議優先用 **捲尺校準後的 AF 鏡片測距 + 鎖定雙次確認**，或把身體重心微調對準。
- **測光校準**：可將 App 測光結果與另一台信賴的數位相機（或灰卡）比對，在「設定 → 測光表硬體校準偏移」微調 `±0.1 EV` 直到完全一致。
