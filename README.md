# 苍洱开放世界 · CangEr Open World

Android 上的 3D 写实向开放世界原型。第三人称探索、驾驶、昼夜循环，
由 GitHub Actions 自动导出签名 ARM64 APK 并发布 Release。

## 拿来主义：本项目由什么组成

不手搓引擎，全部站在现成开源项目与公开资产上：

| 组成 | 来源 | 许可 |
|---|---|---|
| 玩法底图（玩家/武器/NPC/载具/城市/触屏 UI/存档/昼夜） | [ShivamKR12/GTA-Mobile](https://github.com/ShivamKR12/GTA-Mobile) | MIT（见 `LICENCE.txt`） |
| 引擎 | Godot 4.4.1-stable，Mobile (Vulkan) 渲染器 | MIT |
| 程序化城市扩展 | 上游 `Scripts/city_generator.gd`（`@tool` 生成器），加运行时种子扩展 | MIT |
| HDRI 天光 | 上游自带的 `addons/scene_texture/StinsonBeach.hdr`（HDRI Haven / Poly Haven 系，CC0） | CC0 |
| CI 导出 | [firebelley/godot-export](https://github.com/firebelley/godot-export) v8.0.0 | 见上游 |
| 发版 | [release-please](https://github.com/googleapis/release-please-action) v5.0.2 | Apache-2.0 |

## 写实渲染升级

在底图基础上改了 `Scripts/simple_day_night.gd`：

- `PanoramaSkyMaterial` + HDRI 全景做天光（IBL），替代纯色程序化天空
- ACES 色调映射、随昼夜联动的曝光与暖色低角度太阳
- 远景雾（雾色/密度随昼夜变化）遮盖世界边界、增强空气透视
- 默认开启动态阴影（选项菜单可在低端机关闭）
- 一天 10 分钟（上游 60 秒），配街道灯全局 shader uniform

## 开放世界扩展

- 上游静态城市保持不动，`scenes/Main.tscn` 追加 `City Expansion` 节点，
  运行时按固定种子调用现成 `city_generator.gd` 生成 20×20 格扩展城区
- 世界边界从约 90×60m 扩到约 295×210m，可行走/驾驶区域显著增大
- 遮挡剔除、ETC2/ASTC 贴图压缩、ARM64 单架构导出保持不变

## 移动端帧预算（按距离/按状态激活）

原型最大的隐患不是画质而是"全量常驻"：扩展城区一次性实例化 20×20 网格、
全部挂进场景树常驻渲染列表；零能量的月光仍跑一套方向光阴影；昼夜每帧
写 Environment 与全局 shader uniform；10 个 NPC 无论多远都在推进动画树与导航。

| 细节 | 做法 | 参数 |
|---|---|---|
| 城区距离剔除 | 统一 `_attach()` 挂载点，递归给 `GeometryInstance3D` 设 `visibility_range_end` | 170 m，滞后 20 m |
| 剔除与阴影配套 | 阴影最大距离必须小于剔除距离，末端交给雾 | 80 m 阴影 / 白天雾 0.0018 |
| 方向光阴影 | 默认 PSSM 4 splits 是官方最慢模式，改 2 splits；月光不投阴影 | `SHADOW_PARALLEL_2_SPLITS` |
| 零能量灯 | Godot 不剔除 `energy=0` 的灯，写实天空下显式 `visible=false` | 见 Godot #56633 |
| 昼夜更新节流 | 日月旋转逐帧，光照/环境/全局 uniform 写入降频；开局立即应用一次 | 0.1 s（10 Hz） |
| 远处 NPC LOD | 超出半径冻结 `AnimationTree` 与 `NavigationAgent3D`，低频唤醒 | 70 m / 0.5 s 检查 |

两个必须分清的路径：默认写实天空（HDRI）不依赖灯光槽位，可以安全隐藏日月；
选项菜单切到风格化天空时 `sky.gdshader` 靠 `LIGHT0/LIGHT1_ENABLED` 画日月，
因此该分支保持两灯常驻可见，只关闭无意义的阴影 pass。

`scripts/ci/check_perf_budget.py` 把这些不变量（含 `shadow < city_cull`、
节流频率、编辑器生成不受剔除影响）做成 CI 门禁；`ci.yml` 还会用 headless
真跑主场景 120 帧，让城市生成与昼夜/NPC 初始化实际执行一遍。

## 存档与设置的持久化闭环

上一轮解决"跑得动"，这一轮解决"存得住、切得动"。逐个把看得见但没接通的功能补成闭环：

| 原缺陷 | 修法 |
|---|---|
| 存档写 `res://save.tres`，导出后 `res://` 是 PCK 只读路径，手机上金钱/武器/位置全丢 | 改为 `user://save.cfg` + `ConfigFile`（导出后唯一可写位置），带 `SAVE_VERSION` |
| `.tres` 可内嵌 GDScript 子资源，从玩家可写目录 `load()` 会执行 `_init()` | 不用 `ResourceSaver`/`ResourceLoader` 做玩家存档 |
| `save_game()` 写 `total_money`（累计收入），`load_game()` 却当余额读回 | 余额与累计收入分别持久化 |
| 读档走 `buy_weapon()` 恢复武器，等于把买过的武器再扣一次钱 | 加 `free` 参数，读档恢复不扣款 |
| 读档不刷新 HUD、落点可能卡进几何体或掉出地图 | `add_money(0)` 刷新 + `clamp_position()` 钳回世界边界 |
| 音量滑块只写 `settings.cfg`，从未碰过音频总线 | `AudioServer` 主总线 + `linear_to_db()`，0 显式静音，拖动实时试听 |
| 选项菜单改阴影/天空只落盘，要重启才生效 | `settings_changed` 信号，昼夜脚本订阅；切天空重建 sky material 并重算灯可见性 |

`scripts/ci/check_persistence.py` 把这些不变量做成门禁，`tests/save_roundtrip.gd` 在 CI 里
真实写一次再读一次，验证 `Vector3` / `Array[String]` 的往返与边界钳制——不是只看代码长得对。

## 跑起来

- 桌面：Godot 4.4.1-stable 导入 `project.godot`，渲染器选 Mobile，F5
- 手机：从 Releases 直接下载 `.apk`，Android 9+ / ARM64，`adb install -r`
- 操作：左侧虚拟摇杆移动，右侧按钮跳跃/攻击/驾驶，选项菜单可切阴影与天空风格

## CI / 发版体系（2026 方案）

| 工作流 | 作用 |
|---|---|
| `ci.yml` | actionlint + zizmor 审工作流；版本一致性；Godot headless 导入与 GDScript 解析 |
| `android.yml` | 每次 `main` 推送导出签名 APK，上传 14 天 artifact；手动 dispatch 可补挂到指定 release |
| `release.yml` | release-please 维护 Release PR/CHANGELOG/tag；合并后建 **draft**、挂 APK、再发布 |

维护约定：

- 所有第三方 Action 固定到完整 commit SHA，配 Dependabot（`github-actions` 周更 + 7 天 cooldown）自动提更新
- workflow 级 `permissions: {}` 兜底，按 job 最小授权；`concurrency` 与 `timeout-minutes` 全覆盖
- Conventional Commits 驱动版本与 CHANGELOG；`version.txt` 由 release-please 的 `simple` 策略直接管理，
  `export_presets.cfg` 通过 `extra-files` 的 `x-release-please-start-version` 注释块同步（Godot 只忽略整行 `;` 注释）
- `scripts/ci/sync_version.py` 在每次构建前把 `version/name` 与 `version/code`（commit 计数）写入导出预设，
  CI 里以 `--check` 做严格一致性门禁，`--check-format` 兜底校验 semver 格式
- 签名 keystore 以 GitHub Actions secret 持久化，所有版本签名一致；`version/code` 单调递增，可直接覆盖安装
- 发布顺序是 draft → 上传资产 → 发布，配合仓库的 **immutable releases**：已发布版本的 tag 与资产不可改
- CODEOWNERS、issue/PR 模板、贡献指南、安全策略、pre-commit 钩子齐备

## 许可

上游代码与资产按 `LICENCE.txt`（MIT，Copyright (c) 2023 Manik Sharma）保留声明；
新增代码同样以 MIT 提供。CC0 素材可自由商用，无需署名。
CI keystore 仅存在于 Actions secret，不作为发布资产分发。
