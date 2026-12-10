import argparse
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path, PurePosixPath
import re
from zipfile import ZIP_DEFLATED, ZipFile


VERSION = "2.89"
HERE = Path(__file__).resolve().parent
PUBLICATION = HERE.parents[1]
GAME_ROOT = PUBLICATION.parent
ARCHIVE_ROOT = GAME_ROOT / "整合包打包归档"
RELEASE_DIR = ARCHIVE_ROOT / f"v{VERSION}"
ROOT = "Defilade-整合mod"
RELEASE_NAME = f"v{VERSION}汉化+修改器+联机大厅+全方面优化-四合一mod.zip"
ENGLISH_NAME = f"Defilade-Community-Mod-Pack-v{VERSION}-English.zip"
ENGLISH_ROOT = "Defilade Community Mod Pack"
AUTHOR_PROFILE = "https://space.bilibili.com/184383277"
ZH_SOURCE = PUBLICATION / "localization/zh-CN/game/Defilade-zh-CN"
LOCALIZATION_ROOT = "Defilade-简体中文汉化"
LOCALIZATION_NAME = f"Defilade-中文汉化-v0.1.212-Windows-适配整合包v{VERSION}.zip"
VEHICLE_SERVICE_ROOT = "Defilade-载具维护mod"
VEHICLE_SERVICE_NAME = "Defilade-载具维护mod-v1.0.zip"
OPENGL_ROOT = "Defilade-OpenGL兼容修复工具"
OPENGL_NAME = f"{OPENGL_ROOT}-v1.0.zip"
CHINA_MODELS = ("99ag", "ztz20", "zbl08ag", "pgz09ag", "scud", "ms2017", "plz05ag", "z10ag")
CHINA_FILES = ("mods/china_armor_preview/main.gd", *(
    f"mods/china_armor_preview/assets/{name}.glb" for name in CHINA_MODELS
))
ZH_FILES = (
    "bootstrap.gd", "built_for.cfg", "overlay_index.json", "settings.cfg", "zh-tools.ps1",
    "zh.gd", "zh_catalog.json", "zh_resources.zip", "avrt_src/avrt.def", "avrt_src/zh_avrt.c",
)
MOD_FILES = {
    "russian-armor": ("russian_armor", ("bmpt.gd", "bmpt.glb", "bmpt-card.png", "bmpt-silhouette.png", "support_vehicle.gd", "himars_round.gd", "d30.glb", "d30-card.png", "d30-silhouette.png", "pantsir.glb", "himars.glb", "himars-card.png", "himars-silhouette.png", "pantsir-card.png", "pantsir-silhouette.png")),
    "lan": ("defilade_lan", ("main.gd", "battle.gd", "allied_opening.gd", "commander_seats.gd", "objective_markers.gd", "join_state.gd", "lobby_state.gd", "battle_pings.gd", "construction_recovery.gd", "construction_rotation.gd", "community_lookout.gd", "central_city.gd", "corridor_field.gd", "net_tune.gd", "native_overlay.gd", "native_overlay.json", "mod.cfg")),
    "ai-grace": ("ai_grace", ("main.gd", "skirmish_tools.gd", "unit_protection.gd", "reinforcements.gd", "mod.cfg", "说明.txt")),
    "ready-strength": ("ready_strength", ("main.gd", "mod.cfg")),
    "vehicle-reverse": ("vehicle_reverse", ("main.gd", "mod.cfg")),
    "vehicle-codex": ("vehicle_codex", ("main.gd", "codex_data.gd", "mod.cfg")),
    "direct-range": ("direct_range", ("main.gd", "fire_priority.gd", "smooth_graphics.gd", "ux_tools.gd", "weapon_balance.gd", "weapon_balance.json", "mod.cfg", "balance.cfg", "ranges.csv")),
    "vehicle-service": ("vehicle_service", ("main.gd", "mod.cfg")),
    "reliable-boarding": ("reliable_boarding", ("main.gd", "mod.cfg")),
    "reliable-attack": ("reliable_attack", ("main.gd", "mod.cfg")),
    "aa-scud-intercept": ("aa_scud_intercept", ("main.gd", "mod.cfg")),
    "base-buffer": ("base_buffer", ("main.gd", "mod.cfg")),
    "sandbox": ("defilade_sandbox", ("main.gd", "mod.cfg")),
}
COMMON_WRAPPERS = {
    "切换中英文.bat": "toggle",
    "稳定模式启动.bat": "safe-launch -NoPause",
    "Vulkan稳定启动-轻量汉化.bat": "vulkan-light -NoPause",
    "Vulkan稳定启动-原版文本.bat": "vulkan-original -NoPause",
}
GRAPHICS_WRAPPERS = {
    "OpenGL兼容模式启动.bat": "opengl-launch -NoPause",
    "解除自动回退OpenGL.bat": "graphics-reset",
    "还原渲染回退配置.bat": "graphics-restore",
}
CHINESE_COMMON = {"切换中英文.bat", "稳定模式启动.bat"}


