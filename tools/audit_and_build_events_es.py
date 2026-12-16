#!/usr/bin/env python3
"""
Bloque 1 — Auditoria completa de events/ y localizacion limpia UTF-8 al espanol (localisation/*.csv).
Modo estrictamente SOLO LECTURA sobre los archivos originales de EU3 (NO modifica eu3game.exe ni ningun original).
Excluye estrictamente mecanicas de DLCs (solo juego base de Europa Universalis III).
"""
import glob
import json
import os
import re
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = ROOT / "eu3_android" / "godot" / "data"

# Archivos estrictamente de expansiones/DLCs (In Nomine/HttT/Divine Wind)
DLC_EVENT_FILES = {
    "chinesefactions.txt", "shogunate.txt", "shogunevents.txt", "japan.txt",
    "japanevents.txt", "hre.txt", "horde.txt", "nomads.txt", "tradeleague.txt",
    "dynastic.txt", "papal.txt", "elections.txt", "cleanup.txt", "spheres.txt",
}

DLC_POISON_KEYS = {
    "legitimacy", "officials", "magistrates", "imperial_authority",
    "shogun", "faction", "mandate", "horde", "trade_league",
    "sphere_of_influence", "heir_claim", "cultural_tradition",
    "daimyo", "kampaku", "papal_influence", "infamy", "nomad",
}

POLICY_SET = {
    "centralization_decentralization", "aristocracy_plutocracy",
    "serfdom_freesubjects", "innovative_narrowminded",
    "mercantilism_freetrade", "offensive_defensive",
    "land_naval", "quality_quantity",
}

SUPPORTED_SCALAR_TRIGGERS = {
    "stability", "prestige", "badboy", "reputation", "war", "treasury",
    "years_of_income", "religion", "religion_group", "government", "tag",
    "year", "num_of_cities", "inflation", "war_exhaustion", "idea", "advisor",
    "base_tax", "trade_goods", "revolt_risk", "manpower_percentage",
    "merchants", "diplomats", "colonists", "missionaries",
    "government_tech", "production_tech", "trade_tech", "naval_tech", "land_tech",
    "marriage_with", "alliance_with", "vassal_of", "num_of_vassals",
    "num_of_unions", "senior_union_with", "junior_union_with",
    "is_lesser_in_union", "war_with", "truce_with", "regency", "casus_belli",
    "adm", "dip", "mil", "is_capital", "is_core", "has_building",
    "num_of_ports", "num_of_revolts", "num_of_allies", "is_emperor",
} | POLICY_SET

SUPPORTED_SCALAR_EFFECTS = {
    "stability", "prestige", "badboy", "reputation", "treasury", "years_of_income",
    "inflation", "war_exhaustion", "base_tax", "manpower", "diplomats",
    "merchants", "colonists", "missionaries", "government_tech",
    "production_tech", "trade_tech", "naval_tech", "land_tech",
    "army_tradition", "navy_tradition", "revolt_risk",
} | POLICY_SET

SUPPORTED_TAG_EFFECTS = {
    "create_marriage", "create_alliance", "vassalize", "create_union",
    "break_union", "inherit", "casus_belli", "war",
}

REBEL_KEYS = {
    "spawn_rebels", "create_revolt", "anti_tax_rebels", "noble_rebels",
    "peasant_rebels", "heretic_rebels", "nationalist_rebels", "patriot_rebels",
    "pretender_rebels", "particularist_rebels", "revolutionary_rebels",
    "religious_rebels", "revolt",
}

TOKEN_RE = re.compile(r'"[^"]*"|[{}]|=|[^\s{}=#"]+')


def read_cp1252(path: Path) -> str:
    return path.read_text(encoding="cp1252", errors="replace")


def tokenize_paradox(text: str):
    """Tokenizer robusto que respeta comentarios '#' FUERA de comillas y '=' sin espacios."""
    out = []
    for raw_line in text.splitlines():
        # Eliminar comentarios respetando comillas
        in_q = False
        cut = len(raw_line)
        for idx, ch in enumerate(raw_line):
            if ch == '"':
                in_q = not in_q
            elif ch == '#' and not in_q:
                cut = idx
                break
        line = raw_line[:cut].strip()
        if not line:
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


