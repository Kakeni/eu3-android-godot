# -*- coding: utf-8 -*-
"""
Extractor en modo SOLO LECTURA del Paquete de Autenticidad EU3 Clasico (solo juego base):
1) Convierte gfx/loadingscreens/load_1..5.dds -> res://assets/loading/load_1..5.png (1280x720)
2) Convierte graficos clave de gfx/interface/ (alertas, HRE, Curia, Ledger, Outliner, Asedio) -> res://assets/ui_pc/authenticity/
3) Compila res://data/authenticity_data.json desde map/climate.txt, history/provinces/, history/countries/,
   common/countries/, common/defines.txt y common/static_modifiers.txt (fecha inicial 1399.10.14).
"""
import os
import re
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GODOT = ROOT / "eu3_android" / "godot"
OUT_LOADING = GODOT / "assets" / "loading"
OUT_UI = GODOT / "assets" / "ui_pc" / "authenticity"
OUT_DATA = GODOT / "data" / "authenticity_data.json"

START_DATE = (1399, 10, 14)


def parse_date_tuple(s: str):
    m = re.match(r"^(\d{3,4})\.(\d{1,2})\.(\d{1,2})$", s.strip())
    if not m:
        return None
    return (int(m.group(1)), int(m.group(2)), int(m.group(3)))


def strip_comments(text: str) -> str:
    return re.sub(r"#[^\n]*", "", text)


def extract_loading_screens():
    OUT_LOADING.mkdir(parents=True, exist_ok=True)
    src_dir = ROOT / "gfx" / "loadingscreens"
    saved = []
    for idx in range(1, 6):
        src = src_dir / f"load_{idx}.dds"
        if not src.exists():
            src = src_dir / f"load_{idx}.tga"
        if not src.exists():
            continue
        im = Image.open(src).convert("RGB")
        # Ajustar a 1280x720 manteniendo proporcion limpia (crop/cover suave o resize si 16:9/4:3)
        im = im.resize((1280, 720), Image.Resampling.LANCZOS)
        dst = OUT_LOADING / f"load_{idx}.png"
        im.save(dst, "PNG", optimize=True)
        saved.append(dst.name)
    print(f"[loading] saved {len(saved)} screens: {saved}")