def group_wrappers(wrappers, common, folder):
    return {name if name in common else f"{folder}/{name}": action for name, action in wrappers.items()}


URL_LINE_RE = re.compile(r"(?m)^[ \t]*(?:作者主页|Author profile|Creator profile)[：:].*https?://\S+.*(?:\r?\n)?")
URL_INLINE_RE = re.compile(r"[ \t·]*https?://\S+[ \t]*")


def strip_urls(raw: bytes) -> bytes:
    text = raw.decode("utf-8", errors="replace")
    text = URL_LINE_RE.sub("", text)
    text = URL_INLINE_RE.sub("", text)
    return text.encode("utf-8")


def read_localization(archive):
    with ZipFile(archive) as source:
        if source.testzip() is not None:
            raise ValueError("汉化原包 ZIP 校验失败")
        roots = [PurePosixPath(name).parts[0] for name in source.namelist()
                 if name.endswith("/game/Defilade-zh-CN/bootstrap.gd")]
        if len(roots) != 1:
            raise ValueError("请指定 v0.1.212 Windows Steam 直启汉化包")
        root = roots[0]
        payload = {name: source.read(f"{root}/game/{name}") for name in ("avrt.dll", "icudt_godot.dat")}
        for name in ZH_FILES:
            path = f"Defilade-zh-CN/{name}"
            payload[path] = source.read(f"{root}/game/{path}")
        if b'version="0.1.212"' not in payload["Defilade-zh-CN/built_for.cfg"]:
            raise ValueError("汉化版本须为 v0.1.212")
        for name in ("bootstrap.gd", "zh.gd", "zh_catalog.json", "zh-tools.ps1", "avrt_src/zh_avrt.c"):
            local_f = ZH_SOURCE / name
            if local_f.is_file():
                payload[f"Defilade-zh-CN/{name}"] = local_f.read_bytes()
        local_avrt = ZH_SOURCE.parent / "avrt.dll"
        if local_avrt.is_file():
            payload["avrt.dll"] = local_avrt.read_bytes()
        # Patched stock scripts preload zh.gd from the overlay in full mode.
        runtime_path = "Defilade-zh-CN/zh.gd"
        overlay_path = "Defilade-zh-CN/zh_resources.zip"
        refreshed = BytesIO()
        with ZipFile(BytesIO(payload[overlay_path])) as old, ZipFile(refreshed, "w", ZIP_DEFLATED) as new:
            for entry in old.infolist():
                data = payload[runtime_path] if entry.filename == runtime_path else old.read(entry)
                new.writestr(entry, data)
        payload[overlay_path] = refreshed.getvalue()
        readme = f"{root}/各组件说明/简体中文汉化.txt"
        if readme not in source.namelist():
            readme = f"{root}/说明.txt"
        return payload, strip_urls(source.read(readme))


HAN = re.compile(r"[\u3400-\u9fff]")
GD_STRING = re.compile(r'"(?:\\.|[^"\\\n])*"')


def english_strings():
    return dict(line.split("\t", 1) for line in (HERE / "en-strings.tsv").read_text(encoding="utf-8").splitlines() if line)


def translate_gd(payload, path, words):
    def replace(match):
        value = match[0][1:-1]
        if not HAN.search(value):
            return match[0]
        if value not in words:
            raise ValueError(f"Missing English text in {path}: {value}")
        return json.dumps(words[value], ensure_ascii=False)

    code = payload.decode("utf-8")
    return "".join(line if line.lstrip().startswith("#") else GD_STRING.sub(replace, line)
                   for line in code.splitlines(keepends=True)).encode("utf-8")