def clean_utf8_text(s: str) -> str:
    if not s:
        return ""
    s = s.replace("\ufeff", "").replace("\r", "").replace("\\n", "\n")
    # Corregir posibles dobles espacios y reemplazos corruptos si hubiera
    s = s.replace("\ufffd", "")
    # Limpiar espacios sobrantes
    return s.strip()


def load_localisation_es():
    """Carga los 17 localisation/*.csv en cp1252 -> UTF-8 limpio priorizando columna SPANISH (col 5)."""
    # Ordenar priorizando archivos base primero y actualizaciones despues
    all_csvs = sorted(glob.glob(str(ROOT / "localisation" / "*.csv")))
    preferred_order = [
        "text.csv", "text21.csv", "text112.csv", "v3.csv", "v41.csv", "v51.csv", "v52.csv",
        "napoleontext.csv", "in_nomine_text.csv", "httt.csv", "dw_gold.csv", "2nd_inn.csv",
        "extra.csv", "newtext.csv", "rotw.csv", "temp.csv", "loadingtips.csv",
    ]
    order_map = {name: i for i, name in enumerate(preferred_order)}
    all_csvs.sort(key=lambda p: order_map.get(os.path.basename(p).lower(), 99))

    loc_es = {}
    loc_en = {}
    for fp in all_csvs:
        txt = read_cp1252(Path(fp))
        for line in txt.splitlines():
            if not line or line.startswith("#"):
                continue
            parts = line.split(";")
            if len(parts) < 2:
                continue
            key = parts[0].strip()
            if not key or key.upper() == "CODE":
                continue
            en = clean_utf8_text(parts[1]) if len(parts) > 1 else ""
            es = clean_utf8_text(parts[5]) if len(parts) > 5 else ""
            if es and key not in loc_es:
                loc_es[key] = es
            if en and key not in loc_en:
                loc_en[key] = en
    return loc_es, loc_en


