#!/usr/bin/env python3
"""
Extrae en modo estrictamente SOLO LECTURA los tratados historicos vigentes en
la fecha de inicio (1399.10.14) desde history/diplomacy/*.txt, las reglas de
gobierno/matrimonio real desde common/governments.txt, los gobiernos iniciales
de history/countries/*.txt, y enriquece los eventos base de events/*.txt con
triggers y efectos diplomaticos/dinasticos del juego base.

NO modifica ningun archivo original de EU3 ni eu3game.exe.
"""
import glob
import json
import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "eu3_android" / "godot" / "data"
START_DATE = (1399, 10, 14)

TOKEN_RE = re.compile(r'"[^"]*"|[{}]|=|[^\s{}=#"]+')


def read_text(path: Path) -> str:
    return path.read_text(encoding="latin-1", errors="ignore")


def tokenize(text: str):
    out = []
    for line in text.splitlines():
        idx = line.find("#")
        if idx >= 0:
            line = line[:idx]
        if not line.strip():
            continue
        for m in TOKEN_RE.finditer(line):
            tok = m.group(0)
            if tok.startswith('"') and tok.endswith('"'):
                tok = tok[1:-1]
            out.append(tok)
    return out


def parse_block(tokens, i=0):
    items = []
    n = len(tokens)
    while i < n:
        t = tokens[i]
        if t == "}":
            return items, i + 1
        if i + 1 < n and tokens[i + 1] == "=":
            key = t
            i += 2
            if i < n and tokens[i] == "{":
                sub, i = parse_block(tokens, i + 1)
                items.append((key, sub))
            elif i < n:
                items.append((key, tokens[i]))
                i += 1
        else:
            items.append((None, t))
            i += 1
    return items, i


def parse_file(path: Path):
    return parse_block(tokenize(read_text(path)), 0)[0]


def parse_date(s: str):
    if not isinstance(s, str):
        return None
    parts = s.strip().split(".")
    if len(parts) < 3:
        return None
    try:
        return (int(parts[0]), int(parts[1]), int(parts[2]))
    except ValueError:
        return None


def date_active(start_s: str, end_s: str, target=START_DATE) -> bool:
    sd = parse_date(start_s)
    ed = parse_date(end_s) if end_s else (9999, 12, 31)
    if sd is None:
        return False
    if ed is None:
        ed = (9999, 12, 31)
    return sd <= target < ed


def extract_governments():
    gov_path = ROOT / "common" / "governments.txt"
    govs = {}
    for gk, gv in parse_file(gov_path):
        if not gk or not isinstance(gv, list):
            continue
        is_mon = False
        is_rep = False
        rm_flag = None
        for k, v in gv:
            if not k or not isinstance(v, str):
                continue
            kl = k.lower()
            vl = v.lower()
            if kl == "monarchy":
                is_mon = (vl == "yes")
            elif kl == "republic":
                is_rep = (vl == "yes")
            elif kl == "royal_marriage":
                rm_flag = (vl == "yes")
        # Regla base EU3: monarquias permiten matrimonio real salvo royal_marriage=no;
        # republicas NO permiten matrimonio real salvo que no tengan royal_marriage=no y sean noble_republic.
        if rm_flag is not None:
            can_rm = rm_flag
        elif is_mon:
            can_rm = True
        elif gk.lower() == "noble_republic":
            can_rm = True
        else:
            can_rm = False
        govs[gk] = {
            "id": gk,
            "monarchy": is_mon,
            "republic": is_rep,
            "royal_marriage": can_rm,
        }
    return govs


def extract_country_governments(valid_tags):
    out = {}
    for fp in sorted(glob.glob(str(ROOT / "history" / "countries" / "*.txt"))):
        base = os.path.basename(fp)
        tag = base.split("-")[0].strip().upper()[:3]
        if valid_tags and tag not in valid_tags:
            continue
        gov = "feudal_monarchy"
        dated = []
        for k, v in parse_file(Path(fp)):
            if not k:
                continue
            if k == "government" and isinstance(v, str):
                gov = v
            else:
                d = parse_date(k)
                if d and d <= START_DATE and isinstance(v, list):
                    dated.append((d, v))
        dated.sort(key=lambda x: x[0])
        for _, blk in dated:
            for sk, sv in blk:
                if sk == "government" and isinstance(sv, str):
                    gov = sv
        out[tag] = gov
    return out


def extract_diplomacy_history(valid_tags):
    # Solo tratados del juego base (excluir sphere/nomad_tribute de DLC)
    buckets = {
        "alliances": [],
        "royal_marriages": [],
        "vassals": [],
        "unions": [],
        "guarantees": [],
        "trade_agreements": [],
        "truces": [],
    }
    type_map = {
        "alliance": "alliances",
        "royal_marriage": "royal_marriages",
        "vassal": "vassals",
        "union": "unions",
        "guarantee": "guarantees",
        "trade_agreement": "trade_agreements",
        "truce": "truces",
    }
    seen = {k: set() for k in buckets}

    for fp in sorted(glob.glob(str(ROOT / "history" / "diplomacy" / "*.txt"))):
        fname = os.path.basename(fp)
        for bk, bv in parse_file(Path(fp)):
            if not bk or not isinstance(bv, list):
                continue
            bkl = bk.lower()
            if bkl not in type_map:
                continue
            first = ""
            second = ""
            sd = ""
            ed = ""
            for k, v in bv:
                if not k or not isinstance(v, str):
                    continue
                kl = k.lower()
                if kl == "first":
                    first = v.upper()
                elif kl == "second":
                    second = v.upper()
                elif kl == "start_date":
                    sd = v
                elif kl == "end_date":
                    ed = v
            if not first or not second or first == second:
                continue
            if valid_tags and (first not in valid_tags or second not in valid_tags):
                continue
            if not date_active(sd, ed, START_DATE):
                continue
            bname = type_map[bkl]
            sym = bname in ("alliances", "royal_marriages", "trade_agreements", "truces")
            key = tuple(sorted((first, second))) if sym else (first, second)
            if key in seen[bname]:
                continue
            seen[bname].add(key)
            buckets[bname].append({
                "first": first,
                "second": second,
                "start_date": sd,
                "end_date": ed,
                "source": fname,
            })

    return buckets