def read_china_update(archive):
    # Read gameplay scripts from this release, independently of the live Steam install.
    with ZipFile(archive) as source:
        update = {path: source.read(path) for path in CHINA_FILES[1:]}
    for name in ("main.gd", "tracked_howitzer.gd"):
        path = f"mods/china_armor_preview/{name}"
        update[path] = (PUBLICATION / "mods/china-armor/game" / path).read_bytes()
    for path in CHINA_FILES[1:]:
        if not update[path].startswith(b"glTF"):
            raise ValueError(f"无效的中国阵营模型 {path}")
    return update


def make_archive(localization, output, edition="bundle", english=False, china_update=None):
    payload, zh_readme = read_localization(localization)
    if payload["avrt.dll"] != (PUBLICATION / "mods/lan/game/avrt.dll").read_bytes():
        raise ValueError("汉化包与联机大厅的共用加载器版本不同")
    docs = {}
    if edition == "vehicle-service":
        payload = {"avrt.dll": payload["avrt.dll"]}
        modules = {"vehicle-service": MOD_FILES["vehicle-service"]}
    elif not english:
        docs["各组件说明/简体中文汉化.txt"] = zh_readme
        modules = MOD_FILES if edition == "bundle" else {}
    else:
        modules = MOD_FILES
        settings = "Defilade-zh-CN/settings.cfg"
        payload[settings] = re.sub(rb"(?m)^enabled\s*=\s*true\b", b"enabled=false", payload[settings], count=1)
    words = english_strings() if english else {}
    update = read_china_update(china_update) if edition == "bundle" else {}
    for module, (folder, files) in modules.items():
        source = PUBLICATION / "mods" / module
        for name in files:
            path = f"mods/{folder}/{name}"
            payload[path] = update[path] if path in update else (source / "game" / path).read_bytes()
            if english and name.endswith(".gd") and module != "vehicle-codex":
                payload[path] = translate_gd(payload[path], path, words)
            if english and name == "说明.txt":
                del payload[path]
        if not english and module != "lan":
            docs[f"各组件说明/{module}.txt"] = (source / "说明.txt").read_bytes()
    if edition == "bundle":
        voice_root = PUBLICATION / "mods/china-armor/game/mods/china_armor_preview"
        for name in ("china_vehicle.gd", "voice_bank.gd", "china_radio.gd", "china_shouts.gd", "assets/voices/manifest.json"):
            payload["mods/china_armor_preview/" + name] = (voice_root / name).read_bytes()
        voice_manifest = json.loads(payload["mods/china_armor_preview/assets/voices/manifest.json"])
        voices = {row["relWav"] for row in voice_manifest}
        if len(voices) != 83 or len(voice_manifest) != 83:
            raise ValueError("Expected 83 distinct China voice recordings")
        for clip in sorted(voices):
            if not re.fullmatch(r"[a-z_]+/[a-z_]+_[0-9]{2}\.wav", clip):
                raise ValueError("Invalid voice path")
            name = "assets/voices/" + clip
            payload["mods/china_armor_preview/" + name] = (voice_root / name).read_bytes()
        for path in CHINA_FILES:
            payload[path] = translate_gd(update[path], path, words) if english and path.endswith(".gd") else update[path]
        howitzer = "mods/china_armor_preview/tracked_howitzer.gd"
        script = (PUBLICATION / "mods/china-armor/game" / howitzer).read_bytes()
        payload[howitzer] = translate_gd(script, howitzer, words) if english else script
        for key in (*CHINA_MODELS, "z20"):
            figure = f"mods/china_armor_preview/assets/silhouettes/{key}.png"
            payload[figure] = (PUBLICATION / "mods/china-armor/game" / figure).read_bytes()
            path = f"mods/china_armor_preview/assets/cards/{key}.png"
            payload[path] = (PUBLICATION / "mods/china-armor/game" / path).read_bytes()
        docs["Unit data/Vehicle cards.png" if english else "各组件说明/载具图标.png"] = (HERE / "Vehicle cards.png").read_bytes()
        docs["Unit data/Vehicle silhouettes.png" if english else "各组件说明/中国载具剪影.png"] = (HERE / "Vehicle silhouettes.png").read_bytes()
        data_name = f"Chinese vehicle stats-v{VERSION}.md" if english else f"中国阵营载具数据-v{VERSION}.md"
        data_folder = "Unit data" if english else "各组件说明"
        report_name = f"Validation-v{VERSION}.md" if english else f"验证报告-v{VERSION}.md"
        docs[report_name] = (HERE / report_name).read_bytes()
        docs[f"{data_folder}/{data_name}"] = (HERE / data_name).read_bytes()
        lobby_path = "mods/defilade_lan/main.gd"
        payload[lobby_path], replaced = re.subn(
            rb'(?m)^const BUNDLE_VERSION := "[^"\r\n]*"', f'const BUNDLE_VERSION := "{VERSION}"'.encode("ascii"), payload[lobby_path]
        )
        if replaced != 1:
            raise ValueError("联机大厅缺少唯一的整合包版本标记")
    manifest = {"version": "1.0" if edition == "vehicle-service" else VERSION, "edition": edition, "files": [
        {"path": path, "sha256": sha256(data).hexdigest()} for path, data in sorted(payload.items())
    ]}
    files = {f"game/{path}": data for path, data in payload.items()} | docs
    files["payload.json"] = json.dumps(manifest, ensure_ascii=False, indent=2).encode("utf-8")
    files["LICENSE.txt"] = (PUBLICATION / "LICENSE.txt").read_bytes()
    if english:
        files["README.txt"] = (HERE / "README-English.txt").read_bytes()
        files["LICENSE-English.txt"] = (HERE / "LICENSE-English.txt").read_bytes()
    elif edition == "vehicle-service":
        files["说明.txt"] = files.pop("各组件说明/vehicle-service.txt")
    else:
        readme = "纯汉化说明.txt" if edition == "localization" else "说明.txt"
        files["说明.txt"] = (HERE / readme).read_bytes()
    subject, mode, root = {
        "bundle": ("整合mod", "", ROOT),
        "localization": ("汉化", " -LocalizationOnly", LOCALIZATION_ROOT),
        "vehicle-service": ("载具维护mod", " -VehicleServiceOnly", VEHICLE_SERVICE_ROOT),
    }[edition]
    wrappers = {f"一键安装{subject}.bat": f"install{mode}",
                f"一键卸载{subject}.bat": f"uninstall{mode}"}
    common = set(wrappers) | CHINESE_COMMON
    tools_folder = "调试工具"
    if edition != "vehicle-service":
        wrappers |= COMMON_WRAPPERS | GRAPHICS_WRAPPERS | {"安装诊断.bat": f"diagnose{mode}"}
    if edition == "bundle":
        wrappers |= {"一键修复整合mod.bat": "repair", "手选游戏目录安装.bat": "install -ChooseGame",
                     "暂停整合包加载器.bat": "pause-loader", "恢复整合包加载器.bat": "resume-loader"}
    if english:
        wrappers = {
            "Install Mod Pack.bat": "install -English",
            "Choose Game Folder and Install.bat": "install -ChooseGame -English",
            "Repair Mod Pack.bat": "repair -English",
            "Pause Mod Loader.bat": "pause-loader -English",
            "Resume Mod Loader.bat": "resume-loader -English",
            "Uninstall Mod Pack.bat": "uninstall -English",
            "Installation Diagnostics.bat": "diagnose -English",
            "Launch OpenGL.bat": "opengl-launch -NoPause",
            "Launch Stable.bat": "safe-launch -NoPause",
            "Clear Renderer Fallback.bat": "graphics-reset",
            "Restore Renderer Fallback.bat": "graphics-restore",
        }
        root = ENGLISH_ROOT
        common = {"Install Mod Pack.bat", "Uninstall Mod Pack.bat", "Launch Stable.bat"}
        tools_folder = "Troubleshooting"
    for name in list(files.keys()):
        if name.endswith((".txt", ".md")):
            files[name] = strip_urls(files[name])
    return write_archive(files, group_wrappers(wrappers, common, tools_folder), output, root, english)


