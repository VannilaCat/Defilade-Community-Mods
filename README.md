> [!IMPORTANT]
> **[Steam 正式版 0.1.287 · 下载 EA.3.18](https://github.com/VannilaCat/Defilade-Community-Mods/releases/tag/v1.0.0-EA.3.18)**　构建 27839213 · 联机协议 39  
> Windows 整合包和纯汉化已支持签名更新。首次解压后运行 1 号安装程序，以后用 8 号入口自动检查并下载适配包。Mac 苹果芯片版仍在测试。  
> [安装与安全公告](https://github.com/VannilaCat/Defilade-Community-Mods/issues/3) · [最新正式发布](https://github.com/VannilaCat/Defilade-Community-Mods/releases/latest)

> [!WARNING]
> 请勿运行评论、私信里的“修复命令”、补丁或第三方更新器。安装无需粘贴 PowerShell 命令，也无需关闭安全软件。

以下为 **Demo 试玩版** 的历史说明，正式版玩家请使用上方下载入口。

<div align="center">

# 🎖️ Defilade Demo 社区整合包 & 简体中文汉化

**《Defilade Demo》一站式社区增强项目：简体中文汉化 · F10 联机大厅 · F8 单人修改器 · 战场沙盒 · 21:9 长廊地图 · 全方位战斗优化**

[![Version](https://img.shields.io/badge/整合包版本-v2.98-d4a84b?style=for-the-badge)](https://github.com/VannilaCat/Defilade-Community-Mods/releases)
[![Game Build](https://img.shields.io/badge/适配游戏-Defilade%20Demo%200.1.212-3b82f6?style=for-the-badge)](https://store.steampowered.com/app/5592220/)
[![LAN Lobby](https://img.shields.io/badge/联机大厅-v0.30%20·%202.98-state12-10b981?style=for-the-badge)](#f10-联机大厅与智能-ai-队友)
[![Platform](https://img.shields.io/badge/平台-Windows%20Steam-6366f1?style=for-the-badge)](#快速安装)
[![License](https://img.shields.io/badge/许可-非商业开源-f59e0b?style=for-the-badge)](LICENSE.txt)

作者：**香草的萌物主（VannilaCat）** · [📺 B 站主页](https://space.bilibili.com/184383277) · [🎮 Steam 商店页](https://store.steampowered.com/app/5592220/)

[✨ 核心亮点](#-核心亮点) · [📦 模块一览](#-模块一览) · [🚀 快速安装](#-快速安装) · [⌨️ 快捷键速查](#️-快捷键速查) · [📝 更新日志](CHANGELOG.md) · [🌐 English](#-english-overview)

</div>

---

> [!IMPORTANT]
> **联机版本要求** 房主与客机均需使用 v2.98（房间版本 2.98-state12）和 Steam 版游戏 v0.1.212。中英文整合包可互通联机。

## ✨ 核心亮点

| 维度 | 亮点内容 |
| :--- | :--- |
| 🌐 **F10 战术联机大厅 (v0.30)** | 支持 **2v2–5v5 双队对抗**和 **4 / 6 / 8 人混战**。双队可分别设置固定运输补给倍率，每个 AI 席位可选原版或改进原版指挥，也可限制载具生产。 |
| 🤖 **深度重构的 AI 队友** | 自动为每座存活基地补齐补给车、主动扩张 2–3 座前线基地（FOB）、建设兵营 / 工厂 / 研究所与雷达呼叫重装；防空车与火炮限额防扎堆、防空随主力前推护航、坦克拉扯风筝与受损回修。 |
| 🗺️ **原创地图** | 钢铁长廊 21:9、双河、沙漠平原与雪地村落，可在 F10 联机大厅、单人遭遇战及沙盒中选择。 |
| 🛠️ **F8 单人修改器 (`v2.8`)** | 备战保护期倒计时、票数 / 补给 / 人力即时调节、单位锁血、**无限火力（全兵种与载具弹药不消耗）**、即时生产、全图去雾、倍速与呼叫增援。 |
| 🧪 **战场沙盒模式** | 已直接集成至**主菜单**与**单人遭遇战选图页**；支持草地试验场、冬季农田、东线村庄、城区巷战与「钢铁长廊 21:9」自由摆兵、测距、变速与复盘。 |
| 🎯 **全方位战斗与画面优化** | 基地/前哨外围红色禁建缓冲圈、防空反导自动拦截飞毛腿/东风-11、步兵可靠登车/登机、右键敌军精准攻击、工兵修车/补驾驶员、载具倒车、武器射程平衡与流畅画质模式。 |

---

## 📦 模块一览

```mermaid
flowchart LR
    Loader["avrt.dll 代理加载器"] --> ZH["简体中文汉化<br/>localization/zh-CN"]
    Loader --> LAN["F10 联机大厅 & AI<br/>mods/lan"]
    Loader --> Trainer["F8 单人修改器<br/>mods/ai-grace"]
    Loader --> Sandbox["战场沙盒<br/>mods/sandbox"]
    Loader --> Combat["战斗与体验优化"]
    Combat --> C1["基地禁建区 base-buffer"]
    Combat --> C2["防空反导 aa-scud-intercept"]
    Combat --> C3["可靠登车 reliable-boarding"]
    Combat --> C4["可靠攻击 reliable-attack"]
    Combat --> C5["载具维护/倒车 service & reverse"]
    Combat --> C6["射程与流畅画质 direct-range"]
```

| 目录 | 模块名称 | 核心功能 |
| :--- | :--- | :--- |
| [`localization/zh-CN`](localization/zh-CN) | 简体中文汉化 | Steam 直启版完整中文词库、自动断行、校验型脚本补丁与 `avrt.dll` 加载器源码 |
| [`mods/lan`](mods/lan) | F10 联机大厅 (`v0.30`) | 多人局域网/虚拟局域网房间、独立 AI 席位设置、升级版 AI 队友、中心城区与「钢铁长廊 21:9」地图、火炮烟幕射击 |
| [`mods/ai-grace`](mods/ai-grace) | F8 单人修改器 (`v2.8`) | 保护期、资源/兵员上限、单位锁血、无限火力、即时生产、呼叫增援、超大东线村庄 |
| [`mods/sandbox`](mods/sandbox) | 战场沙盒 | 主菜单/遭遇战双入口、5 种地形（含 21:9 长廊）、自由摆兵/工事/测距/变速/清场重开 |
| [`mods/base-buffer`](mods/base-buffer) | 基地禁建缓冲圈 | 在基地/FOB/前哨外围显示红色禁建圈，防止贴脸造厂卡死补给车与出兵口 |
| [`mods/aa-scud-intercept`](mods/aa-scud-intercept) | 防空反导拦截 | 防空导弹车与自行高炮自动拦截敌方飞毛腿 / 东风-11 战术导弹（支持联机同步） |
| [`mods/reliable-boarding`](mods/reliable-boarding) | 可靠登车 / 登机 | 修复步兵登车、停机坪登机与悬停索降接人卡死问题 |
| [`mods/reliable-attack`](mods/reliable-attack) | 可靠右键攻击 | 优化敌军步兵/载具/直升机右键判定与攻击准星，解决误判为移动 |
| [`mods/vehicle-service`](mods/vehicle-service) | 载具维护与补员 | 工兵右键维修受损载具及补充缺失驾驶员 |
| [`mods/vehicle-reverse`](mods/vehicle-reverse) | 载具倒车优化 | 改善装甲载具遇险倒车机动体验 |
| [`mods/direct-range`](mods/direct-range) | 射程平衡 & 流畅画质 | 武器射程与数值微调、大场面特效/弹坑/尸体性能优化模式 |
| [`mods/bundle`](mods/bundle) | 四合一整合包构建工具 | 一键生成中文整合包、纯汉化包与英文整合包的 Python / PowerShell 打包脚本 |

---

## 🚀 快速安装

### 方式一：下载已打包好的整合包（推荐普通玩家）
1. 通过 Steam 安装正版 **《Defilade Demo》**。
2. 前往本仓库 [Releases 页面](https://github.com/VannilaCat/Defilade-Community-Mods/releases) 下载最新版整合包并**完整解压**。
3. 确保游戏已完全退出，双击运行解压目录中的 **`安装整合mod.bat`**（或单组件安装脚本）。
4. 直接从 **Steam 启动游戏** 即可生效。

> [!TIP]
> 如果显卡在 Vulkan 下出现画面异常或闪退，可直接使用安装包内附带的 **`稳定模式启动.bat`** 或 **`OpenGL兼容模式启动.bat`**。

### 方式二：从源码自行构建整合包（适合开发者 / 二次修改）
```powershell
python mods/bundle/build.py <汉化包.zip> --china-update <中国阵营模型包.zip> --localization-output --english-output
```
构建产物会自动归档至游戏根目录的 `整合包打包归档/v<版本号>/` 文件夹中。

---

## ⌨️ 快捷键速查

| 按键 / 入口 | 适用场景 | 功能说明 |
| :---: | :--- | :--- |
| **`F10`** | 主菜单 | 打开 / 隐藏联机大厅（支持 UU、蓝盾、Radmin、ZeroTier、Tailscale 等虚拟局域网） |
| **`F8`** | 单人遭遇战 / 单人房主局 | 打开 / 隐藏单人修改器（保护期、锁血、**无限火力**、加补给/人力、增援等） |
| **主菜单 / 选图页「战场沙盒」** | 离线模式 | 直接进入战场沙盒自由测试单位与阵型 |
| **选中火炮 →「烟幕射击」** | 联机大厅对局 | 指定落点发射烟幕弹掩护推进（`Esc` 取消） |

---

<details>
<summary><b>❓ 常见问题与联机排查（点击展开）</b></summary>

- **Q：联机时找不到朋友的房间怎么办？**  
  A：确保双方在同一局域网或同一虚拟局域网组网房间内。房主可在 F10 大厅右上角点击**「复制本机 IP」**发给队友，队友粘贴到输入框点击「加入房间」即可直连（默认端口 `UDP 24650`）。
- **Q：构建需要哪些外部模型？**  
  A：中国阵营的八个 GLB 模型由构建参数单独提供。可从同版中文包的 game 目录选取 mods/china_armor_preview/assets 下八个 GLB，按 mods/ 开头的相对路径压缩。汉化输入可用同版中文包。英文差异文件位于 mods/bundle/english。

T-64 MBT [MAIN BATTLE TANK] by [Muhamad Mirza Arrafi](https://sketchfab.com/3d-models/58321766e5b64399aa2679ca6f6da297), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). 社区调整了材质、比例和动画节点，并制作预览图。
- **Q：游戏更新后 MOD 会失效吗？**  
  A：加载器与核心 MOD 内置版本与文件校验，游戏更新后会自动安全降级或提示版本差异，不会破坏游戏本体文件。

</details>

---

## 📝 更新日志

最新版本为 **v2.98**。[下载中英文整合包和图文更新记录](https://github.com/VannilaCat/Defilade-Community-Mods/releases/tag/v2.98)。本版包含每人一小块地、T-64、装甲重制、沙盒与施工修复。M119、D-30 和 05 式自行榴弹炮在默认遭遇战的最大射程均为 520 米。详见[更新日志](CHANGELOG.md)和[验证报告](mods/bundle/验证报告-v2.98.md)。

👉 查看完整版本历程：[CHANGELOG.md](CHANGELOG.md)

---

## 🌐 English Overview

**Defilade Community Mod Pack (`v2.98`)** is a non-commercial community enhancement suite for *Defilade Demo* (`v0.1.212`, Windows Steam) created by **VannilaCat**:

- **LAN Lobby** (F10, v0.30, room build 2.98-state12). Team and free-for-all matches, independent AI seat settings, and the original Twin Rivers, Desert Plain, Snow Village and Iron Corridor maps.
- **Solo Skirmish Trainer (`F8`, `v2.8`)**: Grace period countdown, tickets/supply/manpower controls, invulnerability, **Infinite Ammo**, instant production, fog toggle, and reinforcements.
- **Battlefield Sandbox**: Accessible from both Main Menu and Skirmish Map Picker, with 5 terrains including the 21:9 corridor.
- **Combat & QoL Suite**: Base no-build clearance rings, AA/Flak Scud interception, reliable infantry boarding & right-click attack, vehicle repair/re-crew & reverse, weapon range balance, and smooth graphics mode.
- **Cross-play**: English and Chinese mod packs (`v2.98`) are fully compatible in multiplayer.

---

## 📄 许可与致谢

**免费非商业重新打包和分享无需询问。转售或其他商业用途须取得作者书面授权。** 分发时请保留署名与许可，修改版请标明改动。详见 [LICENSE.txt](LICENSE.txt)。

本项目为玩家社区作品，与原游戏开发商无官方隶属关系。如遇到问题或有功能建议，欢迎提交 [GitHub Issue](https://github.com/VannilaCat/Defilade-Community-Mods/issues)。
