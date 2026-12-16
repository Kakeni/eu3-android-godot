#!/usr/bin/env python3
"""Preprocesa los datos originales de EU3 a JSON/binarios para el proyecto Godot 4.

Solo LEE archivos del juego. Escribe en eu3_android/godot/data y assets/flags.
"""
import argparse
import csv
import glob
import gzip
import json
import os
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
ENC = "cp1252"
TOKEN_RE = re.compile(r'#[^\n]*|"[^"]*"|[{}=]|[^\s{}=#"]+')
DATE_RE = re.compile(r"^\d+\.\d+\.\d+$")


def read_text(path):
    with open(path, "r", encoding=ENC, errors="replace") as f:
        return f.read()


# ---------------------------------------------------------------- Clausewitz
def tokenize(text):
    return [t for t in TOKEN_RE.findall(text) if not t.startswith("#")]


def parse_block(tokens, i):
    """Devuelve (lista_de_pares, nuevo_i). Bare atoms -> (None, atom)."""
    items = []
    n = len(tokens)
    while i < n:
        t = tokens[i]
        if t == "}":
            return items, i + 1
        if t in ("{", "="):
            i += 1
            continue
        if i + 1 < n and tokens[i + 1] == "=":
            key = t
            i += 2
            if i < n and tokens[i] == "{":
                val, i = parse_block(tokens, i + 1)
                items.append((key, val))
            elif i < n:
                items.append((key, tokens[i].strip('"')))
                i += 1
        else:
            items.append((None, t.strip('"')))
            i += 1
    return items, i


def parse(text):
    items, _ = parse_block(tokenize(text), 0)
    return items


def parse_date(s):
    try:
        y, m, d = (int(x) for x in s.split("."))
        return (y, m, d)
    except Exception:
        return None


# ---------------------------------------------------------------- Localisation
def load_localisation(root):
    loc = {}
    files = sorted(glob.glob(os.path.join(root, "localisation", "*.csv")))
    files.sort(key=lambda p: (os.path.basename(p).lower() != "text.csv", os.path.basename(p).lower()))
    for fp in files:
        for line in read_text(fp).splitlines():
            parts = line.split(";")
            if len(parts) < 2 or not parts[0] or parts[0].startswith("#"):
                continue
            val = parts[5].strip() if len(parts) > 5 and parts[5].strip() else parts[1].strip()
            if val:
                loc[parts[0]] = val
    return loc


