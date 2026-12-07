# 南方飞戈 150 版本生成计划与日志档案

本目录归档 1.2.6–1.2.21 的生成计划、真机日志索引、构建结果和交付信息。
当前稳定版为 **1.2.19（62）**，用户已确认车机实际显示 CarPlay 画面；**1.2.20（63）** 为裁剪版；**1.2.21（64）** 移除 App 专属品牌和更新入口，并新增图标大小自定义。

## 版本索引

| 版本 | 构建 | 提交 | 结果 | 档案 |
|---|---:|---|---|---|
| 1.2.6 | 49 | `ebf084e` | Erya 可持续发送，但 CarPlay 无线状态机仍不完整，不能单独解决出画。 | [1.2.6 计划与日志](1.2.6.md) |
| 1.2.7 | 50 | `a0c095e` | 后续 1.2.13 起以该版本源码为用户确认的 1.2.7 基线。 | [1.2.7 计划与日志](1.2.7.md) |
| 1.2.8 | 51 | `59744c2` | 会话启动请求不再停在旧版 Wi-Fi 配置阶段。 | [1.2.8 计划与日志](1.2.8.md) |
| 1.2.9 | 52 | `0eea83d` | 为后续无线识别与回连修复奠定基础。 | [1.2.9 计划与日志](1.2.9.md) |
| 1.2.10 | 53 | `a11316c` | 已确认 App 内 CarPlay 可以出画，但飞戈车机仍未显示，问题缩小到 Erya 输出与无线回连。 | [1.2.10 计划与日志](1.2.10.md) |
| 1.2.11 | 54 | `上游集成分支（已移出主线）` | 用户明确要求删除 1.0.11 上游集成内容，后续主线回到飞戈专版仓库；该版本不属于当前稳定主线。 | [1.2.11 计划与日志](1.2.11.md) |
| 1.2.12 | 55 | `bfa2c22` | 作为过渡版本，随后由用户指定以 1.2.7 源码为基线重新回补，形成 1.2.13。 | [1.2.12 计划与日志](1.2.12.md) |
| 1.2.13 | 56 | `93c3e76` | 真机确认 no-ACK、占位帧、field4 留空和 MFi 正常，但飞戈仍无真实 CarPlay 控制回连。 | [1.2.13 计划与日志](1.2.13.md) |
| 1.2.14 | 57 | `34d931e` | 首次构建在加密存储代码出现 5 个 Swift 编译错误，修正后第二次构建通过。 | [1.2.14 计划与日志](1.2.14.md) |
| 1.2.15 | 58 | `46788ae` | 三项诊断均生效，但飞戈仍只有自连 TCP，没有真实 CarPlay 回连；浏览器模式可正常出 H.264。 | [1.2.15 计划与日志](1.2.15.md) |
| 1.2.16 | 59 | `740ff2b` | 23:43 默认配置曾成功建立真实控制连接并发送真实 JPEG；后续 A/B 测试中 1.2.16 也只自连，证明后续故障与 H.264 无关。 | [1.2.16 计划与日志](1.2.16.md) |
| 1.2.17 | 60 | `4aa869f` | 构建成功，但真机点击启动后闪退；崩溃定位到 checksum16 的 UInt16 强制转换 trap。 | [1.2.17 计划与日志](1.2.17.md) |
| 1.2.18 | 61 | `773664d` | 闪退修复且构建成功，但真机仍只有 7000 自连，没有真实 CarPlay 回连。 | [1.2.18 计划与日志](1.2.18.md) |
| 1.2.19 | 62 | `85870e7` | 真机确认控制连接、pair-setup、视频 TCP、H.264 解码与 Erya 发送全部正常，用户确认车机已显示 CarPlay 画面。 | [1.2.19 计划与日志](1.2.19.md) |
| 1.2.20 | 63 | `2c8a693` | 在 1.2.19 基础上裁剪为飞戈 150 Pro 专版：只保留飞戈与浏览器输出，移除赞赏、反馈、作者关注和 App 内 BMS，画中画默认关闭；CI 构建通过，待真机验收。 | [1.2.20 计划与日志](1.2.20.md) |
| 1.2.21 | 64 | `b7b4189` | 恢复 CarWithin 名称，移除 App 内 GitHub 更新入口和本田品牌文案；图标大小新增 60–400 mm 自定义；CI 构建通过。 | [1.2.21 计划与日志](1.2.21.md) |
| 1.2.39 | 82 | `40feaf8` | 新增 `carwithin://start` / `carwithin://stop`，支持用时打开、不用时关闭；收到 Erya 停止投屏消息时自动清理会话；真机未验证能避免重启/删车。 | [1.2.39 计划与日志](1.2.39.md) |
| 1.2.40 | 83 | `3edfc19` | 在停止时调用 CarKit `stoppedSessionForHostIdentifier:`，尝试清理 iPhone 残留会话；CI 与 IPA 构建通过，待真机验收。 | [1.2.40 计划与日志](1.2.40.md) |
| 1.2.41 | 84 | `（见本次提交）` | 删除 CarKit 死接口；断开即摘+重连重建 iAP2 端点（端点循环）；新增帧看门狗 10 秒限次自动重启；占位帧节奏 200ms + WIDTH_HEIGHT 心跳放宽。CI 构建通过，待真机验收。 | [1.2.41 计划与日志](1.2.41.md) |