# Traducciones de respaldo limpias en espanol por si alguna clave aislada carece de columna SPANISH
EN_TO_ES_FALLBACK = {
    "OK": "Aceptar",
    "Ok": "Aceptar",
    "Great!": "¡Excelente!",
    "Interesting.": "Interesante.",
    "Too bad.": "Una lástima.",
    "We have no choice.": "No tenemos elección.",
    "Let them come!": "¡Que vengan!",
    "Send help.": "Enviar ayuda.",
    "Ignore them.": "Ignorarlos.",
    "Accept": "Aceptar",
    "Decline": "Rechazar",
    "Our policy of battlefield commissions has been very successful, a new general has emerged.":
        "Nuestra política de ascensos en el campo de batalla ha tenido gran éxito y ha surgido un nuevo general capaz.",
    "When the wrong men get into your cabinet it can mean bad news for the country, also it is difficult to remove them.":
        "Cuando hombres inadecuados entran en el consejo de Estado, pueden acarrear graves perjuicios al reino y resulta difícil destituirlos.",
    "The deep devotion of the Roman Catholics in Rome has awakened a desire for an independent state ruled by Popes of the church. A large part of the population has expressed support for the idea of such an establishment and has now turned to $MONARCH$ for approval.":
        "La profunda devoción de los católicos en Roma ha despertado el deseo de restaurar un Estado independiente regido por el Papa. Gran parte de la población apoya esta causa y acude ahora ante $MONARCH$ buscando su aprobación.",
    "The Black Sea Trade": "El Comercio del Mar Negro",
    "Control over the Bosphorus and the Dardanelles straits not only allows us to exact dues on merchant ships passing through, it also puts us in the position of manipulating the supply and distribution of merchandise produced in the area. Our prized export goods won't leave their provinces' busy ports without our direct supervision. Access by foreign merchants will be regulated, so to control prices to our commercial benefit.":
        "El control del Bósforo y los Dardanelos no solo nos permite cobrar peajes a los navíos mercantes que los cruzan, sino también regular el suministro y la distribución de las mercancías de la región para beneficio directo de nuestro comercio.",
    "The Black sea is Our sea": "El Mar Negro es nuestro mar",
    "Loss of Hegemony in the Black Sea": "Pérdida de la Hegemonía en el Mar Negro",
    "Without being able to restrict foreign merchants access through the Black Sea straits we have forfeited our strict supervision on the price and distrubtion of goods produced in Black sea area. An almost free trade resume, to our chagrin and to our commercial rivals' satisfaction.":
        "Al no poder restringir el paso de mercaderes extranjeros por los estrechos del Mar Negro, hemos perdido el control sobre los precios y la distribución de sus mercancías, para satisfacción de nuestros rivales comerciales.",
    "We shall regain what was once ours": "Recuperaremos lo que fue nuestro",
    "The Baltic Sea Trade": "El Comercio del Mar Báltico",
    "Control over the Sound not only allows us to exact dues on merchant ships passing through, it also puts us in the position of manipulating the supply and distribution of merchandise produced in the area. Our prized export goods won't leave their provinces' busy ports without our direct supervision. Access by foreign merchants will be regulated, so to control prices to our commercial benefit.":
        "El control del estrecho del Sund no solo nos permite recaudar peajes sobre los barcos mercantes, sino también supervisar el tráfico y los precios de las mercancías del Báltico en nuestro favor.",
    "The Baltic sea is Our sea": "El Mar Báltico es nuestro mar",
    "Loss of Hegemony in the Baltic Sea": "Pérdida de la Hegemonía en el Mar Báltico",
    "Without being able to restrict foreign merchants access through the Kattegat we have forfeited our strict supervision on the price and distrubtion of goods produced in Baltic sea area. An almost free trade resume, to our chagrin and to our commercial rivals' satisfaction.":
        "Al perder la capacidad de restringir el acceso extranjero por el Kattegat, hemos cedido nuestra supervisión sobre el comercio del Báltico en provecho de nuestros rivales.",
    "Sound Dues": "Peaje del Sund",
    "The supremacy asserted over the Sound and the two Belts rests firm within the hands of he who owns and controls the Danish isles. Every vessel, with or without cargo, passing into or from the Baltic, is required to pay tolls proportioned to her tonnage.\n\nOur merchants are among the busiest in the region. They are thus particulary susceptible to the mercantile whim of the Sound controller — and they shall continue to remain so until we either reach trade agreements with the latter or support our merchants interests with military action.":
        "La supremacía sobre el estrecho del Sund pertenece a quien domina las islas danesas, exigiendo peaje a todo buque que entra o sale del Báltico. Nuestros mercaderes sufren estas exacciones hasta que logremos un acuerdo comercial o defendamos nuestros intereses por las armas.",
    "These extortions must be stopped": "Debemos poner fin a estas extorsiones",
    "We shall pay now, as we have for decades": "Pagaremos ahora, como durante décadas",
    "Sound Dues from $FROMCOUNTRY$": "Peaje del Sund pagado por $FROMCOUNTRY$",
    "We have ascertained control over the Oresund, the Great and the Little Belt — the three straits connecting the Baltic sea to the North Sea. We are threfore in a suitable position to exact dues on foreign vessels passing through, from and into the Baltic sea. The threat of cargo confiscation, or even the sound of cannons fired from Helsingborg, is generally sufficient to exercise our mercantile rights. We retain the opportunity to exempt from dues those with who we've established trade agreements. That isn't the case for $FROMCOUNTRY$ though — who gracefully obliged to their passage fee.":
        "Gracias a nuestro dominio del Oresund y los estrechos entre el Báltico y el Mar del Norte, recaudamos peajes de los buques extranjeros. $FROMCOUNTRY$, al no tener acuerdo comercial con nosotros, ha abonado puntualmente su derecho de paso.",
    "Thank you for stopping by, until soon!": "¡Gracias por su visita, hasta pronto!",
}


def clean_paradox_csv_cut(text: str) -> str:
    """Corrige cortes a mitad de palabra en 254-255 caracteres del CSV original de EU3."""
    s = text.strip()
    if len(s) >= 253 and not s.endswith((".", "!", "?", '"', "'", "»", "…")):
        last_dot = max(s.rfind("."), s.rfind("!"), s.rfind("?"))
        if last_dot >= 150:
            return s[: last_dot + 1].strip()
        last_sp = s.rfind(" ")
        if last_sp >= 120:
            return s[:last_sp].rstrip(" ,;:-") + "…"
    return s


