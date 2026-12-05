# 南方飞戈 CarPlay

> 专属 **南方飞戈 150 Pro** 的 CarPlay 投屏 App。当前版本 **1.2.20（构建 63）**，内置已验收的 1.2.19 无线 CarPlay 回连修复。

- 包名：`com.dabaodejian.CarWithinFeige150`
- 输出：飞戈 150 Pro 仪表、局域网浏览器
- 协议：Erya · H.264 · 480×640 · 30 FPS
- 车机：`192.168.1.1`；画面 `11111`、控制 `11113`、辅助 `11114`
- 仓库：<https://github.com/MlDGz/xmz28>

## 使用

1. 仪表上打开「手机互联 / 投屏」页面，保持等待状态。
2. iPhone 加入车机 Wi-Fi（本机网段通常为 `192.168.1.x`）。
3. 打开「南方飞戈 CarPlay」，当前输出选择「南方飞戈 150 Pro」或「浏览器」。
4. 点「启动南方飞戈 CarPlay」。

浏览器模式用于在局域网内先验证 iPhone 本机 CarPlay、视频编码和触控链路；飞戈仪表模式走 Erya TCP 通道。

## 1.2.20 裁剪范围

- 只保留飞戈 150 Pro 仪表输出和浏览器输出。
- 移除赞赏、收款二维码、赞赏名单、反馈问卷、抖音和作者关注入口。
- 移除电池 / BMS 设置入口与 App 内 BMS 控制器。
- 画中画开启时机默认关闭。
- 保留 1.2.19 的 AirPlay 公钥、H.264 大帧校验和、Erya 会话和车机 H.264 输出修复。

## 构建与校验

GitHub Actions 使用 macOS 15 Intel 构建未签名 arm64 IPA：

1. `swift test -c release --disable-sandbox`
2. `bash Tools/test_motorcycle.sh`
3. `python3 Tools/generate_project.py`
4. `xcodebuild -project TDSCarKit.xcodeproj -scheme TDSCarKit -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO`

构建产物由工作流上传；IPA 未签名，安装时需使用 Sideloadly、AltStore 等自签工具并完成开发者信任。

## 许可

本项目基于上游 CarWithin 的 AGPL-3.0 实现思路二次定制；协议、许可声明和第三方声明保留在 `LICENSE`、`THIRD_PARTY_NOTICES.txt`、`LICENSES` 及各 `App/*-LICENSE.txt` 中。
