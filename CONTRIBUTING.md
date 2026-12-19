# 贡献指南

## 技术栈

- Godot 4.4.1-stable，Mobile (Vulkan) 渲染器
- GDScript，Android ARM64 导出
- GitHub Actions 负责 lint、导入检查、打包与发版

## 本地起步

1. 安装 Godot 4.4.1-stable，用「导入」打开本目录的 `project.godot`。
2. 首次打开会自动导入 `City/`、`Characters/` 等 glTF/FBX 资源并生成 `.godot/`（已忽略）。
3. 编辑器右上角确认渲染器为 **Mobile**，按 F5 运行主场景。

## 提交规范

使用 Conventional Commits，PR 标题即提交标题：

| 前缀 | 效果 |
|---|---|
| `feat:` | 新功能，触发版本递增 |
| `fix:` | 修复，触发 patch |
| `perf:` / `refactor:` / `docs:` / `ci:` | 不触发发版 |
| `feat!:` / `BREAKING CHANGE:` | 破坏性变更 |

合并到 `main` 后 release-please 自动维护 Release PR（版本、CHANGELOG、tag）；
合并 Release PR 后流程为：建 draft release → 构建并挂载 APK → 发布（仓库已启用 immutable releases）。
`version.txt` 是版本真相来源（release-please `simple` 策略管理）；`export_presets.cfg` 的
`version/name` 由注释块注解同步进 Release PR，`version/code` 由 `scripts/ci/sync_version.py` 按 commit 计数在构建时写入。

CI 除 actionlint / zizmor / Godot 导入外，还有两道静态门禁：`scripts/ci/check_perf_budget.py`
校验移动端帧预算不变量，`scripts/ci/check_persistence.py` 校验存档路径/音量落地/设置热更新；
另有两个实跑：headless 主场景 120 帧，以及 `tests/save_roundtrip.gd` 的真实存档写读往返。
改渲染、生成、NPC、存档或设置相关脚本时请一并跑这些检查。
签名 keystore 存放在 Actions secret `ANDROID_KEYSTORE_BASE64`，本地导出如需签名请自行放置
`release.keystore` / `debug.keystore`（已 gitignore）。

## 校验

```bash
actionlint
zizmor --offline .github/workflows/
godot --headless --path . --editor --quit
```

CI 里对应 `workflow-lint` 与 `project-check` 两个 job。

## 素材与许可

优先复用 MIT / Apache-2.0 开源项目与 CC0 素材，新增素材必须能说明来源与许可。
上游项目与自带素材的版权声明见 `LICENCE.txt` 与 `README.md`。
