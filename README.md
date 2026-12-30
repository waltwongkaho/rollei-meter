# RolleiMeter — Rollei 35 估焦相機測光與測距工具

專為 **Rollei 35 / 35 S / 35 T / 35 B**（以及 Minox 35 等估焦旁軸相機）打造的配套工具，同時包含：

1. **手機 Safari 免安裝即時主鏡頭版（PWA，本 repo 根目錄）**
   - 直接開啟 HTTPS 網址即可呼叫 iPhone 後置主鏡頭，使用**即時畫面測光、比例尺測距、陀螺儀傾角地面測距、對數景深尺與底片紀錄簿（匯出 CSV）**。
   - **GitHub Pages 線上實測網址**：https://waltwongkaho.github.io/rollei-meter/
   - 說明文件見 [PWA_README.md](./PWA_README.md)。

2. **原生 iOS SwiftUI 版（`ios/` 資料夾）**
   - 專為無 LiDAR 的 **基本版 iPhone 18** 設計完整免 LiDAR 測距引擎（**主焦點 `AF lensPosition` 3 點校準**、ARKit 平面投射、雙點視差三角測距、傾角與比例尺）+ **AVFoundation 硬體級 EV 測光**。
   - **免 Mac 雲端編譯 `.ipa`**：每次推送 `ios/` 更新或手動觸發 **Actions → Build iOS (.ipa)**，GitHub Actions 會自動使用 `macos-latest` 跑完單元測試並產出 `RolleiMeter-unsigned-ipa` 下載檔。
   - 下載解壓取得 `RolleiMeter.ipa` 後，可用 **Sideloadly**（Windows/Mac）、**AltStore** 或 **SideStore** 搭配免費 Apple ID 側載到你的 iPhone（免費帳號每 7 天自動續簽）。
   - Mac 本機開發說明見 [ios/README.md](./ios/README.md)。
