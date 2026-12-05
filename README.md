# CarWithin

> 通用 CarPlay 接收与投屏 App。当前版本 **1.2.21（构建 64）**。

- 包名：`com.dabaodejian.CarWithinFeige150`
- 当前输出：飞戈 150 Pro 仪表、局域网浏览器
- 仪表协议：Erya · H.264 · 480×640 · 30 FPS
- 图标大小：预设档位或 60–400 mm 自定义物理宽度

## 使用

1. 车机仪表打开「手机互联 / 投屏」页面，保持等待状态。
2. iPhone 加入车机 Wi-Fi。
3. 打开 CarWithin，选择「飞戈 150 Pro」或「浏览器」。
4. 点「启动 CarPlay」。

## 1.2.21

- App 名称恢复为 CarWithin，移除专属品牌文案。
- 移除 App 内 GitHub 仓库、检查更新和版本记录入口，不再自动检查更新。
- 移除界面中的本田品牌文案，保留通用 PXC 仪表兼容逻辑。
- 图标大小新增「自定义」，支持 60–400 mm 物理宽度滑块。
- 浏览器按屏幕设置图标大小时，也支持手动输入自定义宽度。
- 保留此前稳定的无线 CarPlay 回连、AirPlay 公钥、H.264 校验和与 Erya 输出修复。

## 构建

GitHub Actions 使用 macOS 15 Intel 构建未签名 arm64 IPA：

1. `swift test -c release --disable-sandbox`
2. `bash Tools/test_motorcycle.sh`
3. `python3 Tools/generate_project.py`
4. `xcodebuild -project TDSCarKit.xcodeproj -scheme TDSCarKit -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO`

IPA 未签名，安装时需使用 Sideloadly、AltStore 等自签工具并完成开发者信任。

## 许可

本项目基于上游 CarWithin 的 AGPL-3.0 实现思路二次定制；协议、许可声明和第三方声明保留在 `LICENSE`、`THIRD_PARTY_NOTICES.txt`、`LICENSES` 及各 `App/*-LICENSE.txt` 中。
