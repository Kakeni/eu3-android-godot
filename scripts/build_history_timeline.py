"""Compila los datos históricos de EU3 sin escribir en la instalación original."""

import gzip
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
SOURCE = PROJECT.parent
OUTPUT = PROJECT / "godot" / "data"
TOKEN = re.compile(r'#[^\r\n]*|"(?:\\.|[^"\\])*"|[{}=]|[^\s{}="#]+')
DATE = re.compile(r"(\d{1,4})\.(\d{1,2})\.(\d{1,2})")


def parse(text):
    """Preserva orden y repeticiones. Cada bloque tiene su propio nivel de pares."""
    tokens = [t for t in TOKEN.findall(text) if not t.startswith("#")]
    i = 0

    def block():
        nonlocal i
        pairs = []
        while i < len(tokens):
            key = tokens[i]
            i += 1
            if key == "}":
                break
            if key == "{":
                block()
                continue
            if i + 1 >= len(tokens) or tokens[i] != "=":
                continue
            value = tokens[i + 1]
            i += 2
            if value == "{":
                value = block()
            elif value.startswith('"'):
                value = value[1:-1].replace(r'\"', '"')
            pairs.append((key.strip('"').lower(), value))
        return pairs

    return block()


def read(path):
    return path.read_text(encoding="cp1252", errors="replace")


def histories(folder):
    for path in sorted((SOURCE / "history" / folder).glob("*.txt")):
        yield path, parse(read(path))


def parts(value):
    match = DATE.fullmatch(value)
    if not match:
        raise ValueError(f"Fecha no reconocida: {value!r}")
    return list(map(int, match.groups()))


def stamp(value):
    year, month, day = parts(value)
    return year * 10000 + month * 100 + day


def dated(pairs):
    for key, value in pairs:
        if isinstance(value, list) and DATE.fullmatch(key):
            yield stamp(key), value


def scalars(pairs):
    return {k: v for k, v in pairs if isinstance(v, str)}


def translations(keys):
    result = {}
    for path in sorted((SOURCE / "localisation").glob("*.csv")):
        en, es = 1, 5
        for line in read(path).splitlines():
            row = line.split(";")
            key = row[0].strip().strip('"')
            if "ENGLISH" in line.upper():
                header = [s.strip().strip('"').upper() for s in row]
                if "ENGLISH" in header and "SPANISH" in header:
                    en, es = header.index("ENGLISH"), header.index("SPANISH")
                    continue
            if key not in keys:
                continue

            def clean(index):
                if index >= len(row):
                    return ""
                s = row[index].replace(r"\n", "\n").strip()
                if s.startswith('"') and s.endswith('"'):
                    s = s[1:-1].replace('""', '"').strip()
                return "" if s == key else s

            spanish, english = clean(es), clean(en)
            if spanish or (english and key not in result):
                result[key] = spanish, english
    return result


# Traducciones de las últimas frases según la columna ENGLISH de text.csv.
# Sustituir desde una frase completa evita depender del byte exacto del corte.
ENDINGS = {
    "NEWWORLD_DESC": (
        "Ayúdale", "Ayúdale a llegar hasta allí y trae grandes riquezas a Castilla "
        "explorando, conquistando y colonizando un vasto imperio."),
    "LEAGUE_OF_CAMBRAI_DESC": (
        "Para ello", "Para ello, el papa creó la Liga de Cambrai, en la que se unió "
        "a Luis XII de Francia, al emperador Maximiliano I de Habsburgo y a Fernando I de España."),
    "EIGHTY_YEARS_WAR_DESC": (
        "En los años", "En los años siguientes, las provincias del norte se independizaron "
        "como las Provincias Unidas de los Países Bajos, primero de hecho y, en 1648, oficialmente."),
    "THIRTY_YEARS_WAR_DESC": (
        "El conflicto", "El conflicto nació de las tensiones religiosas entre el emperador "
        "católico y los estados protestantes del Sacro Imperio Romano Germánico, pero acabó "
        "por involucrar a la mayoría de las grandes potencias europeas."),
    "SPANISH_SUCCESSION_DESC": (
        "De hacerse", "De cumplirse su voluntad, podría surgir una superpotencia "
        "franco-española en el centro de Europa. Austria, Inglaterra y la República "
        "de las Provincias Unidas querían impedirlo. Todo estaba dispuesto para otra "
        "gran guerra europea que se libraría también en los mares del mundo y en "
        "Norteamérica. La guerra concluyó en 1714 con el Tratado de Utrecht, que "
        "reconoció a Felipe como rey de España tras su renuncia a la sucesión francesa."),
    "QUADRUPLE_ALLIANCE_DESC": (
        "Posteriormente", "Posteriormente, tras la invasión española de Cerdeña, "
        "Austria también se sumó a la alianza."),
    "USA_DESC": (
        "La guerra estalló", "La guerra estalló en 1775, en gran medida por las políticas "
        "económicas que la monarquía británica impuso a sus colonias en América. "
        "A medida que avanzaba la contienda, las colonias se ganaron el apoyo de España "
        "y Francia, que tuvo una influencia decisiva en el desenlace de la guerra."),
}