## 日志文件

| 文件 | SHA-256 | 来源 |
|---|---|---|
| [1.2.15-diagnostics.txt](logs/1.2.15-diagnostics.txt) | `b7e9bbf5c72355c73fdf374fab27ee2765471d81e01b5e0fce273efd3cbb47b4` | https://aka.doubaocdn.com/s/VQxSMBir9x |
| [1.2.16-diagnostics.txt](logs/1.2.16-diagnostics.txt) | `bb87efbbe495b841eec1ed04c2414e2071803bd15d0356f2f4387a5825a4bf17` | https://aka.doubaocdn.com/s/zegzdzDU5x |
| [1.2.16-ab-diagnostics.txt](logs/1.2.16-ab-diagnostics.txt) | `75a05f9fb9fcc13bde30471972424c030e92cb2ba6c8c7a6709ebe857b094171` | https://aka.doubaocdn.com/s/j2rSdLdGMe |
| [1.2.17-crash.ips](logs/1.2.17-crash.ips) | `b37102a127efe4c2de70fc350905e5c38989f75c15799cc6977cfad8cba097e2` | https://aka.doubaocdn.com/s/4QDUoDKjnG |
| [1.2.18-diagnostics-initial.txt](logs/1.2.18-diagnostics-initial.txt) | `ece1690a38aae31573e2f95f850d69cc2292e295f6acc4fdde4d89a58602a749` | https://aka.doubaocdn.com/s/kVkLDUUnoX |
| [1.2.18-diagnostics-network-reset.txt](logs/1.2.18-diagnostics-network-reset.txt) | `50a4eef66471250ba1ea13a677e42590fbbde8c030a5f1af86acbee8711dc493` | https://aka.doubaocdn.com/s/096nsbl6an |
| [1.2.18-diagnostics-after-reset.txt](logs/1.2.18-diagnostics-after-reset.txt) | `1ee389e97dffae25e16d1ef28ce44df8c8e491c7ff814a7595e52e335b4e9519` | https://aka.doubaocdn.com/s/QHLSHyiAnx |
| [1.2.19-diagnostics.txt](logs/1.2.19-diagnostics.txt) | `8ebeef2ccca8c0fdd5bfe88c94d0f0c4b414146244b32538a494424c6a633b12` | https://aka.doubaocdn.com/s/rcruhFu4VG |

## 说明

- 1.2.11 来自已移除的上游集成分支，仅保留历史说明。
- 未附日志的早期版本以提交记录和当时验证结论为准。
- 所有密码均未在日志中记录，只记录是否为空和 UTF-8 长度。
- 1.2.17 崩溃报告为 Apple `.ips` 原始文件。