def load_spanish_loc():
    loc = {}
    for fp in sorted(glob.glob(str(ROOT / "localisation" / "*.csv"))):
        try:
            txt = Path(fp).read_text(encoding="latin-1", errors="ignore")
        except Exception:
            continue
        for line in txt.splitlines():
            if not line or line.startswith("#"):
                continue
            parts = line.split(";")
            if len(parts) >= 2:
                k = parts[0].strip()
                sp = parts[5].strip() if len(parts) > 5 and parts[5].strip() else parts[1].strip()
                if k and sp and k not in loc:
                    loc[k] = sp
    return loc


def extract_union_events(loc):
    ev_path = ROOT / "events" / "unionevents.txt"
    if not ev_path.exists():
        return []
    out = []
    for ek, ev in parse_file(ev_path):
        if ek != "country_event" or not isinstance(ev, list):
            continue
        eid = None
        title_k = ""
        desc_k = ""
        mtth_days = 14400
        options = []
        trigs = [{"op": "is_lesser_in_union", "val": "yes"}]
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
            elif fk == "mean_time_to_happen" and isinstance(fv, list):
                for mk, mv in fv:
                    if mk == "months" and isinstance(mv, str):
                        try:
                            mtth_days = max(30, int(float(mv) * 30))
                        except ValueError:
                            pass
            elif fk == "option" and isinstance(fv, list):
                oname_k = ""
                ai_ch = 50.0
                effs = []
                for ok2, ov2 in fv:
                    if ok2 == "name" and isinstance(ov2, str):
                        oname_k = ov2
                    elif ok2 == "ai_chance" and isinstance(ov2, list):
                        for ak2, av2 in ov2:
                            if ak2 == "factor" and isinstance(av2, str):
                                try:
                                    ai_ch = float(av2)
                                except ValueError:
                                    pass
                    elif ok2 == "prestige" and isinstance(ov2, str):
                        try:
                            effs.append({"op": "prestige", "val": float(ov2)})
                        except ValueError:
                            pass
                    elif ok2 == "badboy" and isinstance(ov2, str):
                        try:
                            effs.append({"op": "badboy", "val": float(ov2)})
                        except ValueError:
                            pass
                    elif ok2 == "overlord" and isinstance(ov2, list):
                        for sk, sv in ov2:
                            if sk == "relation" and isinstance(sv, list):
                                rval = 0.0
                                for rk, rv in sv:
                                    if rk == "value" and isinstance(rv, str):
                                        try:
                                            rval = float(rv)
                                        except ValueError:
                                            pass
                                if rval != 0.0:
                                    effs.append({"op": "relation", "who": "OVERLORD", "val": rval})
                            elif sk == "badboy" and isinstance(sv, str):
                                try:
                                    effs.append({"op": "badboy", "who": "OVERLORD", "val": float(sv)})
                                except ValueError:
                                    pass
                if oname_k and effs:
                    options.append({
                        "name": loc.get(oname_k, oname_k),
                        "ai_chance": ai_ch,
                        "effects": effs,
                    })
        if eid is not None and title_k and options:
            out.append({
                "id": eid,
                "type": "country",
                "source": "unionevents.txt",
                "title": loc.get(title_k, title_k),
                "desc": loc.get(desc_k, desc_k),
                "trigger": trigs,
                "mtth_days": mtth_days,
                "mtth_modifiers": [],
                "options": options,
            })
    return out


def main():
    countries_path = OUT_DIR / "countries.json"
    valid_tags = set()
    if countries_path.exists():
        valid_tags = set(json.loads(countries_path.read_text(encoding="utf-8")).keys())

    govs = extract_governments()
    country_govs = extract_country_governments(valid_tags)
    treaties = extract_diplomacy_history(valid_tags)
    loc = load_spanish_loc()
    union_events = extract_union_events(loc)

    payload = {
        "start_date": "1399.10.14",
        "governments": govs,
        "country_governments": country_govs,
        "alliances": treaties["alliances"],
        "royal_marriages": treaties["royal_marriages"],
        "vassals": treaties["vassals"],
        "unions": treaties["unions"],
        "guarantees": treaties["guarantees"],
        "trade_agreements": treaties["trade_agreements"],
        "truces": treaties["truces"],
        "dynastic_events": union_events,
    }

    out_path = OUT_DIR / "diplomacy_history.json"
    out_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")

    print("diplomacy_history.json generado:", out_path)
    print("  governments:", len(govs), "| country_governments:", len(country_govs), "| dynastic_events:", len(union_events))
    for k in ("alliances", "royal_marriages", "vassals", "unions", "guarantees", "trade_agreements", "truces"):
        print(f"  {k}: {len(treaties[k])}")
    print("  unions detalle:", [(u["first"], "->", u["second"]) for u in treaties["unions"]])
    print("  royal_marriages muestra:", [(m["first"], "<->", m["second"]) for m in treaties["royal_marriages"][:10]])
    for ue in union_events:
        print(f"  union event {ue['id']}: {ue['title']}")


if __name__ == "__main__":
    main()