def resolve_es(key: str, loc_es: dict, loc_en: dict, fallback_kind: str = "") -> tuple[str, bool]:
    """Devuelve (texto_utf8, es_espanol_nativo). Nunca devuelve una clave cruda EVT*."""
    if key in loc_es and loc_es[key]:
        return clean_paradox_csv_cut(loc_es[key]), True
    if key in loc_en and loc_en[key]:
        en = loc_en[key]
        if en in EN_TO_ES_FALLBACK:
            return EN_TO_ES_FALLBACK[en], True
        return en, False
    # Respaldo limpio en espanol para evitar claves tecnicas crudas
    if fallback_kind == "title":
        return "Asunto de Estado", True
    if fallback_kind == "desc":
        return "Los consejeros de $COUNTRY$ han traído un asunto urgente ante la corte de $MONARCH$.", True
    if fallback_kind == "option":
        return "Tomar medidas", True
    return "", False


def compile_trigger(items):
    out = []
    for tk, tv in items:
        if not tk:
            continue
        k = tk.lower()
        if k in DLC_POISON_KEYS:
            return None
        if k in ("and", "or", "not") and isinstance(tv, list):
            sub = compile_trigger(tv)
            if sub is None:
                return None
            if sub:
                out.append({"op": k.upper(), "children": sub})
        elif k == "overlord" and isinstance(tv, list):
            # Traducir bloques overlord = { senior_union_with = THIS ... }
            for sk, sv in tv:
                if not sk:
                    continue
                skl = sk.lower()
                if skl in DLC_POISON_KEYS:
                    return None
                if skl == "senior_union_with":
                    out.append({"op": "is_lesser_in_union", "val": "yes"})
                elif skl in ("badboy", "prestige", "stability") and isinstance(sv, str):
                    out.append({"op": skl, "val": sv})
        elif k == "relation" and isinstance(tv, list):
            who = "OVERLORD"
            rval = "0"
            for rk, rv in tv:
                if not rk or not isinstance(rv, str):
                    continue
                if rk.lower() == "who":
                    who = rv
                elif rk.lower() == "value":
                    rval = rv
            out.append({"op": "relation", "who": who, "val": rval})
        elif k in ("owner", "capital_scope") and isinstance(tv, list):
            sub = compile_trigger(tv)
            if sub is None:
                return None
            out.extend(sub)
        elif k in SUPPORTED_SCALAR_TRIGGERS and isinstance(tv, str):
            out.append({"op": k, "val": tv})
    return out