def make_graphics_archive(output):
    files = {"说明.txt": (HERE / "OpenGL说明.txt").read_bytes(),
             "LICENSE.txt": (PUBLICATION / "LICENSE.txt").read_bytes()}
    wrappers = GRAPHICS_WRAPPERS | {"稳定模式启动.bat": COMMON_WRAPPERS["稳定模式启动.bat"]}
    common = {"OpenGL兼容模式启动.bat", "稳定模式启动.bat"}
    return write_archive(files, group_wrappers(wrappers, common, "调试工具"), output, OPENGL_ROOT)


def write_archive(files, wrappers, output, root, english=False):
    installer = (HERE / "bundle-tools.ps1").read_text(encoding="utf-8-sig")
    if english:
        texts = dict(line.split("\t", 1) for line in (HERE / "en-installer.tsv").read_text(encoding="utf-8").splitlines() if line)
        for zh in sorted(texts, key=len, reverse=True):
            installer = installer.replace(zh, texts[zh])
    files["bundle-tools.ps1"] = installer.encode("utf-8-sig")
    for name, action in wrappers.items():
        relative_script = "..\\" * (len(PurePosixPath(name).parts) - 1) + "bundle-tools.ps1"
        files[name] = (
            '@echo off\r\n'
            'setlocal\r\n'
            f'set "DEFI_SCRIPT=%~dp0{relative_script}"\r\n'
            'if not exist "%DEFI_SCRIPT%" (\r\n'
            '  echo Extract the entire ZIP, then run this file from the extracted folder.\r\n'
            '  pause\r\n'
            '  exit /b 2\r\n'
            ')\r\n'
            f'"%SystemRoot%\\System32\\WindowsPowerShell\\v1.0\\powershell.exe" -NoProfile -Sta -ExecutionPolicy Bypass '
            f'-File "%DEFI_SCRIPT%" {action} %*\r\n'
            'set "DEFI_EXIT=%errorlevel%"\r\n'
            'if not "%DEFI_EXIT%"=="0" pause\r\n'
            'exit /b %DEFI_EXIT%\r\n'
        ).encode("ascii")
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_suffix(".zip.tmp")
    with ZipFile(temporary, "w", ZIP_DEFLATED, compresslevel=9) as result:
        for path, contents in sorted(files.items()):
            result.writestr(f"{root}/{path}", contents)
    with ZipFile(temporary) as result:
        if result.testzip() is not None or any(result.read(f"{root}/{path}") != data for path, data in files.items()):
            raise ValueError("整合包写入校验失败")
    temporary.replace(output)
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="生成 Defilade Windows MOD 整合包")
    parser.add_argument("localization", type=Path, help="最新 v0.1.212 Windows 汉化 ZIP")
    parser.add_argument("--china-update", type=Path, required=True, help="中国阵营 v0.20 增量 ZIP")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--localization-output", type=Path, nargs="?", const=RELEASE_DIR / LOCALIZATION_NAME,
                        help="同时导出兼容整合包的纯汉化 ZIP")
    parser.add_argument("--vehicle-service-output", type=Path, nargs="?", const=ARCHIVE_ROOT / "独立组件" / VEHICLE_SERVICE_NAME,
                        help="同时导出载具维护 MOD ZIP")
    parser.add_argument("--opengl-output", type=Path, nargs="?", const=ARCHIVE_ROOT / "独立组件" / OPENGL_NAME,
                        help="同时导出独立 OpenGL 兼容工具 ZIP")
    parser.add_argument("--english-output", type=Path, nargs="?", const=RELEASE_DIR / ENGLISH_NAME,
                        help="同时导出英文整合包")
    args = parser.parse_args()
    print(make_archive(args.localization, args.output or (RELEASE_DIR / RELEASE_NAME), china_update=args.china_update).resolve())
    if args.localization_output:
        print(make_archive(args.localization, args.localization_output, edition="localization").resolve())
    if args.vehicle_service_output:
        print(make_archive(args.localization, args.vehicle_service_output, edition="vehicle-service").resolve())
    if args.opengl_output:
        print(make_graphics_archive(args.opengl_output).resolve())
    if args.english_output:
        print(make_archive(args.localization, args.english_output, english=True, china_update=args.china_update).resolve())
