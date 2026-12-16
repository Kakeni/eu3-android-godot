#!/usr/bin/env python3
"""Extrae y convierte musica y efectos originales de EU3 (solo lectura) a OGG ligero para Android."""
import os
import subprocess
import sys
from pathlib import Path
from PIL import Image

EU3_ROOT = Path(__file__).resolve().parents[2]
GODOT_DIR = Path(__file__).resolve().parents[1] / "godot"
MUSIC_OUT = GODOT_DIR / "audio" / "music"
SFX_OUT = GODOT_DIR / "audio" / "sfx"
ASSETS_DIR = GODOT_DIR / "assets"

# Pistas iconicas del juego base (convertidas a OGG ligero 64 kbps para mantener el APK compacto)
MUSIC_TRACKS = [
    ("conquistador_maintheme.mp3", "main_theme.ogg"),
    ("chooseyourpath.mp3", "choose_your_path.ogg"),
    ("einekleinecourtmusik.mp3", "court_musik.ogg"),
    ("mareatlanticum.mp3", "mare_atlanticum.ogg"),
    ("emperoroftheselands.mp3", "emperor_lands.ogg"),
    ("mood_asongformerchants.mp3", "song_for_merchants.ogg"),
]

# Efectos clave de interfaz y simulacion
SFX_MAP = {
    "click": "click.wav",
    "button": "button_pressed.wav",
    "close": "close_window.wav",
    "country_select": "country_select.wav",
    "army_move": "army_move.wav",
    "navy_move": "navy_move.wav",
    "battle_start": "battle_event_cannon1.wav",
    "siege_won": "battle_event_swordhit1.wav",
    "declare_war": "declarewar.wav",
    "peace_signed": "diplomaticsuccess.wav",
    "event_popup": "events_general.wav",
    "send_merchant": "moneyin.wav",
    "send_colonist": "colonisationsuccess.wav",
    "build_done": "build_building.wav",
    "tech_up": "techadvance.wav",
    "revolt": "revolt.wav",
}


def convert_ogg(src: Path, dst: Path, bitrate: str, max_sec: int = 0) -> bool:
    if not src.exists():
        print("WARN falta fuente:", src)
        return False
    cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", str(src)]
    if max_sec > 0:
        cmd += ["-t", str(max_sec)]
    cmd += ["-c:a", "libvorbis", "-b:a", bitrate, "-ar", "44100", str(dst)]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print("ERR ffmpeg", src.name, r.stderr)
        return False
    return True


def extract_icon() -> None:
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    out_icon = ASSETS_DIR / "icon.png"
    # Buscar icono local de EU3 o fallback a escudo historico
    candidates = [
        EU3_ROOT / "eu3.ico",
        EU3_ROOT / "gfx" / "interface" / "icon_hre.tga",
        EU3_ROOT / "gfx" / "flags" / "swe.tga",
        EU3_ROOT / "gfx" / "flags" / "cas.tga",
    ]
    for cand in candidates:
        if cand.exists():
            try:
                im = Image.open(cand).convert("RGBA")
                im = im.resize((256, 256), Image.LANCZOS)
                im.save(out_icon)
                print("Icono generado desde", cand.name, "->", out_icon)
                return
            except Exception as e:
                print("Aviso icono", cand.name, e)


def main() -> int:
    MUSIC_OUT.mkdir(parents=True, exist_ok=True)
    SFX_OUT.mkdir(parents=True, exist_ok=True)

    m_ok = 0
    for src_name, dst_name in MUSIC_TRACKS:
        if convert_ogg(EU3_ROOT / "music" / src_name, MUSIC_OUT / dst_name, "64k"):
            m_ok += 1

    s_ok = 0
    for key, src_name in SFX_MAP.items():
        if convert_ogg(EU3_ROOT / "sound" / src_name, SFX_OUT / (key + ".ogg"), "80k", max_sec=6):
            s_ok += 1

    extract_icon()

    tot_bytes = sum(p.stat().st_size for p in MUSIC_OUT.glob("*.ogg")) + sum(p.stat().st_size for p in SFX_OUT.glob("*.ogg"))
    print(f"Audio convertido: {m_ok} musicas, {s_ok} SFX ({tot_bytes / (1024*1024):.2f} MB total)")
    return 0 if (m_ok >= 3 and s_ok >= 10) else 1


if __name__ == "__main__":
    sys.exit(main())
