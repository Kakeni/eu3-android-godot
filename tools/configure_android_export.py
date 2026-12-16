#!/usr/bin/env python3
"""Configura las rutas de Java SDK, Android SDK y debug.keystore en los editor_settings de Godot 4."""
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEYSTORE = ROOT / ".tools" / "debug.keystore"
ANDROID_SDK = Path(os.environ.get("LOCALAPPDATA", "")) / "Android" / "Sdk"
JAVA_CANDIDATES = [
    Path(r"C:\Program Files\Eclipse Adoptium\jdk-21.0.6.7-hotspot"),
    Path(os.environ.get("JAVA_HOME", "")),
]


def find_java_home() -> str:
    for c in JAVA_CANDIDATES:
        if str(c) and c.exists():
            return str(c).replace("\\", "/")
    return ""


def main() -> int:
    ed_dir = Path(os.environ["APPDATA"]) / "Godot"
    ed_dir.mkdir(parents=True, exist_ok=True)
    ed_files = sorted(ed_dir.glob("editor_settings-4*.tres"))
    if not ed_files:
        f = ed_dir / "editor_settings-4.7.tres"
        f.write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n', encoding="utf-8")
        ed_files = [f]

    updates = {
        "export/android/java_sdk_path": find_java_home(),
        "export/android/android_sdk_path": str(ANDROID_SDK).replace("\\", "/"),
        "export/android/debug_keystore": str(KEYSTORE).replace("\\", "/"),
        "export/android/debug_keystore_user": "androiddebugkey",
        "export/android/debug_keystore_pass": "android",
    }

    for p in ed_files:
        txt = p.read_text(encoding="utf-8", errors="replace")
        for k, v in updates.items():
            if not v:
                continue
            line = f'{k} = "{v}"'
            if re.search(rf"^{re.escape(k)}\s*=.*$", txt, flags=re.M):
                txt = re.sub(rf"^{re.escape(k)}\s*=.*$", line, txt, flags=re.M)
            else:
                if not txt.endswith("\n"):
                    txt += "\n"
                txt += line + "\n"
        p.write_text(txt, encoding="utf-8")
        print("Configurado:", p)
    return 0


if __name__ == "__main__":
    sys.exit(main())
