#!/usr/bin/env python3
"""CI gate for the save/settings persistence loop.

Each rule below corresponds to a real defect found in the upstream-based
prototype: a save written to read-only res://, balance/total confusion,
double-charging on load, a volume slider wired to nothing, and settings that
only took effect after a restart.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
FAILS: list = []


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def require(cond: bool, msg: str) -> None:
    if not cond:
        FAILS.append(msg)


def strip_comments(text: str) -> str:
    """Prohibited-pattern checks must look at code, not explanatory comments."""
    return "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("#"))


def main() -> None:
    save = read("Scripts/game_save.gd")
    settings = read("Scripts/global_settings.gd")
    menu = read("Scripts/main_menu.gd")
    day = read("Scripts/simple_day_night.gd")
    all_scripts = strip_comments("\n".join(
        p.read_text(encoding="utf-8")
        for p in (ROOT / "Scripts").glob("*.gd")
    ))

    # 1. Save location / format.
    require('SAVE_PATH := "user://save.cfg"' in save,
            "存档必须落在 user://（导出后唯一可写位置）")
    require("ConfigFile.new()" in save,
            "玩家存档用 ConfigFile，不要在玩家可写目录 load .tres 资源")
    require('ResourceSaver.save' not in all_scripts,
            "ResourceSaver 不适合玩家存档（.tres 可内嵌 GDScript）")
    require('"res://save.tres"' not in all_scripts and "save.tres" not in all_scripts,
            "res:// 在导出后只读，任何 save.tres 写入/读取都会失效")
    require("SAVE_VERSION" in save and '"version"' in save,
            "存档需要版本号，便于后续格式迁移")

    # 2. Balance vs cumulative income; no double charge on load.
    require('cfg.set_value(SECTION, "money", money)' in save
            and 'cfg.set_value(SECTION, "total_money", total_money)' in save,
            "余额与累计收入必须分别持久化")
    require('GameSave.save_state(money, total_money' in read("Scripts/player.gd"),
            "save_game 必须写余额而不是 total_money")
    require("buy_weapon(x, true)" in read("Scripts/player.gd"),
            "读档恢复武器必须走 free 路径，否则重复扣款")
    require("clamp_position" in save,
            "读档落点应钳制到世界边界内，避免卡进几何体/掉出地图")
    require("add_money(0)" in read("Scripts/player.gd"),
            "读档后需刷新 HUD 金额")

    # 3. Volume actually reaches the audio bus.
    require("AudioServer.set_bus_volume_db" in settings
            and "linear_to_db" in settings and "set_bus_mute" in settings,
            "master_volume 必须应用到 Master 总线并处理 0 静音")
    require("apply_master_volume()" in settings,
            "启动时也要应用已保存的音量")
    require("apply_master_volume()" in menu,
            "音量滑块拖动时应实时试听")

    # 4. Setting changes take effect without restarting the scene.
    require("signal settings_changed" in settings
            and "settings_changed.emit()" in settings,
            "设置保存后需要广播变更")
    require("settings_changed.connect(_on_settings_changed)" in day,
            "昼夜/阴影脚本必须订阅设置变更")
    require("func _on_settings_changed" in day
            and "_configure_environment()" in day,
            "切换天空风格时要重建 sky material 并重算灯可见性")

    if FAILS:
        for f in FAILS:
            print("FAIL:", f)
        sys.exit(1)
    print("persistence loop ok: user:// ConfigFile save, volume bus applied, live settings")


if __name__ == "__main__":
    main()
