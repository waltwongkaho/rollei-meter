# RolleiMeter — Rollei 35 估焦相機測光與測距工具

專為 **Rollei 35 / 35 S / 35 T / 35 B**（以及 Minox 35 等估焦旁軸相機）打造的配套工具，同時包含：

1. **手機 Safari 免安裝即時主鏡頭版（PWA，本 repo 根目錄）**
   - 直接開啟 HTTPS 網址即可呼叫 iPhone 後置主鏡頭，使用**即時畫面測光、比例尺測距、陀螺儀傾角地面測距、對數景深尺與底片紀錄簿（匯出 CSV）**。
   - **GitHub Pages 線上實測網址**：https://waltwongkaho.github.io/rollei-meter/
   - 說明文件見 [PWA_README.md](./PWA_README.md)。

2. **原生 iOS SwiftUI 版（`ios/` 資料夾）**
   - 專為無 LiDAR 的 **基本版 iPhone 18** 設計完整免 LiDAR 測距引擎（`AF lensPosition` 3 點校準、ARKit 平面投射、雙點視差三角測距、傾角與比例尺）+ **AVFoundation 硬體級 EV 測光**。
   - 在 Mac 上安裝 `xcodegen` 後於 `ios/` 執行 `xcodegen generate` 即可開啟 Xcode 專案。說明文件見 [ios/README.md](./ios/README.md)。