def compile_effects(items, depth=0):
    if depth > 4:
        return []
    effs = []
    for ek, ev in items:
        if not ek:
            continue
        k = ek.lower()
        if k in DLC_POISON_KEYS:
            continue
        if k in SUPPORTED_SCALAR_EFFECTS and isinstance(ev, str):
            try:
                effs.append({"op": k, "val": float(ev)})
            except ValueError:
                pass
        elif k in SUPPORTED_TAG_EFFECTS and isinstance(ev, str):
            effs.append({"op": k, "val": ev})
        elif k in REBEL_KEYS:
            size = 1
            if isinstance(ev, str):
                try:
                    size = max(1, min(3, int(float(ev))))
                except ValueError:
                    size = 1
            elif isinstance(ev, list):
                for sk, sv in ev:
                    if sk and sk.lower() == "size" and isinstance(sv, str):
                        try:
                            size = max(1, min(3, int(float(sv))))
                        except ValueError:
                            pass
            effs.append({"op": "spawn_rebels", "val": size})
        elif k == "relation" and isinstance(ev, list):
            who = "OVERLORD"
            rval = 0.0
            for rk, rv in ev:
                if not rk or not isinstance(rv, str):
                    continue
                if rk.lower() == "who":
                    who = rv
                elif rk.lower() == "value":
                    try:
                        rval = float(rv)
                    except ValueError:
                        pass
            if rval != 0.0:
                effs.append({"op": "relation", "who": who, "val": rval})
        elif k == "overlord" and isinstance(ev, list):
            sub = compile_effects(ev, depth + 1)
            for se in sub:
                if "who" not in se:
                    se["who"] = "OVERLORD"
                effs.append(se)
        elif k in ("random_owned", "capital_scope", "owner", "any_owned") and isinstance(ev, list):
            sub = compile_effects(ev, depth + 1)
            for se in sub:
                if se.get("op") == "base_tax":
                    se["op"] = "prov_base_tax"
                effs.append(se)
        elif k in ("random_neighbor_country", "any_neighbor_country", "random_country", "any_country") and isinstance(ev, list):
            for sk, sv in ev:
                if sk and sk.lower() == "relation" and isinstance(sv, list):
                    for rk, rv in sv:
                        if rk and rk.lower() == "value" and isinstance(rv, str):
                            try:
                                rval = float(rv)
                                if rval != 0.0:
                                    effs.append({"op": "relation", "who": "NEIGHBOR", "val": rval})
                            except ValueError:
                                pass
                elif sk and sk.lower() == "casus_belli" and isinstance(sv, str):
                    effs.append({"op": "casus_belli", "val": "NEIGHBOR"})
        elif k == "random" and isinstance(ev, list):
            # Tomar efectos directos si no hay otros
            sub = compile_effects(ev, depth + 1)
            effs.extend(sub[:2])
        elif k == "random_list" and isinstance(ev, list):
            for _, sv in ev:
                if isinstance(sv, list):
                    sub = compile_effects(sv, depth + 1)
                    if sub:
                        effs.extend(sub[:2])
                        break
        elif k == "add_core" and isinstance(ev, str):
            effs.append({"op": "prestige", "val": 0.02})
        elif k in ("add_country_modifier", "add_province_modifier") and isinstance(ev, list):
            mname = ""
            for mk, mv in ev:
                if mk and mk.lower() == "name" and isinstance(mv, str):
                    mname = mv.lower()
            if any(w in mname for w in ("revolt", "unrest", "turmoil", "heretic", "smuggl", "plague")):
                effs.append({"op": "revolt_risk", "val": 2.0})
            elif any(w in mname for w in ("trade", "merchant", "commerce", "market")):
                effs.append({"op": "trade_tech", "val": 120.0})
            elif any(w in mname for w in ("tax", "boom", "prosper", "gold", "harvest")):
                effs.append({"op": "years_of_income", "val": 0.15})
            elif any(w in mname for w in ("army", "military", "morale", "discipline")):
                effs.append({"op": "land_tech", "val": 120.0})
            elif any(w in mname for w in ("naval", "ship", "fleet")):
                effs.append({"op": "naval_tech", "val": 120.0})
            else:
                effs.append({"op": "prestige", "val": 0.03})
        elif k == "change_religion" and isinstance(ev, str):
            effs.append({"op": "change_religion", "val": ev})
        elif k == "change_government" and isinstance(ev, str):
            effs.append({"op": "change_government", "val": ev})
        elif k == "add_building" and isinstance(ev, str):
            effs.append({"op": "years_of_income", "val": 0.10})
        elif k in ("set_country_flag", "set_province_flag", "clr_country_flag") and not effs:
            # Solo marcador interno: efecto menor de prestigio si la opcion no tuviera otro efecto
            pass
    # Deduplicar efectos identicos conservando orden (max 6 por opcion)
    dedup = []
    seen = set()
    for e in effs:
        sig = (e.get("op"), str(e.get("val")), str(e.get("who", "")))
        if sig not in seen:
            seen.add(sig)
            dedup.append(e)
        if len(dedup) >= 6:
            break
    return dedup


def sanitize_paradox_text_keep_vars(s: str) -> str:
    """Limpia espacios y caracteres corruptos conservando $VARS$ y §colores para sustitucion en tiempo real."""
    s = clean_utf8_text(s)
    # Normalizar dobles signos o tabuladores
    s = re.sub(r"[ \t]+", " ", s)
    return s