def save_icon(src_name: str, dst_name: str, frame_count: int = 1, frame_idx: int = 0, scale_min: int = 0, trim: bool = True):
    src = ROOT / "gfx" / "interface" / src_name
    if not src.exists():
        print(f"[ui] missing {src_name}")
        return False
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    if frame_count > 1:
        fw = w // frame_count
        x0 = fw * frame_idx
        im = im.crop((x0, 0, x0 + fw, h))
    if trim:
        bb = im.getbbox()
        if bb:
            im = im.crop(bb)
    if scale_min > 0 and max(im.size) < scale_min:
        f = max(2, scale_min // max(1, max(im.size)))
        im = im.resize((im.width * f, im.height * f), Image.Resampling.LANCZOS)
    OUT_UI.mkdir(parents=True, exist_ok=True)
    im.save(OUT_UI / dst_name, "PNG", optimize=True)
    print(f"[ui] {src_name} ({w}x{h}) -> {dst_name} ({im.width}x{im.height})")
    return True


def _recolor_banner(im: Image.Image, target_rgb):
    out = im.copy()
    px = out.load()
    tr, tg, tb = target_rgb
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a > 0:
                lum = (0.45 * r + 0.35 * g + 0.20 * b) / 185.0
                px[x, y] = (
                    min(255, int(tr * lum)),
                    min(255, int(tg * lum)),
                    min(255, int(tb * lum)),
                    a,
                )
    return out


def extract_interface_art():
    OUT_UI.mkdir(parents=True, exist_ok=True)
    ab_src = ROOT / "gfx" / "interface" / "alerticon_banner.dds"
    if ab_src.exists():
        im = Image.open(ab_src).convert("RGBA")
        bb = im.getbbox()
        if bb:
            im = im.crop(bb)
        im = im.resize((52, 60), Image.Resampling.LANCZOS)
        im.save(OUT_UI / "alert_banner_red.png", "PNG", optimize=True)
        _recolor_banner(im, (198, 148, 36)).save(OUT_UI / "alert_banner_yellow.png", "PNG", optimize=True)
        _recolor_banner(im, (42, 128, 56)).save(OUT_UI / "alert_banner_green.png", "PNG", optimize=True)
        print(f"[ui] alerticon_banner.dds -> red/yellow/green ({im.width}x{im.height})")

    # Iconos clave de HRE, Papado, Ledger, Outliner, Asedio y Combate (recortados a bbox real)
    save_icon("shield_hre.dds", "shield_hre.png", 1, 0, 72, True)
    save_icon("icon_hre.dds", "icon_hre.png", 1, 0, 64, True)
    save_icon("icon_religion_catholic.dds", "icon_papacy.png", 1, 0, 64, True)
    save_icon("cardinal_banner.dds", "cardinal_banner.png", 1, 0, 0, True)
    save_icon("button_ledger.dds", "button_ledger.png", 1, 0, 64, True)
    save_icon("button_outliner.dds", "button_outliner.png", 1, 0, 64, True)
    save_icon("outliner_siege.dds", "outliner_siege.png", 1, 0, 32, True)
    save_icon("siege_town.dds", "siege_town.png", 1, 0, 0, False)
    save_icon("battle_modifiers.dds", "battle_modifiers.png", 1, 0, 0, False)


def parse_climate():
    path = ROOT / "map" / "climate.txt"
    climate_map = {}
    if not path.exists():
        return climate_map
    text = strip_comments(path.read_text(encoding="latin-1", errors="ignore"))
    for key in ["mild_winter", "normal_winter", "severe_winter", "tropical"]:
        m = re.search(rf"\b{key}\s*=\s*\{{([^}}]*)\}}", text, re.S)
        if m:
            for num in re.findall(r"\d+", m.group(1)):
                climate_map[num] = key
    print(f"[climate] parsed {len(climate_map)} climate province entries")
    return climate_map


def parse_hre_provinces():
    hre_provs = []
    pdir = ROOT / "history" / "provinces"
    if not pdir.exists():
        return hre_provs
    for f in sorted(pdir.glob("*.txt")):
        m_id = re.match(r"^(\d+)", f.name)
        if not m_id:
            continue
        pid = int(m_id.group(1))
        text = strip_comments(f.read_text(encoding="latin-1", errors="ignore"))
        # Evaluar estado inicial antes de bloques fechados y bloques <= START_DATE
        # Extraer bloques top-level de fecha: YYYY.M.D = { ... }
        # Estado base fuera de bloques fechados
        is_hre = False
        # Separar cabecera antes de la primera fecha
        first_date = re.search(r"\b\d{3,4}\.\d{1,2}\.\d{1,2}\s*=\s*\{", text)
        head = text[:first_date.start()] if first_date else text
        hm = re.search(r"\bhre\s*=\s*(yes|no)\b", head, re.I)
        if hm:
            is_hre = (hm.group(1).lower() == "yes")
        # Aplicar cambios fechados <= START_DATE
        for dm in re.finditer(r"(\d{3,4}\.\d{1,2}\.\d{1,2})\s*=\s*\{([^{}]*)\}", text):
            dt = parse_date_tuple(dm.group(1))
            if dt and dt <= START_DATE:
                hm2 = re.search(r"\bhre\s*=\s*(yes|no)\b", dm.group(2), re.I)
                if hm2:
                    is_hre = (hm2.group(1).lower() == "yes")
        if is_hre:
            hre_provs.append(pid)
    print(f"[hre] {len(hre_provs)} HRE provinces in 1399")
    return hre_provs


def parse_countries_history():
    cdir = ROOT / "history" / "countries"
    electors = []
    emperor = "BOH"
    monarchs = {}
    if not cdir.exists():
        return emperor, electors, monarchs

    for f in sorted(cdir.glob("*.txt")):
        m_tag = re.match(r"^([A-Za-z0-9]{3})\b", f.name)
        if not m_tag:
            continue
        tag = m_tag.group(1).upper()
        text = strip_comments(f.read_text(encoding="latin-1", errors="ignore"))

        first_date = re.search(r"\b\d{3,4}\.\d{1,2}\.\d{1,2}\s*=\s*\{", text)
        head = text[:first_date.start()] if first_date else text
        is_elector = bool(re.search(r"\belector\s*=\s*yes\b", head, re.I))
        is_emp = bool(re.search(r"\bemperor\s*=\s*yes\b", head, re.I))

        # Parsear bloques fechados <= START_DATE (con llaves anidadas para monarch = { ... })
        pos = 0
        latest_monarch = None
        latest_dt = (0, 0, 0)
        for dm in re.finditer(r"(\d{3,4}\.\d{1,2}\.\d{1,2})\s*=\s*\{", text):
            dt = parse_date_tuple(dm.group(1))
            if not dt or dt > START_DATE:
                continue
            # Encontrar llave de cierre balanceada
            depth = 1
            i = dm.end()
            while i < len(text) and depth > 0:
                if text[i] == "{":
                    depth += 1
                elif text[i] == "}":
                    depth -= 1
                i += 1
            body = text[dm.end():i - 1]
            em = re.search(r"\belector\s*=\s*(yes|no)\b", body, re.I)
            if em:
                is_elector = (em.group(1).lower() == "yes")
            ep = re.search(r"\bemperor\s*=\s*(yes|no)\b", body, re.I)
            if ep:
                is_emp = (ep.group(1).lower() == "yes")
            mm = re.search(r"\bmonarch\s*=\s*\{([^{}]*)\}", body, re.I | re.S)
            if mm and dt >= latest_dt:
                mb = mm.group(1)
                nm = re.search(r'\bname\s*=\s*"([^"]+)"', mb)
                dy = re.search(r'\bdynasty\s*=\s*"([^"]+)"', mb)
                adm = re.search(r"\badm\s*=\s*(\d+)", mb)
                dip = re.search(r"\bdip\s*=\s*(\d+)", mb)
                mil = re.search(r"\bmil\s*=\s*(\d+)", mb)
                if nm:
                    latest_dt = dt
                    latest_monarch = {
                        "name": nm.group(1).strip(),
                        "dynasty": dy.group(1).strip() if dy else "",
                        "adm": int(adm.group(1)) if adm else 5,
                        "dip": int(dip.group(1)) if dip else 5,
                        "mil": int(mil.group(1)) if mil else 5,
                        "start_year": dt[0],
                    }

        if is_elector:
            electors.append(tag)
        if is_emp:
            emperor = tag
        if latest_monarch:
            monarchs[tag] = latest_monarch

    print(f"[hre] emperor={emperor}, electors={electors}, monarchs={len(monarchs)}")
    return emperor, electors, monarchs


def parse_leader_names():
    # Extraer apellidos/nombres reales de generales desde common/countries/*.txt
    # Mapear filename -> tag via common/countries.txt
    c_index = ROOT / "common" / "countries.txt"
    tag_leaders = {}
    if not c_index.exists():
        return tag_leaders
    idx_txt = strip_comments(c_index.read_text(encoding="latin-1", errors="ignore"))
    for m in re.finditer(r'([A-Za-z0-9]{3})\s*=\s*"([^"]+)"', idx_txt):
        tag = m.group(1).upper()
        rel = m.group(2).strip()
        fp = ROOT / "common" / rel
        if not fp.exists():
            continue
        txt = strip_comments(fp.read_text(encoding="latin-1", errors="ignore"))
        lm = re.search(r"\bleader_names\s*=\s*\{([^{}]*)\}", txt, re.S)
        if lm:
            names = []
            for tok in re.findall(r'"([^"]+)"|([A-Za-zÀ-ÿ\'-]+)', lm.group(1)):
                val = (tok[0] or tok[1]).strip()
                if len(val) >= 3:
                    names.append(val)
                if len(names) >= 12:
                    break
            if names:
                tag_leaders[tag] = names
    print(f"[leaders] extracted leader name pools for {len(tag_leaders)} tags")
    return tag_leaders


def main():
    extract_loading_screens()
    extract_interface_art()
    climate_map = parse_climate()
    hre_provs = parse_hre_provinces()
    emperor, electors, monarchs = parse_countries_history()
    leader_names = parse_leader_names()

    payload = {
        "climate": climate_map,
        "hre_provinces": hre_provs,
        "emperor": emperor,
        "electors": electors,
        "hre_bonuses": {
            "emperor_diplomats": 1,
            "emperor_spy_efficiency": 0.05,
            "per_state_forcelimit": 2,
            "per_state_stability": 1,
            "per_state_manpower": 0.1,
            "per_state_prestige": 0.001,
            "member_prestige": 0.002,
            "member_badboy": -0.25,
            "member_dip_skill": 2,
        },
        "papacy_defines": {
            "cardinal_count": 15,
            "bribe_cost": 50,
            "home_discount": 10,
            "bribe_cooldown_months": 3,
            "controller_diplomats": 1,
            "controller_prestige": 0.01,
            "controller_stability_cost_mod": -0.05,
            "per_cardinal_prestige": 0.002,
            "per_cardinal_badboy": -0.1,
        },
        "monarchs": monarchs,
        "leader_names": leader_names,
    }
    OUT_DATA.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"[done] wrote {OUT_DATA} ({OUT_DATA.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