def main():
    here = Path(__file__).resolve()
    ap = argparse.ArgumentParser()
    ap.add_argument("--eu3-root", default=str(here.parents[2]))
    ap.add_argument("--out", default=str(here.parents[1] / "godot"))
    ap.add_argument("--date", default=None)
    args = ap.parse_args()
    root = Path(args.eu3_root)
    out = Path(args.out)
    data_dir = out / "data"
    flags_dir = out / "assets" / "flags"
    data_dir.mkdir(parents=True, exist_ok=True)
    flags_dir.mkdir(parents=True, exist_ok=True)
    preview_dir = here.parents[0] / "out"
    preview_dir.mkdir(parents=True, exist_ok=True)

    # --- fecha
    if args.date:
        start = parse_date(args.date)
    else:
        dates = []
        for k, v in parse(read_text(root / "common" / "bookmarks.txt")):
            if k == "bookmark":
                for k2, v2 in v:
                    if k2 == "date":
                        d = parse_date(v2)
                        if d:
                            dates.append(d)
        start = min(dates)
    start_str = "%d.%d.%d" % start
    print("Fecha inicial:", start_str)

    # --- default.map
    dm = read_text(root / "map" / "default.map")
    max_prov = int(re.search(r"max_provinces\s*=\s*(\d+)", dm).group(1))
    m = re.search(r"sea_starts\s*=\s*\{([^}]*)\}", dm)
    sea_ids = {int(x) for x in re.findall(r"\d+", re.sub(r"#[^\n]*", "", m.group(1)))}
    waste_ids = set()
    prov_climate = {}
    climate = read_text(root / "map" / "climate.txt")
    climate_clean = re.sub(r"#[^\n]*", "", climate)
    for cname in ("tropical", "mild_winter", "normal_winter", "severe_winter"):
        mc = re.search(r"\b%s\s*=\s*\{([^}]*)\}" % cname, climate_clean)
        if mc:
            for x in re.findall(r"\d+", mc.group(1)):
                prov_climate[int(x)] = cname
    m = re.search(r"impassable\s*=\s*\{([^}]*)\}", climate_clean)
    if m:
        waste_ids = {int(x) for x in re.findall(r"\d+", m.group(1))}
    print("max_provinces=%d mar=%d wasteland=%d" % (max_prov, len(sea_ids), len(waste_ids)))

    # --- localisation
    loc = load_localisation(str(root))
    print("Entradas de localisation:", len(loc))

    # --- definition.csv
    defs = {}  # id -> (r,g,b,name)
    for line in read_text(root / "map" / "definition.csv").splitlines()[1:]:
        p = line.split(";")
        if len(p) < 4:
            continue
        try:
            pid, r, g, b = (int(p[0]), int(p[1]), int(p[2]), int(p[3]))
        except ValueError:
            continue
        if pid <= 0 or pid >= max_prov:
            continue
        name = p[4].strip() if len(p) > 4 else ""
        defs[pid] = (r, g, b, name)
    print("Provincias en definition.csv (<max):", len(defs))

    # --- provinces.bmp -> ids
    img = Image.open(root / "map" / "provinces.bmp").convert("RGB")
    arr = np.asarray(img)
    h, w = arr.shape[:2]
    keys = (arr[:, :, 0].astype(np.uint32) << 16) | (arr[:, :, 1].astype(np.uint32) << 8) | arr[:, :, 2].astype(np.uint32)
    del arr
    pids_sorted = sorted(defs)
    def_keys = np.array([(defs[p][0] << 16) | (defs[p][1] << 8) | defs[p][2] for p in pids_sorted], dtype=np.uint32)
    order = np.argsort(def_keys)
    sk = def_keys[order]
    sp = np.array(pids_sorted, dtype=np.uint16)[order]
    idx = np.clip(np.searchsorted(sk, keys), 0, len(sk) - 1)
    ids = np.where(sk[idx] == keys, sp[idx], 0).astype(np.uint16)
    unknown = ids == 0
    n_unknown = int(unknown.sum())
    n_unk_colors = len(np.unique(keys[unknown])) if n_unknown else 0
    print("Pixeles desconocidos: %d (%.3f%%), colores distintos: %d" % (n_unknown, 100.0 * n_unknown / ids.size, n_unk_colors))
    del keys

    with open(data_dir / "province_ids.bin.gz", "wb") as f:
        f.write(gzip.compress(ids.astype("<u2").tobytes(), compresslevel=9))

    flat = ids.ravel()
    counts = np.bincount(flat, minlength=max_prov + 1)
    ys, xs = np.divmod(np.arange(flat.size, dtype=np.int64), w)
    sumx = np.bincount(flat, weights=xs, minlength=max_prov + 1)
    sumy = np.bincount(flat, weights=ys, minlength=max_prov + 1)
    del xs, ys
    # bbox
    bbox = {}
    order_idx = np.argsort(flat, kind="stable")
    sorted_ids = flat[order_idx]
    bounds = np.searchsorted(sorted_ids, np.arange(max_prov + 2))
    for pid in defs:
        a, b = bounds[pid], bounds[pid + 1]
        if b > a:
            pos = order_idx[a:b]
            py, px = np.divmod(pos, w)
            bbox[pid] = [int(px.min()), int(py.min()), int(px.max()), int(py.max())]
    del order_idx, sorted_ids

    # --- vecinos por pixeles
    pair_sets = []

    def add_pairs(a, b):
        a = a.ravel().astype(np.int64)
        b = b.ravel().astype(np.int64)
        mask = (a != b) & (a != 0) & (b != 0)
        a, b = a[mask], b[mask]
        lo, hi = np.minimum(a, b), np.maximum(a, b)
        pair_sets.append(np.unique(lo * 4096 + hi))

    add_pairs(ids[:, :-1], ids[:, 1:])
    add_pairs(ids[:-1, :], ids[1:, :])
    add_pairs(ids[:, 0], ids[:, -1])
    allp = np.unique(np.concatenate(pair_sets))
    neighbors = {pid: set() for pid in defs}
    for code in allp:
        a, b = int(code) // 4096, int(code) % 4096
        neighbors[a].add(b)
        neighbors[b].add(a)

    # --- adjacencies.csv
    crossings = {pid: [] for pid in defs}
    with open(root / "map" / "adjacencies.csv", "r", encoding=ENC, errors="replace", newline="") as f:
        rd = csv.reader(f, delimiter=";")
        next(rd, None)
        for row in rd:
            if len(row) < 2:
                continue
            try:
                a, b = int(row[0]), int(row[1])
            except ValueError:
                continue
            typ = row[2].strip() if len(row) > 2 else ""
            try:
                thr = int(row[3])
            except (ValueError, IndexError):
                thr = -1
            if a not in defs or b not in defs:
                continue
            crossings[a].append({"to": b, "type": typ, "through": thr})
            crossings[b].append({"to": a, "type": typ, "through": thr})
            neighbors[a].add(b)
            neighbors[b].add(a)

    # --- paises (common/countries + history/countries)
    hist_countries = {}
    for fp in sorted(glob.glob(str(root / "history" / "countries" / "*.txt"))):
        mm = re.match(r"^([A-Za-z0-9]{3})\b", os.path.basename(fp))
        if mm:
            hist_countries[mm.group(1).upper()] = fp

    countries = {}
    ctext = read_text(root / "common" / "countries.txt")
    tag_files = {}
    for k, v in parse(ctext):
        if k and isinstance(v, str):
            tag_files[k.upper()] = v
    flags_done = 0
    for tag, rel in tag_files.items():
        fp = root / "common" / rel
        color = [128, 128, 128]
        if fp.exists():
            for k, v in parse(read_text(fp)):
                if k == "color" and isinstance(v, list):
                    nums = [int(float(a)) for kk, a in v if kk is None and re.match(r"^-?[\d.]+$", a)]
                    if len(nums) >= 3:
                        color = [max(0, min(255, c)) for c in nums[:3]]
                    break
        POLICY_KEYS = (
            "centralization_decentralization", "aristocracy_plutocracy",
            "serfdom_freesubjects", "innovative_narrowminded",
            "mercantilism_freetrade", "offensive_defensive",
            "land_naval", "quality_quantity",
        )
        c_hist = {"capital": 0, "government": "", "primary_culture": "", "religion": "", "technology_group": "", "policies": {}}
        if tag in hist_countries:
            c_items = parse(read_text(hist_countries[tag]))
            def apply_c(items_list):
                for ck, cv in items_list:
                    if ck is None or isinstance(cv, list):
                        continue
                    if ck == "capital":
                        try:
                            c_hist["capital"] = int(cv)
                        except ValueError:
                            pass
                    elif ck in ("government", "primary_culture", "religion", "technology_group"):
                        c_hist[ck] = cv
                    elif ck in POLICY_KEYS:
                        try:
                            c_hist["policies"][ck] = max(-5, min(5, int(float(cv))))
                        except ValueError:
                            pass
            apply_c(c_items)
            c_dated = []
            for ck, cv in c_items:
                if ck and DATE_RE.match(ck) and isinstance(cv, list):
                    d = parse_date(ck)
                    if d and d <= start:
                        c_dated.append((d, cv))
            c_dated.sort(key=lambda x: x[0])
            for _, cv in c_dated:
                apply_c(cv)
        tga = root / "gfx" / "flags" / (tag.lower() + ".tga")
        flag = None
        if tga.exists():
            try:
                Image.open(tga).convert("RGBA").save(flags_dir / (tag + ".png"))
                flag = "res://assets/flags/%s.png" % tag
                flags_done += 1
            except Exception as e:
                print("Aviso bandera", tag, e)
        countries[tag] = {
            "tag": tag,
            "name": loc.get(tag, tag),
            "color": color,
            "flag": flag,
            "capital": c_hist["capital"],
            "government": c_hist["government"],
            "primary_culture": c_hist["primary_culture"],
            "religion": c_hist["religion"],
            "technology_group": c_hist["technology_group"],
            "policies": c_hist["policies"],
        }
    # Bandera y entrada de rebeldes (REB)
    reb_tga = root / "gfx" / "flags" / "reb.tga"
    reb_flag = None
    if reb_tga.exists():
        try:
            Image.open(reb_tga).convert("RGBA").save(flags_dir / "REB.png")
            reb_flag = "res://assets/flags/REB.png"
        except Exception:
            pass
    countries["REB"] = {
        "tag": "REB",
        "name": loc.get("REB", "Rebeldes"),
        "color": [25, 25, 25],
        "flag": reb_flag,
        "capital": 0,
        "government": "",
        "primary_culture": "",
        "religion": "",
        "technology_group": "western",
        "policies": {},
        "is_rebel": True,
    }
    print("Paises:", len(countries), "banderas convertidas:", flags_done)

    # --- historia de provincias
    hist_files = {}
    for fp in sorted(glob.glob(str(root / "history" / "provinces" / "*.txt"))):
        mm = re.match(r"\s*(\d+)", os.path.basename(fp))
        if not mm:
            continue
        pid = int(mm.group(1))
        if pid in hist_files:
            print("Aviso: historia duplicada para", pid, os.path.basename(fp))
            continue
        hist_files[pid] = fp

    def apply_items(state, items):
        for k, v in items:
            if k is None or isinstance(v, list):
                continue
            if k in ("owner", "controller"):
                state[k] = v.upper()
            elif k == "base_tax":
                try:
                    state[k] = float(v) if "." in v else int(v)
                except ValueError:
                    pass
            elif k in ("culture", "religion", "trade_goods", "capital"):
                state[k] = v
            elif k in ("manpower", "citysize"):
                try:
                    state[k] = float(v) if "." in v else int(v)
                except ValueError:
                    pass
            elif k == "hre":
                state[k] = (v == "yes")
            elif k == "cot":
                state["cot"] = (v == "yes")
            elif k == "add_core":
                if v.upper() not in state["cores"]:
                    state["cores"].append(v.upper())
            elif k == "remove_core":
                if v.upper() in state["cores"]:
                    state["cores"].remove(v.upper())
            elif re.match(r"^fort([1-6])$", k):
                lvl = int(k[4:])
                if v == "yes":
                    state["fort_level"] = max(int(state.get("fort_level", 0)), lvl)
                elif v == "no" and int(state.get("fort_level", 0)) >= lvl:
                    state["fort_level"] = lvl - 1
            elif k == "discovered_by":
                if v not in state["discovered_by"]:
                    state["discovered_by"].append(v)
            elif k == "native_size":
                try:
                    state["native_size"] = int(float(v))
                except ValueError:
                    pass

    states = {}
    for pid, fp in hist_files.items():
        if pid not in defs:
            continue
        items = parse(read_text(fp))
        state = {"cores": [], "discovered_by": []}
        apply_items(state, items)
        dated = []
        for k, v in items:
            if k and DATE_RE.match(k) and isinstance(v, list):
                d = parse_date(k)
                if d and d <= start:
                    dated.append((d, v))
        dated.sort(key=lambda x: x[0])
        for _, v in dated:
            apply_items(state, v)
        if "owner" in state and "controller" not in state:
            state["controller"] = state["owner"]
        states[pid] = state

    # --- terrenos (map/terrain.txt + map/terrain.bmp)
    terrain_cats = {}
    terrain_color_to_cat = {}
    t_txt_path = root / "map" / "terrain.txt"
    if t_txt_path.exists():
        for k, v in parse(read_text(t_txt_path)):
            if k == "categories" and isinstance(v, list):
                for cname, citems in v:
                    if not cname or not isinstance(citems, list):
                        continue
                    cat_obj = {
                        "id": cname,
                        "name": loc.get(cname, cname.replace("_", " ").capitalize()),
                        "defence": 0,
                        "movement_cost": 1.0,
                        "attrition": 0,
                        "supply_limit": 4,
                        "is_water": False,
                    }
                    for ck, cv in citems:
                        if ck == "defence" and isinstance(cv, str):
                            try:
                                cat_obj["defence"] = int(float(cv))
                            except ValueError:
                                pass
                        elif ck == "movement_cost" and isinstance(cv, str):
                            try:
                                cat_obj["movement_cost"] = float(cv)
                            except ValueError:
                                pass
                        elif ck == "attrition" and isinstance(cv, str):
                            try:
                                cat_obj["attrition"] = int(float(cv))
                            except ValueError:
                                pass
                        elif ck == "supply_limit" and isinstance(cv, str):
                            try:
                                cat_obj["supply_limit"] = int(float(cv))
                            except ValueError:
                                pass
                        elif ck == "is_water" and cv == "yes":
                            cat_obj["is_water"] = True
                    terrain_cats[cname] = cat_obj
            elif isinstance(v, list):
                t_type = None
                t_cols = []
                for ck, cv in v:
                    if ck == "type" and isinstance(cv, str):
                        t_type = cv
                    elif ck == "color" and isinstance(cv, list):
                        for _, ci in cv:
                            if isinstance(ci, str) and ci.isdigit():
                                t_cols.append(int(ci))
                if t_type and t_cols:
                    for ci in t_cols:
                        terrain_color_to_cat[ci] = t_type

    prov_terrain = {}
    t_bmp_path = root / "map" / "terrain.bmp"
    if t_bmp_path.exists() and terrain_color_to_cat:
        t_arr = np.asarray(Image.open(t_bmp_path))
        if t_arr.shape[:2] == ids.shape:
            # Map palette index -> category id (int)
            cat_names = sorted(terrain_cats.keys())
            cat_to_idx = {name: i + 1 for i, name in enumerate(cat_names)}
            pal_lut = np.zeros(256, dtype=np.uint8)
            for ci, cname in terrain_color_to_cat.items():
                if 0 <= ci < 256 and cname in cat_to_idx:
                    pal_lut[ci] = cat_to_idx[cname]
            t_cat_map = pal_lut[t_arr]
            land_mask = (ids > 0) & (t_cat_map > 0)
            p_flat = ids[land_mask].astype(np.int64)
            c_flat = t_cat_map[land_mask].astype(np.int64)
            n_cats = len(cat_names) + 1
            # Vectorized dominant terrain per province (excluding ocean/pti/inland_ocean)
            water_or_pti = {cat_to_idx[n] for n in ("ocean", "inland_ocean", "pti") if n in cat_to_idx}
            valid = ~np.isin(c_flat, list(water_or_pti))
            p_v, c_v = p_flat[valid], c_flat[valid]
            pair_counts = np.bincount(p_v * n_cats + c_v, minlength=(max_prov + 1) * n_cats)
            mat = pair_counts.reshape((max_prov + 1, n_cats))
            best_c = mat.argmax(axis=1)
            best_cnt = mat.max(axis=1)
            for pid in defs:
                if best_cnt[pid] > 0 and best_c[pid] > 0:
                    prov_terrain[pid] = cat_names[int(best_c[pid]) - 1]
    print("Terrenos categorizados:", len(terrain_cats), "provincias con terreno:", len(prov_terrain))

    # --- posiciones de puertos desde map/positions.txt
    port_positions = {}
    pos_path = root / "map" / "positions.txt"
    if pos_path.exists():
        for pk, pv in parse(read_text(pos_path)):
            if pk and pk.isdigit() and isinstance(pv, list):
                ppid = int(pk)
                for sk, sv in pv:
                    if sk == "port" and isinstance(sv, list):
                        px = py = None
                        for ck, cv in sv:
                            if ck == "x":
                                try:
                                    px = float(cv)
                                except ValueError:
                                    pass
                            elif ck == "y":
                                try:
                                    py = float(cv)
                                except ValueError:
                                    pass
                        if px is not None and py is not None:
                            port_positions[ppid] = [round(px, 1), round(float(h) - py, 1)]
                        break
    print("Puertos en positions.txt:", len(port_positions))

    # --- tipos y salida
    missing_tags = set()
    provinces = {}
    skipped = []
    for pid in sorted(defs):
        if counts[pid] == 0:
            skipped.append(pid)
            continue
        r, g, b, dname = defs[pid]
        typ = "sea" if pid in sea_ids else ("wasteland" if pid in waste_ids else "land")
        st = states.get(pid, {"cores": [], "discovered_by": []})
        for key in ("owner", "controller"):
            t = st.get(key)
            if t and t not in countries and t != "REB":
                missing_tags.add(t)
        nbs_sorted = sorted(neighbors[pid])
        sea_nbs = [n for n in nbs_sorted if n in sea_ids]
        land_nbs = [n for n in nbs_sorted if n not in sea_ids and n not in waste_ids]
        is_coastal = (typ == "land" and len(sea_nbs) > 0)
        is_open_sea = (typ == "sea" and len(land_nbs) == 0)
        disc_list = st.pop("discovered_by", [])
        provinces[str(pid)] = {
            "id": pid,
            "name": loc.get("PROV%d" % pid) or dname or "Provincia %d" % pid,
            "color": [r, g, b],
            "centroid": [round(float(sumx[pid] / counts[pid]), 1), round(float(sumy[pid] / counts[pid]), 1)],
            "port_pos": port_positions.get(pid) if is_coastal else None,
            "pixels": int(counts[pid]),
            "bbox": bbox.get(pid),
            "type": typ,
            "is_coastal": is_coastal,
            "is_open_sea": is_open_sea,
            "terrain": "ocean" if typ == "sea" else prov_terrain.get(pid, "plains"),
            "climate": prov_climate.get(pid, "temperate"),
            "discovered_by": disc_list,
            "neighbors": nbs_sorted,
            "crossings": crossings[pid],
            "state": st,
        }
    if skipped:
        print("Provincias sin pixeles omitidas:", len(skipped), skipped[:20])
    cultures, religions = {}, {}
    for p in provinces.values():
        c = p["state"].get("culture")
        r_ = p["state"].get("religion")
        if c:
            cultures[c] = loc.get(c, c)
        if r_:
            religions[r_] = loc.get(r_, r_)

    # --- defines.txt (constantes basicas de economia/ejercito/combate/asedio/reclutamiento)
    defines_data = {
        "land_maintenance_factor": 0.3,
        "infantry_cost": 9.0,
        "cavalry_cost": 21.0,
        "artillery_cost": 30.0,
        "infantry_time": 60,
        "cavalry_time": 90,
        "artillery_time": 120,
        "regiment_manpower_cost": 1000,
        "max_manpower_years": 10,
        "reinforce_rate": 0.1,
        "front_line_modifier": 1.0,
        "back_line_modifier": 0.5,
        "garrison_size": 1000,
        "assault_attacker_loss": 1.0,
        "assault_defender_loss": 0.05,
        "assault_dice_modifier": 5,
        "big_ship_cost": 50.0,
        "light_ship_cost": 20.0,
        "galley_cost": 10.0,
        "transport_cost": 12.0,
        "big_ship_time": 365,
        "light_ship_time": 180,
        "galley_time": 180,
        "transport_time": 180,
        "big_ship_maint_factor": 0.08,
        "light_ship_maint_factor": 0.08,
        "galley_maint_factor": 0.03,
        "transport_maint_factor": 0.02,
        "ship_repair_speed": 0.1,
        "colonist_cost": 20.0,
        "colonist_chance": 0.35,
        "colonial_growth": 50,
        "colonial_maintenance_factor": 20.0,
    }
    def_path = root / "common" / "defines.txt"
    if def_path.exists():
        def_txt = read_text(def_path)
        def_patterns = {
            "land_maintenance_factor": r"([\d.]+)\s*#_EDEF_LAND_MAINTENANCE_FACTOR",
            "infantry_cost": r"([\d.]+)\s*#_MDEF_INFANTRY_COST_",
            "cavalry_cost": r"([\d.]+)\s*#_MDEF_CAVALRY_COST_",
            "artillery_cost": r"([\d.]+)\s*#_MDEF_ARTILLERY_COST_",
            "infantry_time": r"([\d.]+)\s*#_MDEF_INFANTRY_TIME_",
            "cavalry_time": r"([\d.]+)\s*#_MDEF_CAVALRY_TIME_",
            "artillery_time": r"([\d.]+)\s*#_MDEF_ARTILLERY_TIME_",
            "max_manpower_years": r"([\d.]+)\s*#_MDEF_MAX_MANPOWER_",
            "reinforce_rate": r"([\d.]+)\s*#\s*Amount of regiment strength reinforced",
            "front_line_modifier": r"([\d.]+)\s*#\s*_MDEF_FRONT_LINE_MODIFIER_",
            "back_line_modifier": r"([\d.]+)\s*#\s*_MDEF_BACK_LINE_MODIFIER_",
            "garrison_size": r"([\d.]+)\s*#GARRISON_SIZE",
            "assault_attacker_loss": r"([\d.]+)\s*#MDEF_ASSAULT_ATTACKER_LOSS_",
            "assault_defender_loss": r"([\d.]+)\s*#_MDEF_ASSAULT_DEFENDER_LOSS_",
            "assault_dice_modifier": r"([\d.]+)\s*#_MDEF_ASSAULT_DICE_MODIFIER_",
            "big_ship_cost": r"([\d.]+)\s*#_MDEF_BIG_SHIP_COST_",
            "light_ship_cost": r"([\d.]+)\s*#_MDEF_LIGHT_SHIP_COST_",
            "galley_cost": r"([\d.]+)\s*#_MDEF_GALLEY_COST_",
            "transport_cost": r"([\d.]+)\s*#_MDEF_TRANSPORT_COST_",
            "big_ship_time": r"([\d.]+)\s*#_MDEF_BIG_SHIP_TIME_",
            "light_ship_time": r"([\d.]+)\s*#_MDEF_LIGHT_SHIP_TIME_",
            "galley_time": r"([\d.]+)\s*#_MDEF_GALLEY_TIME_",
            "transport_time": r"([\d.]+)\s*#_MDEF_TRANSPORT_TIME_",
            "big_ship_maint_factor": r"([\d.]+)\s*#_EDEF_BIG_SHIP_MAINT_FACTOR_",
            "light_ship_maint_factor": r"([\d.]+)\s*#_EDEF_LIGHT_SHIP_MAINT_FACTOR_",
            "galley_maint_factor": r"([\d.]+)\s*#_EDEF_GALLEY_MAINT_FACTOR_",
            "transport_maint_factor": r"([\d.]+)\s*#_EDEF_TRANSPORT_MAINT_FACTOR_",
            "ship_repair_speed": r"([\d.]+)\s*#\s*Ship repair speed",
            "colonist_cost": r"([\d.]+)\s*#_EDEF_COLONIST_COST_",
            "colonist_chance": r"([\d.]+)\s*#_EDEF_COLONIST_CHANCE_",
            "colonial_growth": r"([\d.]+)\s*#\s*_CDEF_COLONIAL_GROWTH_",
            "colonial_maintenance_factor": r"([\d.]+)\s*#_EDEF_COLONIAL_MAINTENANCE_FACTOR_",
        }
        for dk, pat in def_patterns.items():
            dm_val = re.search(pat, def_txt)
            if dm_val:
                val = float(dm_val.group(1))
                defines_data[dk] = int(val) if dk.endswith("_time") or dk in ("garrison_size", "max_manpower_years", "assault_dice_modifier", "colonial_growth") else val

    # --- common/units/*.txt y common/technologies/land.txt (tech <= 3 para 1399)
    units_data = {}
    for fp in sorted(glob.glob(str(root / "common" / "units" / "*.txt"))):
        uid = Path(fp).stem
        uobj = {
            "id": uid,
            "name": loc.get(uid, uid.replace("_", " ").title()),
            "type": "infantry",
            "unit_type": "western",
            "maneuver": 1,
            "offensive_morale": 0,
            "defensive_morale": 0,
            "offensive_fire": 0,
            "defensive_fire": 0,
            "offensive_shock": 0,
            "defensive_shock": 0,
            "hull_size": 0,
            "base_cannons": 0,
            "sail_speed": 0,
        }
        for uk, uv in parse(read_text(fp)):
            if not uk or isinstance(uv, list):
                continue
            if uk in ("type", "unit_type"):
                uobj[uk] = uv
            elif uk in ("maneuver", "offensive_morale", "defensive_morale",
                        "offensive_fire", "defensive_fire", "offensive_shock", "defensive_shock",
                        "hull_size", "base_cannons", "sail_speed"):
                try:
                    uobj[uk] = int(float(uv))
                except ValueError:
                    pass
        units_data[uid] = uobj

    enabled_start_units = []
    tech_base = {
        "level": 3,
        "military_tactics": 1.0,
        "land_morale": 0.0,
        "infantry_fire": 0.05,
        "cavalry_fire": 0.0,
        "artillery_fire": 0.05,
        "infantry_shock": 0.40,
        "cavalry_shock": 0.80,
        "artillery_shock": 0.044,
    }
    land_tech_path = root / "common" / "technologies" / "land.txt"
    if land_tech_path.exists():
        for tk, tv in parse(read_text(land_tech_path)):
            if tk == "technology" and isinstance(tv, list):
                tid = None
                for k2, v2 in tv:
                    if k2 == "id" and isinstance(v2, str) and v2.isdigit():
                        tid = int(v2)
                        break
                if tid is not None and tid <= 3:
                    for k2, v2 in tv:
                        if k2 == "enable" and isinstance(v2, str):
                            enabled_start_units.append(v2)
                        elif tid == 3 and k2 in tech_base and isinstance(v2, str):
                            try:
                                tech_base[k2] = float(v2)
                            except ValueError:
                                pass

    naval_tech_base = {
        "level": 3,
        "range": 115,
        "bigship_fire": 0.25,
        "lightship_fire": 0.25,
        "galley_fire": 0.25,
        "transport_fire": 0.25,
        "bigship_shock": 0.25,
        "lightship_shock": 0.5,
        "galley_shock": 0.7,
        "transport_shock": 0.5,
    }
    naval_tech_path = root / "common" / "technologies" / "naval.txt"
    if naval_tech_path.exists():
        for tk, tv in parse(read_text(naval_tech_path)):
            if tk == "technology" and isinstance(tv, list):
                tid = None
                for k2, v2 in tv:
                    if k2 == "id" and isinstance(v2, str) and v2.isdigit():
                        tid = int(v2)
                        break
                if tid is not None and tid <= 3:
                    for k2, v2 in tv:
                        if k2 == "enable" and isinstance(v2, str):
                            enabled_start_units.append(v2)
                        elif tid == 3 and k2 in naval_tech_base and isinstance(v2, str):
                            try:
                                naval_tech_base[k2] = float(v2)
                            except ValueError:
                                pass

    defaults_by_group = {}
    for uid in enabled_start_units:
        if uid not in units_data:
            continue
        u = units_data[uid]
        grp = u["unit_type"]
        utype = u["type"]
        if grp not in defaults_by_group:
            defaults_by_group[grp] = {}
        if utype not in defaults_by_group[grp]:
            defaults_by_group[grp][utype] = uid
    for uid, u in units_data.items():
        grp = u["unit_type"]
        utype = u["type"]
        if grp not in defaults_by_group:
            defaults_by_group[grp] = {}
        if utype not in defaults_by_group[grp]:
            defaults_by_group[grp][utype] = uid
    print("Unidades exportadas:", len(units_data), "grupos con defaults:", len(defaults_by_group))

    # --- guerras activas en start_date (history/wars/*.txt)
    active_wars = []
    for fp in sorted(glob.glob(str(root / "history" / "wars" / "*.txt"))):
        w_items = parse(read_text(fp))
        w_name = Path(fp).stem
        dated_w = []
        for wk, wv in w_items:
            if wk == "name" and isinstance(wv, str):
                w_name = wv
            elif wk and DATE_RE.match(wk) and isinstance(wv, list):
                d = parse_date(wk)
                if d and d <= start:
                    dated_w.append((d, wv))
        dated_w.sort(key=lambda x: x[0])
        attackers, defenders = [], []
        for _, wv in dated_w:
            for ak, av in wv:
                if not isinstance(av, str):
                    continue
                tag = av.upper()
                if ak == "add_attacker" and tag not in attackers:
                    attackers.append(tag)
                elif ak == "rem_attacker" and tag in attackers:
                    attackers.remove(tag)
                elif ak == "add_defender" and tag not in defenders:
                    defenders.append(tag)
                elif ak == "rem_defender" and tag in defenders:
                    defenders.remove(tag)
        if attackers and defenders:
            active_wars.append({"name": w_name, "attackers": attackers, "defenders": defenders})
    print("Guerras activas en", start_str, ":", len(active_wars))

    # --- historial diplomatico inicial (history/diplomacy/*.txt, solo relaciones del juego base)
    dip_alliances = []
    dip_vassals = []
    dip_marriages = []
    dip_guarantees = []
    for fp in sorted(glob.glob(str(root / "history" / "diplomacy" / "*.txt"))):
        for dk, dv in parse(read_text(fp)):
            if dk not in ("alliance", "vassal", "royal_marriage", "guarantee") or not isinstance(dv, list):
                continue
            first_t = second_t = ""
            sd = ed = None
            for k2, v2 in dv:
                if not isinstance(v2, str):
                    continue
                if k2 == "first":
                    first_t = v2.upper()
                elif k2 == "second":
                    second_t = v2.upper()
                elif k2 == "start_date":
                    sd = parse_date(v2)
                elif k2 == "end_date":
                    ed = parse_date(v2)
            if not first_t or not second_t or first_t == second_t:
                continue
            if first_t not in countries or second_t not in countries:
                continue
            if sd and sd > start:
                continue
            if ed and ed <= start:
                continue
            pair = {"first": first_t, "second": second_t}
            if dk == "alliance":
                dip_alliances.append(pair)
            elif dk == "vassal":
                dip_vassals.append(pair)
            elif dk == "royal_marriage":
                dip_marriages.append(pair)
            elif dk == "guarantee":
                dip_guarantees.append(pair)
    diplomacy_data = {
        "alliances": dip_alliances,
        "vassals": dip_vassals,
        "royal_marriages": dip_marriages,
        "guarantees": dip_guarantees,
        "defines": {
            "truce_years": 5,
            "badboy_limit": 25.0,
            "gift_cost_base": 25.0,
            "vassal_tribute_rate": 0.5,
            "peace_cost_annul": 10,
            "peace_cost_release_vassal": 5,
            "peace_cost_gold_step": 1,
            "gold_step_ducats": 25.0,
            "po_province_badboy": 4.0,
            "po_vassal_badboy": 4.0,
            "po_province_prestige": 5.0,
            "po_vassal_prestige": 10.0,
        },
    }
    print("Diplomacia inicial:", len(dip_alliances), "alianzas,", len(dip_vassals), "vasallos,", len(dip_marriages), "matrimonios")

    # --- combat_defines.json (auditoria de eu3game.exe + defines.txt + land.txt)
    combat_defines = {
        "phase_days": 3,
        "dice_sides": 10,
        "min_retreat_days": 12,
        "front_line_modifier": defines_data["front_line_modifier"],
        "back_line_modifier": defines_data["back_line_modifier"],
        "base_damage_table": [20, 40, 60, 80, 100, 120, 160, 200, 250, 300, 350, 400, 450, 500, 600],
        "strength_mult": 0.20,
        "morale_mult": 1.75,
        "morale_divisor": 3.0,
        "tactics_combined_bonus": 1.25,
        "overrun_ratio": 10.0,
        "early_wipe_ratio": 2.0,
        "base_max_morale": 2.5,
        "daily_morale_recovery": 0.01,
        "monthly_morale_recovery": 0.30,
        "tech_base": tech_base,
        "siege": {
            "cycle_days": 30,
            "max_progress": 8,
            "garrison_per_level": int(defines_data["garrison_size"]),
            "assault_attacker_loss": float(defines_data["assault_attacker_loss"]),
            "assault_defender_loss": float(defines_data["assault_defender_loss"]),
            "assault_dice_modifier": int(defines_data["assault_dice_modifier"]),
        },
        "naval": {
            "tech_base": naval_tech_base,
            "ship_repair_speed": float(defines_data["ship_repair_speed"]),
            "open_sea_attrition_months": 2,
        },
        "colonial": {
            "colonist_cost": float(defines_data["colonist_cost"]),
            "colonist_chance": float(defines_data["colonist_chance"]),
            "colonial_growth": int(defines_data["colonial_growth"]),
            "colony_city_threshold": 1000,
            "initial_colony_pop": 100,
            "colonist_pop_bonus": 100,
            "colonial_maintenance": float(defines_data["colonial_maintenance_factor"]),
        },
    }

    # --- Fase 6: Datos internos del juego base (tecnologias, ideas, edificios, religiones, politicas, consejeros)
    DLC_OMIT_MODS = {
        "officials", "legitimacy", "cultural_tradition", "cultural_tradition_cost",
        "papal_influence", "bureaucrats_influence", "temples_influence", "enuchs_influence",
        "magistrates", "imperial_authority", "shogun_influence",
    }

    def _num_mods(pairs):
        out = {}
        for mk, mv in pairs:
            if not mk or mk in DLC_OMIT_MODS or isinstance(mv, list):
                continue
            try:
                out[mk] = float(mv)
            except ValueError:
                pass
        return out

    # 1) Grupos tecnologicos (common/technology.txt)
    tech_groups = {}
    tgrp_path = root / "common" / "technology.txt"
    if tgrp_path.exists():
        for k, v in parse(read_text(tgrp_path)):
            if k == "groups" and isinstance(v, list):
                for gk, gv in v:
                    if gk and isinstance(gv, list):
                        gobj = {"id": gk, "name": loc.get(gk, gk.replace("_", " ").title()), "modifier": 1.0, "start_level": 3, "slow_limit": 0}
                        for fk, fv in gv:
                            if fk == "modifier" and isinstance(fv, str):
                                try: gobj["modifier"] = float(fv)
                                except ValueError: pass
                            elif fk in ("start_level", "slow_limit") and isinstance(fv, str):
                                try: gobj[fk] = int(float(fv))
                                except ValueError: pass
                        tech_groups[gk] = gobj

    # 2) Edificios base (common/buildings.txt)
    buildings_data = {}
    bld_path = root / "common" / "buildings.txt"
    COASTAL_BUILDINGS = {"dock", "drydock", "shipyard", "grand_shipyard", "naval_arsenal", "naval_base", "wharf"}
    if bld_path.exists():
        for bk, bv in parse(read_text(bld_path)):
            if not bk or not isinstance(bv, list):
                continue
            bobj = {
                "id": bk,
                "name": loc.get("building_" + bk, loc.get(bk, bk.replace("_", " ").title())),
                "cost": 50.0,
                "time_days": 365,
                "previous": "",
                "fort_level": 0,
                "one_per_country": False,
                "coastal_only": bk in COASTAL_BUILDINGS,
                "tech_branch": "",
                "tech_level": 0,
                "modifiers": {},
            }
            for fk, fv in bv:
                if fk == "cost" and isinstance(fv, str):
                    try: bobj["cost"] = float(fv)
                    except ValueError: pass
                elif fk == "time" and isinstance(fv, str):
                    try: bobj["time_days"] = max(30, int(float(fv) * 30))
                    except ValueError: pass
                elif fk == "previous" and isinstance(fv, str):
                    bobj["previous"] = fv
                elif fk == "fort_level" and isinstance(fv, str):
                    try: bobj["fort_level"] = int(float(fv))
                    except ValueError: pass
                elif fk == "one_per_country" and fv == "yes":
                    bobj["one_per_country"] = True
                elif fk == "modifier" and isinstance(fv, list):
                    bobj["modifiers"] = _num_mods(fv)
            if bk.startswith("fort") and bk[4:].isdigit():
                bobj["fort_level"] = int(bk[4:])
            buildings_data[bk] = bobj

    # 3) 5 Tablas tecnologicas (common/technologies/*.txt)
    tech_tables = {}
    for branch in ("government", "production", "trade", "naval", "land"):
        tpath = root / "common" / "technologies" / (branch + ".txt")
        levels = []
        if tpath.exists():
            for tk, tv in parse(read_text(tpath)):
                if tk != "technology" or not isinstance(tv, list):
                    continue
                lvl = {"id": len(levels), "average_year": 1400, "unlock_buildings": [], "unlock_units": [], "stats": {}}
                for fk, fv in tv:
                    if not fk or isinstance(fv, list):
                        continue
                    if fk == "id":
                        try: lvl["id"] = int(float(fv))
                        except ValueError: pass
                    elif fk == "average_year":
                        try: lvl["average_year"] = int(float(fv))
                        except ValueError: pass
                    elif fk == "enable":
                        lvl["unlock_units"].append(fv)
                    elif fv == "yes" and fk in buildings_data:
                        lvl["unlock_buildings"].append(fk)
                        if not buildings_data[fk]["tech_branch"]:
                            buildings_data[fk]["tech_branch"] = branch
                            buildings_data[fk]["tech_level"] = lvl["id"]
                    elif fk in ("allowed_ideas", "production_efficiency", "trade_efficiency", "trade_range",
                                "land_morale", "naval_morale", "supply_limit", "military_tactics", "range",
                                "infantry_fire", "infantry_shock", "cavalry_fire", "cavalry_shock",
                                "artillery_fire", "artillery_shock"):
                        try: lvl["stats"][fk] = float(fv)
                        except ValueError: pass
                levels.append(lvl)
        levels.sort(key=lambda x: x["id"])
        tech_tables[branch] = levels

    # 4) Ideas Nacionales (common/ideas.txt)
    ideas_data = {}
    ideas_path = root / "common" / "ideas.txt"
    if ideas_path.exists():
        for grp_k, grp_v in parse(read_text(ideas_path)):
            if not grp_k or not isinstance(grp_v, list):
                continue
            for ik, iv in grp_v:
                if not ik or not isinstance(iv, list):
                    continue
                trig = {}
                mods = {}
                for fk, fv in iv:
                    if fk == "trigger" and isinstance(fv, list):
                        for tk2, tv2 in fv:
                            if tk2 and isinstance(tv2, str):
                                try: trig[tk2] = int(float(tv2))
                                except ValueError: pass
                    elif fk and fk not in DLC_OMIT_MODS and isinstance(fv, str):
                        if fv == "yes":
                            mods[fk] = 1.0
                        else:
                            try: mods[fk] = float(fv)
                            except ValueError: pass
                ideas_data[ik] = {
                    "id": ik,
                    "name": loc.get(ik, ik.replace("_", " ").title()),
                    "group": grp_k,
                    "trigger": trig,
                    "modifiers": mods,
                }

    # 5) Religiones (common/religion.txt)
    religions_data = {}
    rel_path = root / "common" / "religion.txt"
    if rel_path.exists():
        for rgrp, rval in parse(read_text(rel_path)):
            if not rgrp or not isinstance(rval, list):
                continue
            for rk, rv in rval:
                if not rk or not isinstance(rv, list):
                    continue
                robj = {
                    "id": rk,
                    "name": loc.get(rk, rk.replace("_", " ").title()),
                    "group": rgrp,
                    "color": [180, 180, 180],
                    "stability_cost": 20.0,
                    "country_modifiers": {},
                    "allowed_conversion": [],
                }
                for fk, fv in rv:
                    if fk == "color" and isinstance(fv, list):
                        nums = [float(a) for kk, a in fv if kk is None and re.match(r"^-?[\d.]+$", a)]
                        if len(nums) >= 3:
                            robj["color"] = [int(max(0, min(255, c * 255.0 if c <= 1.0 else c))) for c in nums[:3]]
                    elif fk == "province" and isinstance(fv, list):
                        for pk2, pv2 in fv:
                            if pk2 == "stability_cost" and isinstance(pv2, str):
                                try: robj["stability_cost"] = float(pv2)
                                except ValueError: pass
                    elif fk == "country" and isinstance(fv, list):
                        robj["country_modifiers"] = _num_mods(fv)
                    elif fk == "allowed_conversion" and isinstance(fv, list):
                        robj["allowed_conversion"] = [a for kk, a in fv if kk is None and isinstance(a, str)]
                religions_data[rk] = robj

    # 6) Politicas internas base (common/policies.txt)
    POLICY_LABELS = {
        "centralization_decentralization": ("Centralización", "Descentralización"),
        "aristocracy_plutocracy": ("Aristocracia", "Plutocracia"),
        "serfdom_freesubjects": ("Servidumbre", "Súbditos Libres"),
        "innovative_narrowminded": ("Innovación", "Estrechez de Miras"),
        "mercantilism_freetrade": ("Mercantilismo", "Libre Comercio"),
        "offensive_defensive": ("Ofensiva", "Defensiva"),
        "land_naval": ("Tierra", "Armada"),
        "quality_quantity": ("Calidad", "Cantidad"),
    }
    policies_data = []
    pol_path = root / "common" / "policies.txt"
    if pol_path.exists():
        for pk, pv in parse(read_text(pol_path)):
            if pk not in POLICY_LABELS or not isinstance(pv, list):
                continue
            lin = {}
            left_m = {}
            right_m = {}
            for fk, fv in pv:
                if fk == "left_specific" and isinstance(fv, list):
                    left_m = _num_mods(fv)
                elif fk == "right_specific" and isinstance(fv, list):
                    right_m = _num_mods(fv)
                elif fk not in ("on_left", "on_right") and fk not in DLC_OMIT_MODS and isinstance(fv, str):
                    try: lin[fk] = float(fv)
                    except ValueError: pass
            policies_data.append({
                "id": pk,
                "left_name": POLICY_LABELS[pk][0],
                "right_name": POLICY_LABELS[pk][1],
                "linear": lin,
                "left_specific": left_m,
                "right_specific": right_m,
            })

    # 7) Consejeros base (common/advisortypes.txt)
    advisors_data = {}
    adv_path = root / "common" / "advisortypes.txt"
    if adv_path.exists():
        for ak, av in parse(read_text(adv_path)):
            if not ak or not isinstance(av, list):
                continue
            mods = _num_mods(av)
            if not mods:
                continue
            advisors_data[ak] = {
                "id": ak,
                "name": loc.get(ak, ak.replace("_", " ").title()),
                "modifiers": mods,
            }

    internal_data = {
        "tech_groups": tech_groups,
        "technologies": tech_tables,
        "ideas": ideas_data,
        "buildings": buildings_data,
        "religions": religions_data,
        "policies": policies_data,
        "advisors": advisors_data,
        "defines": {
            "tech_base_year_mult": 210.0,
            "tech_ahead_penalty": 0.20,
            "tech_province_table": [0.50, 0.50, 0.60, 0.70, 0.75, 0.80, 0.90, 0.95, 1.00],
            "tech_province_slope": 0.0125,
            "missionary_cost": 25.0,
            "missionary_maintenance": 5.0,
            "missionary_time_days": 365,
            "missionary_base_chance": 0.08,
            "advisor_hire_cost_per_skill": 10.0,
            "advisor_monthly_cost_per_skill": 0.5,
            "policy_cooldown_years": 10,
            "years_of_nationalism": 30,
        },
    }
    print("Fase 6 internos:", len(tech_groups), "grupos tech,", len(ideas_data), "ideas,",
          len(buildings_data), "edificios,", len(religions_data), "religiones,",
          len(policies_data), "politicas,", len(advisors_data), "consejeros")

    # --- Fase 7: Bienes comerciales, Centros de Comercio (CoT) y Eventos del juego base
    # 1) Bienes comerciales y precios (common/tradegoods.txt + common/prices.txt)
    trade_goods_data = {}
    tg_path = root / "common" / "tradegoods.txt"
    if tg_path.exists():
        for gk, gv in parse(read_text(tg_path)):
            if not gk or not isinstance(gv, list):
                continue
            col = [180, 180, 180]
            for fk, fv in gv:
                if fk == "color" and isinstance(fv, list):
                    nums = [float(a) for kk, a in fv if kk is None and re.match(r"^-?[\d.]+$", a)]
                    if len(nums) >= 3:
                        col = [int(max(0, min(255, c * 255.0 if c <= 1.0 else c))) for c in nums[:3]]
            trade_goods_data[gk] = {
                "id": gk,
                "name": loc.get(gk, gk.replace("_", " ").title()),
                "base_price": 10.0,
                "color": col,
            }
    pr_path = root / "common" / "prices.txt"
    if pr_path.exists():
        for pk, pv in parse(read_text(pr_path)):
            if pk in trade_goods_data and isinstance(pv, list):
                for fk, fv in pv:
                    if fk == "base_price" and isinstance(fv, str):
                        try:
                            trade_goods_data[pk]["base_price"] = float(fv)
                        except ValueError:
                            pass

    # 2) Centros de Comercio iniciales en start_date (cot = yes)
    initial_cots = []
    for sid, p in provinces.items():
        if p["type"] == "land" and p["state"].get("cot", False) and p["state"].get("owner"):
            initial_cots.append(int(sid))
    initial_cots.sort()

    # Asignacion inicial de cada provincia terrestre con dueno a su CoT mas cercano
    cot_coords = {cid: provinces[str(cid)]["centroid"] for cid in initial_cots}
    prov_to_cot = {}
    if initial_cots:
        for sid, p in provinces.items():
            if p["type"] != "land" or not p["state"].get("owner"):
                continue
            pid = int(sid)
            if pid in cot_coords:
                prov_to_cot[sid] = pid
                continue
            cx, cy = p["centroid"]
            best_cid = initial_cots[0]
            best_d2 = 1e18
            for cid, (tx, ty) in cot_coords.items():
                dx = cx - tx
                dy = cy - ty
                d2 = dx * dx + dy * dy
                if d2 < best_d2:
                    best_d2 = d2
                    best_cid = cid
            prov_to_cot[sid] = best_cid

    trade_data = {
        "trade_goods": trade_goods_data,
        "initial_cots": initial_cots,
        "province_cot": prov_to_cot,
        "defines": {
            "merchant_cost": 5.0,
            "merchant_time_distance": 0.25,
            "merchant_chance": 0.35,
            "merchant_compete": 0.50,
            "cot_monopoly": 6,
            "cot_max_levels": 20,
            "monopoly_tech_level": 15,
        },
    }
    print("Fase 7 comercio:", len(trade_goods_data), "bienes,", len(initial_cots), "CoTs iniciales:", initial_cots[:10])

    # 3) Compilacion de eventos reales del juego base (events/*.txt)
    DLC_EVENT_FILES = {
        "chinesefactions.txt", "shogunate.txt", "japan.txt", "hre.txt",
        "horde.txt", "nomads.txt", "tradeleague.txt", "dynastic.txt",
        "papal.txt", "elections.txt", "cleanup.txt",
    }
    POLICY_SET = {
        "centralization_decentralization", "aristocracy_plutocracy",
        "serfdom_freesubjects", "innovative_narrowminded",
        "mercantilism_freetrade", "offensive_defensive",
        "land_naval", "quality_quantity",
    }
    SUPPORTED_TRIGGERS = {
        "stability", "prestige", "badboy", "war", "treasury", "years_of_income",
        "religion", "religion_group", "government", "tag", "year", "num_of_cities",
        "inflation", "war_exhaustion", "idea", "advisor", "base_tax", "trade_goods",
        "revolt_risk", "manpower_percentage", "merchants", "diplomats", "colonists",
        "missionaries", "government_tech", "production_tech", "trade_tech",
        "naval_tech", "land_tech",
    } | POLICY_SET
    SUPPORTED_EFFECTS = {
        "stability", "prestige", "badboy", "treasury", "years_of_income",
        "inflation", "war_exhaustion", "base_tax", "manpower", "diplomats",
        "merchants", "colonists", "missionaries", "government_tech",
        "production_tech", "trade_tech", "naval_tech", "land_tech",
        "army_tradition", "navy_tradition",
    } | POLICY_SET
    DLC_POISON_KEYS = {
        "legitimacy", "officials", "magistrates", "imperial_authority",
        "shogun", "faction", "mandate", "horde", "trade_league",
        "sphere_of_influence", "heir_claim", "cultural_tradition",
    }

    def _compile_trigger(items):
        out = []
        for tk, tv in items:
            if not tk:
                continue
            k = tk.lower()
            if k in DLC_POISON_KEYS:
                return None
            if k in ("and", "or", "not") and isinstance(tv, list):
                sub = _compile_trigger(tv)
                if sub is None:
                    return None
                if sub:
                    out.append({"op": k.upper(), "children": sub})
            elif k in SUPPORTED_TRIGGERS and isinstance(tv, str):
                out.append({"op": k, "val": tv})
        return out

    def _compile_effects(items):
        effs = []
        for ek, ev in items:
            if not ek:
                continue
            k = ek.lower()
            if k in DLC_POISON_KEYS:
                continue
            if k in SUPPORTED_EFFECTS and isinstance(ev, str):
                try:
                    effs.append({"op": k, "val": float(ev)})
                except ValueError:
                    pass
            elif k in ("spawn_rebels", "create_revolt", "anti_tax_rebels", "noble_rebels", "peasant_rebels", "heretic_rebels"):
                size = 1
                if isinstance(ev, str):
                    try:
                        size = max(1, min(3, int(float(ev))))
                    except ValueError:
                        size = 1
                effs.append({"op": "spawn_rebels", "val": size})
            elif k == "random_owned" and isinstance(ev, list):
                # Extraer efectos provinciales simples (ej. base_tax o spawn_rebels)
                for sk, sv in ev:
                    if not sk:
                        continue
                    skl = sk.lower()
                    if skl == "base_tax" and isinstance(sv, str):
                        try:
                            effs.append({"op": "prov_base_tax", "val": float(sv)})
                        except ValueError:
                            pass
                    elif skl in ("revolt_risk", "spawn_rebels", "anti_tax_rebels", "peasant_rebels", "noble_rebels"):
                        effs.append({"op": "spawn_rebels", "val": 1})
        return effs

    compiled_events = []
    seen_event_ids = set()
    for fp in sorted(glob.glob(str(root / "events" / "*.txt"))):
        fname = os.path.basename(fp).lower()
        if fname in DLC_EVENT_FILES or "shogun" in fname or "faction" in fname or "horde" in fname or "league" in fname:
            continue
        for ek, ev in parse(read_text(fp)):
            if ek not in ("country_event", "province_event") or not isinstance(ev, list):
                continue
            eid = None
            title_k = ""
            desc_k = ""
            trig_only = False
            trig_ast = []
            mtth_days = 1800
            mtth_mods = []
            options = []
            poisoned = False
            for fk, fv in ev:
                if fk == "id" and isinstance(fv, str):
                    try:
                        eid = int(fv)
                    except ValueError:
                        pass
                elif fk == "title" and isinstance(fv, str):
                    title_k = fv
                elif fk == "desc" and isinstance(fv, str):
                    desc_k = fv
                elif fk == "is_triggered_only" and fv == "yes":
                    trig_only = True
                elif fk == "trigger" and isinstance(fv, list):
                    ct = _compile_trigger(fv)
                    if ct is None:
                        poisoned = True
                        break
                    trig_ast = ct
                elif fk == "mean_time_to_happen" and isinstance(fv, list):
                    for mk, mv in fv:
                        if mk == "days" and isinstance(mv, str):
                            try: mtth_days = max(1, int(float(mv)))
                            except ValueError: pass
                        elif mk == "months" and isinstance(mv, str):
                            try: mtth_days = max(30, int(float(mv) * 30))
                            except ValueError: pass
                        elif mk == "years" and isinstance(mv, str):
                            try: mtth_days = max(365, int(float(mv) * 365))
                            except ValueError: pass
                        elif mk == "modifier" and isinstance(mv, list):
                            fac = 1.0
                            mconds = []
                            for ck2, cv2 in mv:
                                if ck2 == "factor" and isinstance(cv2, str):
                                    try: fac = float(cv2)
                                    except ValueError: pass
                                elif ck2 and isinstance(cv2, str) and ck2.lower() in SUPPORTED_TRIGGERS:
                                    mconds.append({"op": ck2.lower(), "val": cv2})
                            if fac != 1.0 and mconds:
                                mtth_mods.append({"factor": fac, "conditions": mconds})
                elif fk == "option" and isinstance(fv, list):
                    oname_k = ""
                    ai_ch = 50.0
                    for ok2, ov2 in fv:
                        if ok2 == "name" and isinstance(ov2, str):
                            oname_k = ov2
                        elif ok2 == "ai_chance" and isinstance(ov2, list):
                            for ak2, av2 in ov2:
                                if ak2 == "factor" and isinstance(av2, str):
                                    try: ai_ch = float(av2)
                                    except ValueError: pass
                    effs = _compile_effects(fv)
                    if oname_k and effs:
                        options.append({
                            "name": loc.get(oname_k, oname_k),
                            "ai_chance": ai_ch,
                            "effects": effs,
                        })
            if poisoned or eid is None or eid in seen_event_ids or not options or not title_k:
                continue
            title_txt = loc.get(title_k, "")
            desc_txt = loc.get(desc_k, "")
            if not title_txt or not desc_txt:
                continue
            # Para randomevents.txt con is_triggered_only=yes (pulso bienal de EU3), asignar MTTH de pulso (730 dias)
            is_random_pulse = (fname == "randomevents.txt" and trig_only)
            if trig_only and not is_random_pulse:
                continue
            if is_random_pulse:
                mtth_days = 730
            seen_event_ids.add(eid)
            compiled_events.append({
                "id": eid,
                "type": "country" if ek == "country_event" else "province",
                "source": fname,
                "title": title_txt,
                "desc": desc_txt,
                "trigger": trig_ast,
                "mtth_days": mtth_days,
                "mtth_modifiers": mtth_mods,
                "options": options,
            })
    print("Fase 7 eventos compilados (juego base):", len(compiled_events))

    meta = {
        "start_date": start_str,
        "map_width": w,
        "map_height": h,
        "max_provinces": max_prov,
        "defines": defines_data,
    }
    with open(data_dir / "provinces.json", "w", encoding="utf-8") as f:
        json.dump({"meta": meta, "provinces": provinces}, f, ensure_ascii=False, separators=(",", ":"))
    with open(data_dir / "countries.json", "w", encoding="utf-8") as f:
        json.dump(countries, f, ensure_ascii=False, indent=0)
    with open(data_dir / "strings.json", "w", encoding="utf-8") as f:
        json.dump({"cultures": cultures, "religions": religions}, f, ensure_ascii=False, indent=0)
    with open(data_dir / "terrains.json", "w", encoding="utf-8") as f:
        json.dump(terrain_cats, f, ensure_ascii=False, indent=0)
    with open(data_dir / "units.json", "w", encoding="utf-8") as f:
        json.dump({"units": units_data, "defaults_by_group": defaults_by_group}, f, ensure_ascii=False, indent=0)
    with open(data_dir / "wars.json", "w", encoding="utf-8") as f:
        json.dump(active_wars, f, ensure_ascii=False, indent=0)
    with open(data_dir / "diplomacy.json", "w", encoding="utf-8") as f:
        json.dump(diplomacy_data, f, ensure_ascii=False, indent=0)
    with open(data_dir / "internal_data.json", "w", encoding="utf-8") as f:
        json.dump(internal_data, f, ensure_ascii=False, indent=0)
    with open(data_dir / "trade_data.json", "w", encoding="utf-8") as f:
        json.dump(trade_data, f, ensure_ascii=False, indent=0)
    with open(data_dir / "events.json", "w", encoding="utf-8") as f:
        json.dump(compiled_events, f, ensure_ascii=False, separators=(",", ":"))
    with open(data_dir / "combat_defines.json", "w", encoding="utf-8") as f:
        json.dump(combat_defines, f, ensure_ascii=False, indent=2)

    # --- preview
    lut = np.zeros((max_prov + 1, 3), dtype=np.uint8)
    for sid, p in provinces.items():
        pid = int(sid)
        if p["type"] == "sea":
            lut[pid] = (40, 80, 140)
        elif p["type"] == "wasteland":
            lut[pid] = (70, 70, 70)
        else:
            o = p["state"].get("owner")
            lut[pid] = countries[o]["color"] if o in countries else (170, 170, 170)
    prev = lut[ids]
    edge = np.zeros(ids.shape, dtype=bool)
    edge[:, :-1] |= ids[:, :-1] != ids[:, 1:]
    edge[:-1, :] |= ids[:-1, :] != ids[1:, :]
    prev[edge] = (0, 0, 0)
    pim = Image.fromarray(prev).resize((w // 4, h // 4), Image.BILINEAR)
    pim.save(preview_dir / "preview_owners.png")

    types = {}
    for p in provinces.values():
        types[p["type"]] = types.get(p["type"], 0) + 1
    print("Provincias exportadas:", len(provinces), types)
    print("Tags de owner/controller faltantes:", sorted(missing_tags))
    print("Archivos escritos en", data_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