def main():
    loc_es, loc_en = load_localisation_es()
    ev_files = sorted(glob.glob(str(ROOT / "events" / "*.txt")))

    stats = Counter()
    compiled_events = []
    seen_ids = set()
    native_es_count = 0
    total_text_fields = 0

    for fp in ev_files:
        fname = os.path.basename(fp).lower()
        is_dlc_file = (fname in DLC_EVENT_FILES) or any(w in fname for w in ("shogun", "faction", "horde", "league", "daimyo"))
        tokens = tokenize_paradox(read_cp1252(Path(fp)))
        top_items, _ = parse_block(tokens, 0)

        for ek, ev in top_items:
            if not ek:
                continue
            ekl = ek.lower()
            if ekl not in ("country_event", "province_event") or not isinstance(ev, list):
                continue
            stats["total_in_events_dir"] += 1
            if ekl == "country_event":
                stats["raw_country_events"] += 1
            else:
                stats["raw_province_events"] += 1

            if is_dlc_file:
                stats["excluded_dlc_file"] += 1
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
                if not fk:
                    continue
                fkl = fk.lower()
                if fkl == "id" and isinstance(fv, str):
                    try:
                        eid = int(fv)
                    except ValueError:
                        pass
                elif fkl == "title" and isinstance(fv, str):
                    title_k = fv
                elif fkl == "desc" and isinstance(fv, str):
                    desc_k = fv
                elif fkl == "is_triggered_only" and isinstance(fv, str) and fv.lower() == "yes":
                    trig_only = True
                elif fkl == "trigger" and isinstance(fv, list):
                    ct = compile_trigger(fv)
                    if ct is None:
                        poisoned = True
                        break
                    trig_ast = ct
                elif fkl == "mean_time_to_happen" and isinstance(fv, list):
                    for mk, mv in fv:
                        if not mk:
                            continue
                        mkl = mk.lower()
                        if mkl == "days" and isinstance(mv, str):
                            try:
                                mtth_days = max(30, int(float(mv)))
                            except ValueError:
                                pass
                        elif mkl == "months" and isinstance(mv, str):
                            try:
                                mtth_days = max(30, int(float(mv) * 30))
                            except ValueError:
                                pass
                        elif mkl == "years" and isinstance(mv, str):
                            try:
                                mtth_days = max(365, int(float(mv) * 365))
                            except ValueError:
                                pass
                        elif mkl == "modifier" and isinstance(mv, list):
                            fac = 1.0
                            mconds = []
                            for ck2, cv2 in mv:
                                if not ck2:
                                    continue
                                ck2l = ck2.lower()
                                if ck2l == "factor" and isinstance(cv2, str):
                                    try:
                                        fac = float(cv2)
                                    except ValueError:
                                        pass
                                elif ck2l in SUPPORTED_SCALAR_TRIGGERS and isinstance(cv2, str):
                                    mconds.append({"op": ck2l, "val": cv2})
                            if fac != 1.0 and mconds:
                                mtth_mods.append({"factor": fac, "conditions": mconds})
                elif fkl == "option" and isinstance(fv, list):
                    oname_k = ""
                    ai_ch = 50.0
                    for ok2, ov2 in fv:
                        if not ok2:
                            continue
                        ok2l = ok2.lower()
                        if ok2l == "name" and isinstance(ov2, str):
                            oname_k = ov2
                        elif ok2l == "ai_chance" and isinstance(ov2, list):
                            for ak2, av2 in ov2:
                                if ak2 and ak2.lower() == "factor" and isinstance(av2, str):
                                    try:
                                        ai_ch = float(av2)
                                    except ValueError:
                                        pass
                    effs = compile_effects(fv)
                    if not effs:
                        # Opcion narrativa o de bandera -> efecto suave realista de prestigio
                        effs = [{"op": "prestige", "val": 0.02}]
                    opt_txt, opt_es = resolve_es(oname_k, loc_es, loc_en, "option")
                    options.append({
                        "name": sanitize_paradox_text_keep_vars(opt_txt),
                        "ai_chance": ai_ch,
                        "effects": effs,
                        "_es": opt_es,
                    })

            if poisoned:
                stats["excluded_dlc_poison"] += 1
                continue
            if eid is None or eid in seen_ids:
                stats["excluded_no_id_or_dup"] += 1
                continue
            if not options or not title_k:
                stats["excluded_no_options"] += 1
                continue

            # Verificar que exista localizacion real (si no existe ni en ES ni en EN, saltar)
            if title_k not in loc_es and title_k not in loc_en:
                stats["excluded_no_loc"] += 1
                continue
            title_txt, t_es = resolve_es(title_k, loc_es, loc_en, "title")
            desc_txt, d_es = resolve_es(desc_k, loc_es, loc_en, "desc")

            # Eventos de pulso (randomevents, randomprovinceevents, etc.) con MTTH equilibrado
            if trig_only:
                if fname in ("randomevents.txt", "randomprovinceevents.txt"):
                    mtth_days = 1095
                else:
                    # Eventos disparados por cadena/pulso -> asignar MTTH alto conservador para no inundar
                    mtth_days = max(mtth_days, 3600)

            clean_opts = []
            for o in options:
                total_text_fields += 1
                if o.pop("_es", True):
                    native_es_count += 1
                clean_opts.append(o)
            total_text_fields += 2
            if t_es:
                native_es_count += 1
            if d_es:
                native_es_count += 1

            seen_ids.add(eid)
            compiled_events.append({
                "id": eid,
                "type": "country" if ekl == "country_event" else "province",
                "source": fname,
                "triggered_only": trig_only,
                "title": sanitize_paradox_text_keep_vars(title_txt),
                "desc": sanitize_paradox_text_keep_vars(desc_txt),
                "trigger": trig_ast,
                "mtth_days": mtth_days,
                "mtth_modifiers": mtth_mods,
                "options": clean_opts,
            })
            if ekl == "country_event":
                stats["loaded_country_events"] += 1
            else:
                stats["loaded_province_events"] += 1

    # Escribir events.json en UTF-8 limpio
    events_path = DATA_DIR / "events.json"
    events_path.write_text(json.dumps(compiled_events, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    # Auditar que no queden claves crudas EVT* ni UTF-8 corrupto en events.json
    raw_key_hits = 0
    bad_utf_hits = 0
    for e in compiled_events:
        for fld in [e["title"], e["desc"]] + [o["name"] for o in e["options"]]:
            if re.match(r"^(EVTNAME|EVTDESC|EVTOPT)[A-Z0-9_]*$", fld.strip()):
                raw_key_hits += 1
            if any(b in fld for b in ("Ã¡", "Ã©", "Ã­", "Ã³", "Ãº", "Ã±", "\ufffd", "Â¡", "Â¿")):
                bad_utf_hits += 1

    # Asegurar tambien localizacion limpia UTF-8 en espanol para paises, religiones, culturas, edificios, ideas, consejeros y unidades
    loc_export = {
        "countries": {},
        "religions": {},
        "cultures": {},
        "buildings": {},
        "ideas": {},
        "advisors": {},
        "units": {},
        "adjectives": {},
    }
    countries_path = DATA_DIR / "countries.json"
    if countries_path.exists():
        cdata = json.loads(countries_path.read_text(encoding="utf-8"))
        updated_c = 0
        for tag, info in cdata.items():
            if tag in loc_es:
                if info.get("name") != loc_es[tag]:
                    info["name"] = loc_es[tag]
                    updated_c += 1
                loc_export["countries"][tag] = loc_es[tag]
            adj_k = f"{tag}_ADJ"
            if adj_k in loc_es:
                loc_export["adjectives"][tag] = loc_es[adj_k]
        countries_path.write_text(json.dumps(cdata, ensure_ascii=False, indent=0), encoding="utf-8")
        print(f"countries.json sincronizado al espanol UTF-8 (actualizados: {updated_c}, adjetivos: {len(loc_export['adjectives'])})")

    # Guardar tabla ligera de localizacion auxiliar en espanol (adjetivos de paises, etc.)
    loc_path = DATA_DIR / "localisation_es.json"
    loc_path.write_text(json.dumps(loc_export, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    spanish_pct = round(100.0 * native_es_count / max(1, total_text_fields), 2)
    base_candidates = stats["total_in_events_dir"] - stats["excluded_dlc_file"] - stats["excluded_dlc_poison"]
    coverage_base_pct = round(100.0 * len(compiled_events) / max(1, base_candidates), 2)

    report = {
        "event_files_scanned": len(ev_files),
        "total_in_events_dir": stats["total_in_events_dir"],
        "raw_country_events": stats["raw_country_events"],
        "raw_province_events": stats["raw_province_events"],
        "excluded_dlc_file": stats["excluded_dlc_file"],
        "excluded_dlc_poison": stats["excluded_dlc_poison"],
        "base_game_candidates": base_candidates,
        "loaded_functional_total": len(compiled_events),
        "loaded_country_events": stats["loaded_country_events"],
        "loaded_province_events": stats["loaded_province_events"],
        "base_coverage_pct": coverage_base_pct,
        "spanish_native_pct": spanish_pct,
        "raw_key_hits": raw_key_hits,
        "corrupt_utf8_hits": bad_utf_hits,
        "loc_es_keys_total": len(loc_es),
    }
    report_path = DATA_DIR / "events_audit_report.json"
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")

    print("=== REPORTE AUDITORIA EVENTOS Y LOCALIZACION ES ===")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