def description(key, spanish, english):
    if spanish.endswith((".", "!", "?", '"', ")")) and len(spanish) >= 0.72 * len(english):
        return spanish
    if key in ENDINGS:
        anchor, ending = ENDINGS[key]
        prefix, found, _ = spanish.partition(anchor)
        if found:
            return prefix + ending
    raise ValueError(f"Se requiere una traducción completa para {key}: {english}")


def bookmarks():
    common = SOURCE / "common"
    limits = {}
    with (common / "defines.txt").open(encoding="cp1252", errors="replace") as stream:
        for line in stream:
            for k, v in parse(line):
                if k in ("start_date", "end_date"):
                    limits[k] = parts(v)
            if len(limits) == 2:
                break
    if len(limits) != 2:
        raise ValueError("Faltan los límites de campaña en defines.txt")
    blocks = [v for k, v in parse(read(common / "bookmarks.txt")) if k == "bookmark"]
    loc = translations({v for b in blocks for k, v in b if k in ("name", "desc")})
    entries = []
    for block in blocks:
        data = scalars(block)
        key, desc = data["name"], data["desc"]
        es, en = loc[key]
        entries.append({
            "id": key, "date": parts(data["date"]), "name": es or en,
            "desc": description(desc, *loc[desc]),
            "countries": [v for k, v in block if k == "country"],
            "center": int(data.get("center", 112)),
        })
    limits["bookmarks"] = sorted(entries, key=lambda item: item["date"])
    return limits


PROVINCE = {"owner": "o", "controller": "c", "add_core": "ac", "remove_core": "rc",
            "discovered_by": "d", "citysize": "p", "religion": "r", "culture": "cu",
            "trade_goods": "g", "hre": "h", "cot": "cot"}


def province(pairs, date):
    result = {}
    for key, value in pairs:
        if not isinstance(value, str):
            continue
        if re.fullmatch(r"fort[1-6]", key):
            result["f"] = int(key[-1]) - int(value.lower() == "no")
            continue
        field = PROVINCE.get(key)
        if not field:
            continue
        if field in ("o", "c", "ac", "rc"):
            value = value.upper()
            if value in ("XXX", "---", "NONE"):
                value = ""
        if field in ("ac", "rc", "d"):
            if not value:
                continue
            if field == "rc" and not date:
                if value in result.get("ac", []):
                    result["ac"].remove(value)
            elif value not in result.setdefault(field, []):
                result[field].append(value)
        elif field == "p":
            result[field] = float(value)
        elif field in ("h", "cot"):
            result[field] = value.lower() == "yes"
        else:
            result[field] = value
    return result


COUNTRY = {"government": "gov", "capital": "cap", "religion": "rel",
           "primary_culture": "cul", "technology_group": "tg", "elector": "elec"}
SLIDERS = {"aristocracy_plutocracy", "centralization_decentralization",
           "innovative_narrowminded", "mercantilism_freetrade", "offensive_defensive",
           "land_naval", "quality_quantity", "serfdom_freesubjects"}


