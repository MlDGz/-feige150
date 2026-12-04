# CarWithin · Honda Adaptive

> **This repository is a fork of [xmz28/CarWithin](https://github.com/xmz28/CarWithin) v1.0.6**, adding Honda motorcycle dashboard mirroring.
>
> - Author: **gcjer** ｜ Douyin: **贝贝南瓜狗**
> - Bundle ID: `com.gcjer.CarWithinWuyang`
> - Version: **1.0.13 (build 28)**
> - Upstream: https://github.com/xmz28/CarWithin

[English](README.en.md) · **简体中文**

[![Platform: iOS 16.0+](https://img.shields.io/badge/iOS-16.0%2B-blue)](#download--install) [![Release](https://img.shields.io/github/v/release/gcjer/CarWithin-wuyang?label=release)](https://github.com/gcjer/CarWithin-wuyang/releases/latest)

CarWithin starts, displays and mirrors CarPlay on the same iPhone. With this fork you can see and control your iPhone's CarPlay apps on a Honda motorcycle dashboard.

This fork focuses on **Honda dashboards**: Wuyang-Honda, Sundiro Honda, and other units speaking the same PXC / EasyConn protocol.

## Verified dashboards

All Wuyang-Honda and Sundiro Honda models that ship phone mirroring are supported. Confirmed on real bikes:

| Brand | Models | Touch |
|---|---|---|
| Wuyang-Honda | NWF, NWT, NWG | — |
| Wuyang-Honda | **NWZ** | ✅ touchscreen |
| Sundiro Honda | 小拉 (Xiaola), 大拉 (Dala) | — |
| Sundiro Honda | NS150ES, NS150XC | — |
| Sundiro Honda | SDH-C6FD90 / SDH-CNFDN | — |

Other PXC / EasyConn dashboards generally work too — the size is read from the dashboard report, so no per-model config is needed.

## What this fork adds

| Capability | Detail |
|---|---|
| **Dashboard mirroring** | PXC / EasyConn (TCP 10920 / 10921 / 10922 + probe 10930) |
| **Adaptive size** | Reply follows the dashboard report; rendering uses the learned size |
| **Touch dashboards** | Units such as NWZ150 accept taps and swipes directly |
| **Day / night** | Dashboard night state switches CarPlay appearance |
| **Network adaptive** | Empty dashboard IP falls back to the gateway on your subnet |
| **Honda by default** | Fresh install starts with the Honda output selected |

### Dashboard protocol

- The app listens and probes `DASHBOARD_IP:10930`
- The dashboard connects back to `10922` (control) / `10921` (media) / `10920` (video)
- Media negotiation reports the dashboard resolution (NWF125: `480×638`, NWZ150: `816×480`)
- The app pushes H.264 frames as the dashboard requests them

**Size learning**: after the first successful connection the app remembers that dashboard's resolution (per HUID), so later launches need no scaling.

### Touch

Touch-capable dashboards send command `32` on the media channel:

```
u16 action (1=down, 2/3=move) + u16 x + u16 y + u16 reserved + u32 timestamp + 6B padding
```

Coordinates are normalized and forwarded to CarPlay's HID channel — the same path used by the browser and CarLife outputs. A finger is released after 50 ms without events; repeated `action=1` within 100 ms counts once (prevents `a` becoming `aa`).

### Day / night

Control command `0x10200` carries JSON:

```json
{"night": true}
```

The app switches CarPlay to dark appearance accordingly.

### Fixes

- Accept `fps=0` in media negotiation (dashboard leaves the rate to the phone)
- Prepend 8 zero bytes to the first H.264 frame
- Reply `+1` to unknown control commands (missing replies drop the link in 10–11 s)
- Resend the last frame when the encoder fails (`-12903`) so the screen never goes black
- `CVPixelBufferPool` + per-frame `autoreleasepool` (fixes a 5-minute jetsam crash)
- Re-resolve the local IP before every reconnect (no more endless `49` after refuelling)

## Download & install

- Download `CarWithin-honda-adaptive-1.0.8.ipa` from [Releases](https://github.com/gcjer/CarWithin-wuyang/releases/latest)
- Sideload with Sideloadly / AltStore — **the MFi accessory identity is already bundled**, no manual injection needed
- Requires iOS / iPadOS 16.0 – 18.x, arm64. **iOS 26 is currently not supported** (the private CarPlay receive path stops working).
- Trust the developer certificate after installing

## Usage (Honda dashboard)

1. Open the dashboard's phone-link / mirroring page and leave it waiting
2. Join the dashboard Wi-Fi on the iPhone (`192.168.0.x` or `192.168.49.x`)
3. Open CarWithin, choose output **本田 → 五羊新大洲本田**
4. Tap **启动本机 CarPlay**
5. Touch the dashboard once the picture appears

**Order matters**: start mirroring first, play Bluetooth audio afterwards. An A2DP route prevents the CarPlay session from establishing.

### When the size looks wrong

The first connection to a new dashboard learns its size. If the aspect ratio or frame rate looks off:

```
画面 → 车机尺寸 → 或自定义: enter the reported resolution (e.g. 816x480)
```

Or after switching dashboards use **画面 → 探测 → 清除学习记录** and reconnect once.

## Known issues

- **iOS 26 is not supported** — the private CarPlay receive path no longer works on iOS 26; please stay on iOS 16–18
- **Some dashboards (e.g. SDH-C6FD90) never request frames** — they wait for the host to push, so the link times out after 10 s
- **First launch after switching dashboards may reuse the old size** — clear the learned size first
- **Bluetooth audio conflicts with mirroring** — start mirroring before playing music
- **Dashboard IP other than `.1` must be entered manually**
- **Some dashboards do not report buttons** — NWF125's ▲▼SET are not sent over PXC

## Other outputs

The upstream features are retained:

- **Browser** — open the LAN page on any device, touches are sent back
- **CarLife** — wireless CarLife head units
- **AirPlay** — experimental
- **Ninebot / Tailing / Zeeho / CFMOTO** dashboards (upstream adapters)

See the upstream documentation for details.

## FAQ

**CarPlay never starts (0x4301 retries, no SETUP)**

The iPhone may still hold a stale pairing for this virtual accessory. Go to **Settings → General → CarPlay → My Cars**, swipe-delete any entry that looks like this app, then tap start again. The test dashboard reappears on the next launch.

**App crashes on launch**
Signing or trust is incomplete. Re-sideload, or trust the certificate under Settings → General → VPN & Device Management.

**Dashboard stuck on connecting**
Make sure the dashboard is on its waiting page, the iPhone is really on the dashboard Wi-Fi, and the IP is correct.

**Low frame rate**
Check whether the render size matches the reported size (画面 → 车机尺寸). A mismatch scales every frame and drops to single-digit fps.

**Touch feels laggy**
Wi-Fi mirroring has an inherent 100–200 ms latency. Wired CarPlay is 20–50 ms.

## How it works & license

The app acts as both the CarPlay sink and the dashboard accessory on one iPhone, re-encoding CarPlay video and pushing it over PXC.

- Upstream: [xmz28/CarWithin](https://github.com/xmz28/CarWithin) (AGPL-3.0)
- License: [AGPL-3.0](LICENSE)
- Uses iOS private APIs; system updates may require re-adaptation

## Author

- GitHub: [gcjer](https://github.com/gcjer)
- Douyin: 贝贝南瓜狗

Please open an [Issue](https://github.com/gcjer/CarWithin-wuyang/issues) with a diagnostics log (exportable from Settings → Diagnostics).