def country(pairs, date):
    data = scalars(pairs)
    result = {}
    for key, value in data.items():
        if key in SLIDERS:
            result.setdefault("pol", {})[key] = int(value)
        elif key in COUNTRY:
            if key == "capital":
                value = int(value)
            elif key == "elector":
                value = value.lower() == "yes"
            result[COUNTRY[key]] = value
    if date:
        for key, block in pairs:
            if key != "monarch" or not isinstance(block, list):
                continue
            mon = scalars(block)
            name = mon.get("name")
            if not name and "yes" in (mon.get("regent"), data.get("regent")):
                name = "Consejo de Regencia"
            if name:
                stats = [int(mon.get(k, 0)) for k in ("adm", "dip", "mil")]
                result["mon"] = [name, mon.get("dynasty", ""), *stats, date // 10000]
    return result


def timeline(pairs, convert):
    events = []
    for date, block in dated(pairs):
        delta = convert(block, date)
        if delta:
            events.append([date, delta])
    return {"base": convert(pairs, 0), "ev": sorted(events, key=lambda e: e[0])}


def diplomacy():
    kinds = {"alliance": "a", "vassal": "v", "union": "u", "royal_marriage": "m",
             "guarantee": "g"}
    relations = []
    for path, pairs in histories("diplomacy"):
        for key, block in pairs:
            if key in kinds:
                fields = scalars(block)
                relations.append([kinds[key], fields["first"], fields["second"],
                                  stamp(fields.get("start_date", "1000.1.1")),
                                  stamp(fields.get("end_date", "9999.12.31"))])
    return sorted(relations, key=lambda row: row[3])


def wars():
    codes = {"add_attacker": "+a", "rem_attacker": "-a",
             "add_defender": "+d", "rem_defender": "-d"}
    records = []
    for path, pairs in histories("wars"):
        ops = [[date, codes[k], v] for date, block in dated(pairs)
               for k, v in block if k in codes]
        if not ops:  # Archivos vacíos o comentados.
            continue
        ops.sort(key=lambda row: row[0])
        sides = {"a": set(), "d": set()}
        for date, op, tag in ops:
            side = sides[op[1]]
            if op[0] == "+":
                side.add(tag)
            else:
                side.discard(tag)
        # Fin exclusivo. Para fechas intermedias se evalúan ambos bandos tras las ops.
        end = ops[-1][0] + int(bool(sides["a"] and sides["d"]))
        data = scalars(pairs)
        records.append([data.get("name", path.stem), data.get("casus_belli", ""),
                        ops[0][0], end, ops])
    return sorted(records, key=lambda row: row[2])


def technologies():
    result = {}
    for branch in ("government", "production", "trade", "naval", "land"):
        pairs = parse(read(SOURCE / "common" / "technologies" / (branch + ".txt")))
        rows = [scalars(v) for k, v in pairs if k == "technology"]
        result[branch] = sorted([[int(r["id"]), int(r["average_year"])] for r in rows])
    return result


def history():
    provinces, countries, emperors = {}, {}, []
    for path, pairs in histories("provinces"):
        pid = re.match(r"\d+", path.name).group()
        provinces[pid] = timeline(pairs, province)
    for path, pairs in histories("countries"):
        # El archivo vacío de Haití comparte HAI con Hainaut.
        if not pairs:
            continue
        tag = path.name[:3].upper()
        if tag in countries:
            raise ValueError(f"Dos historiales no vacíos para {tag}: {path.name}")
        countries[tag] = timeline(pairs, country)
        if scalars(pairs).get("emperor") == "yes":
            emperors.append([0, tag])
        for date, block in dated(pairs):
            for k, v in block:
                if k == "emperor":
                    emperors.append([date, tag if v == "yes" else ""])
    emperors.sort(key=lambda e: (e[0], bool(e[1])))
    return {"provinces": provinces, "countries": countries, "emperor_events": emperors,
            "diplomacy": diplomacy(), "wars": wars(), "tech_by_year": technologies()}


def compact(data):
    return json.dumps(data, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode("utf-8")


def main():
    marks = bookmarks()
    data = history()
    payload = gzip.compress(compact(data), compresslevel=9, mtime=0)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    (OUTPUT / "bookmarks.json").write_bytes(compact(marks))
    (OUTPUT / "history_timeline.json.gz").write_bytes(payload)
    print("bookmarks:", len(marks["bookmarks"]))
    for key, section in data.items():
        print(key, len(section))
    print("history_timeline.json.gz:", len(payload), "bytes")


if __name__ == "__main__":
    main()
