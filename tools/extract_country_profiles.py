#!/usr/bin/env python3
"""
Extrae en modo ESTRICTAMENTE SOLO LECTURA los perfiles historicos, arquetipos de IA,
paletas de vestimenta unica (desde common/countries/*.txt + gfx/flags/*.tga) y
constantes autoritativas de common/defines.txt del juego base de EU3.

Salida: eu3_android/godot/data/country_profiles.json
"""
import json
import math
import pathlib
import re
from collections import Counter

try:
    from PIL import Image
    HAS_PIL = True
except ImportError:
    HAS_PIL = False

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_PATH = ROOT / "eu3_android" / "godot" / "data" / "country_profiles.json"

# Perfiles heraldicos iconicos curados (RGB 0..255):
# primary = casaca / tunica principal
# secondary = mangas / solapas / faja / escudo
# trim = ribete / penacho / bordado heraldico
CURATED_UNIFORMS = {
    "CAS": {"primary": [210, 162, 32],  "secondary": [168, 30, 32],  "trim": [235, 206, 108], "style": "tercio"},
    "SPA": {"primary": [215, 168, 36],  "secondary": [172, 28, 30],  "trim": [240, 212, 118], "style": "tercio"},
    "ARA": {"primary": [178, 34, 28],   "secondary": [218, 174, 34], "trim": [240, 215, 128], "style": "tercio"},
    "FRA": {"primary": [32, 68, 168],   "secondary": [228, 224, 210],"trim": [226, 190, 62],  "style": "gendarme"},
    "ENG": {"primary": [182, 30, 32],   "secondary": [230, 226, 216],"trim": [224, 188, 66],  "style": "redcoat"},
    "GBR": {"primary": [188, 26, 30],   "secondary": [34, 58, 134],  "trim": [236, 232, 222], "style": "redcoat"},
    "HAB": {"primary": [226, 222, 210], "secondary": [40, 38, 42],   "trim": [218, 178, 52],  "style": "kaiserlich"},
    "POR": {"primary": [226, 226, 220], "secondary": [34, 84, 168],  "trim": [46, 138, 86],   "style": "navigator"},
    "TUR": {"primary": [168, 28, 32],   "secondary": [36, 126, 70],  "trim": [232, 196, 74],  "style": "janissary"},
    "GRA": {"primary": [162, 32, 36],   "secondary": [232, 226, 208],"trim": [224, 188, 68],  "style": "nasrid"},
    "VEN": {"primary": [146, 28, 38],   "secondary": [218, 178, 54], "trim": [48, 136, 132],  "style": "venetian"},
    "MOS": {"primary": [44, 108, 64],   "secondary": [168, 36, 34],  "trim": [218, 184, 72],  "style": "streltsy"},
    "RUS": {"primary": [36, 102, 56],   "secondary": [174, 34, 34],  "trim": [226, 194, 78],  "style": "streltsy"},
    "POL": {"primary": [224, 220, 212], "secondary": [178, 28, 36],  "trim": [224, 186, 68],  "style": "hussar"},
    "SWE": {"primary": [34, 88, 166],   "secondary": [224, 184, 42], "trim": [236, 232, 218], "style": "carolean"},
    "DAN": {"primary": [172, 34, 38],   "secondary": [232, 228, 220],"trim": [218, 184, 68],  "style": "nordic"},
    "NOR": {"primary": [142, 40, 42],   "secondary": [212, 172, 48], "trim": [46, 78, 132],   "style": "nordic"},
    "BOH": {"primary": [178, 132, 44],  "secondary": [162, 32, 34],  "trim": [232, 226, 214], "style": "imperial"},
    "BUR": {"primary": [116, 28, 44],   "secondary": [224, 184, 64], "trim": [232, 224, 210], "style": "gendarme"},
    "MAM": {"primary": [196, 152, 54],  "secondary": [154, 44, 32],  "trim": [234, 226, 204], "style": "mamluk"},
    "MOR": {"primary": [168, 46, 34],   "secondary": [42, 114, 64],  "trim": [228, 194, 76],  "style": "maghreb"},
    "ALG": {"primary": [52, 128, 72],   "secondary": [224, 220, 208],"trim": [182, 42, 38],   "style": "maghreb"},
    "TUN": {"primary": [178, 36, 38],   "secondary": [228, 224, 212],"trim": [212, 174, 58],  "style": "maghreb"},
    "GEN": {"primary": [224, 220, 214], "secondary": [178, 32, 34],  "trim": [208, 168, 56],  "style": "venetian"},
    "HSA": {"primary": [186, 38, 36],   "secondary": [232, 228, 218],"trim": [54, 84, 138],   "style": "mercantile"},
    "HOL": {"primary": [214, 112, 32],  "secondary": [40, 82, 156],  "trim": [234, 230, 220], "style": "navigator"},
    "NED": {"primary": [218, 110, 28],  "secondary": [38, 78, 158],  "trim": [234, 230, 220], "style": "navigator"},
    "PAP": {"primary": [226, 212, 146], "secondary": [162, 36, 42],  "trim": [236, 204, 78],  "style": "papal"},
    "BYZ": {"primary": [128, 30, 92],   "secondary": [218, 178, 52], "trim": [232, 224, 206], "style": "byzantine"},
    "LIT": {"primary": [146, 36, 54],   "secondary": [222, 188, 76], "trim": [228, 224, 214], "style": "hussar"},
    "HUN": {"primary": [156, 78, 42],   "secondary": [46, 118, 66],  "trim": [230, 224, 212], "style": "hussar"},
    "SCO": {"primary": [36, 86, 158],   "secondary": [224, 178, 44], "trim": [232, 228, 220], "style": "highland"},
    "NAV": {"primary": [164, 34, 40],   "secondary": [224, 186, 56], "trim": [232, 226, 212], "style": "tercio"},
    "NAP": {"primary": [132, 46, 112],  "secondary": [222, 186, 62], "trim": [228, 224, 214], "style": "italian"},
    "MIL": {"primary": [168, 44, 52],   "secondary": [224, 220, 212],"trim": [48, 92, 148],   "style": "italian"},
    "SAV": {"primary": [174, 34, 38],   "secondary": [232, 228, 222],"trim": [58, 102, 162],  "style": "italian"},
    "TIM": {"primary": [148, 36, 34],   "secondary": [46, 42, 48],   "trim": [224, 182, 58],  "style": "steppe"},
    "MNG": {"primary": [182, 92, 34],   "secondary": [218, 176, 48], "trim": [148, 32, 32],   "style": "ming"},
    "JAP": {"primary": [164, 36, 40],   "secondary": [44, 48, 62],   "trim": [226, 188, 66],  "style": "samurai"},
    "BRA": {"primary": [42, 56, 98],    "secondary": [178, 34, 38],  "trim": [228, 224, 214], "style": "prussian"},
    "PRU": {"primary": [34, 48, 86],    "secondary": [224, 220, 212],"trim": [218, 182, 62],  "style": "prussian"},
    "BAV": {"primary": [58, 124, 192],  "secondary": [232, 230, 224],"trim": [218, 182, 58],  "style": "imperial"},
    "SAX": {"primary": [52, 128, 74],   "secondary": [230, 226, 216],"trim": [218, 182, 56],  "style": "imperial"},
}

COLONIAL_TAGS = {"CAS", "SPA", "POR", "ENG", "GBR", "HOL", "NED", "BRI"}
MERCANTILE_TAGS = {"VEN", "GEN", "HSA", "LUB", "RAG", "GOT", "NOV", "MLC", "OMA", "GJR", "HAN"}
IMPERIAL_TAGS = {"HAB", "BOH", "BRA", "PAL", "SAX", "BAV", "TRI", "KOL", "MAI", "HES", "WUR", "BAD", "SWI"}
LAND_EXPANSION_TAGS = {"TUR", "FRA", "MOS", "RUS", "POL", "LIT", "BUR", "HUN", "SWE", "DAN", "MAM", "TIM", "QAR", "AKK", "MNG", "VIJ", "DLH", "JAP", "AZT", "INC", "GRA", "ARA"}

HISTORICAL_GOALS = {
    "CAS": ["reconquista_granada", "iberian_hegemony", "atlantic_colonies"],
    "SPA": ["atlantic_colonies", "iberian_hegemony", "catholic_defender"],
    "POR": ["atlantic_colonies", "trade_routes", "naval_supremacy"],
    "ENG": ["naval_supremacy", "british_unification", "atlantic_colonies"],
    "GBR": ["naval_supremacy", "atlantic_colonies", "trade_routes"],
    "HOL": ["trade_routes", "atlantic_colonies", "naval_supremacy"],
    "NED": ["trade_routes", "atlantic_colonies", "naval_supremacy"],
    "VEN": ["cot_dominance", "mediterranean_galleys", "adriatic_trade"],
    "GEN": ["cot_dominance", "mediterranean_galleys", "trade_routes"],
    "HSA": ["cot_dominance", "trade_routes", "baltic_trade"],
    "HAB": ["hre_electors", "imperial_diplomacy", "hre_defense"],
    "BOH": ["hre_electors", "imperial_diplomacy"],
    "TUR": ["constantinople", "balkans_anatolia", "eastern_mediterranean"],
    "FRA": ["unify_france", "vassal_integration", "continental_expansion"],
    "MOS": ["unify_russia", "continental_expansion"],
    "RUS": ["unify_russia", "siberian_frontier"],
    "POL": ["continental_expansion", "baltic_defense"],
    "LIT": ["continental_expansion"],
    "BUR": ["unify_lowlands", "continental_expansion"],
    "ARA": ["mediterranean_galleys", "iberian_hegemony"],
    "GRA": ["survive_iberia", "maghreb_alliance"],
    "MAM": ["levant_defense", "eastern_mediterranean"],
    "SWE": ["baltic_trade", "continental_expansion"],
    "DAN": ["kalmar_union", "baltic_trade"],
}


def strip_comments(text: str) -> str:
    return re.sub(r"#[^\n]*", "", text)


def parse_defines() -> dict:
    p = ROOT / "common" / "defines.txt"
    out = {
        "badboy_limit": 25.0,
        "land_maintenance_factor": 0.30,
        "big_ship_maint_factor": 0.08,
        "light_ship_maint_factor": 0.08,
        "galley_maint_factor": 0.03,
        "transport_maint_factor": 0.02,
        "merchant_cost": 5.0,
        "merchant_chance": 0.35,
        "merchant_compete": 0.50,
        "colonist_cost": 20.0,
        "colonist_chance": 0.35,
        "colonial_maintenance_factor": 20.0,
        "missionary_cost": 25.0,
        "missionary_maintenance_factor": 5.0,
        "po_demand_provinces_badboy": 4.0,
        "po_become_vassal_badboy": 4.0,
        "peace_cost_union": 60.0,
        "occupation_prov_val_decay": 0.05,
        "peace_maint_slider": 0.50,
    }
    if not p.exists():
        return out
    txt = strip_comments(p.read_text(encoding="cp1252", errors="replace"))
    mapping = {
        "_CDEF_BADBOY_LIMIT_": "badboy_limit",
        "_EDEF_LAND_MAINTENANCE_FACTOR": "land_maintenance_factor",
        "_EDEF_BIG_SHIP_MAINT_FACTOR_": "big_ship_maint_factor",
        "_EDEF_LIGHT_SHIP_MAINT_FACTOR_": "light_ship_maint_factor",
        "_EDEF_GALLEY_MAINT_FACTOR_": "galley_maint_factor",
        "_EDEF_TRANSPORT_MAINT_FACTOR_": "transport_maint_factor",
        "_EDEF_MERCHANT_COST_": "merchant_cost",
        "_EDEF_MERCHANT_CHANCE_": "merchant_chance",
        "_EDEF_MERCHANT_COMPETE_": "merchant_compete",
        "_EDEF_COLONIST_COST_": "colonist_cost",
        "_EDEF_COLONIST_CHANCE_": "colonist_chance",
        "_EDEF_COLONIAL_MAINTENANCE_FACTOR_": "colonial_maintenance_factor",
        "_EDEF_MISSIONARY_COST_": "missionary_cost",
        "_EDEF_MISSIONARY_MAINTENANCE_FACTOR_": "missionary_maintenance_factor",
        "_DDEF_PO_DEMAND_PROVINCES_BADBOY_": "po_demand_provinces_badboy",
        "_DDEF_PO_BECOME_VASSAL_BADBOY_": "po_become_vassal_badboy",
        "_DDEF_PEACE_COST_UNION_": "peace_cost_union",
        "_DDEF_OCCUPATION_PROV_VAL_DECAY_": "occupation_prov_val_decay",
    }
    for line in txt.splitlines():
        m = re.match(r"\s*([0-9.\-]+)\s*;\s*([A-Z0-9_]+)", line)
        if not m:
            # Tambien probar formato valor # _KEY_ sin strip previo
            continue
    # Volver a leer sin quitar comentarios porque defines.txt usa `# _KEY_`!
    raw = p.read_text(encoding="cp1252", errors="replace")
    for line in raw.splitlines():
        for key, field in mapping.items():
            if key in line:
                m = re.match(r"\s*([0-9.\-]+)", line)
                if m:
                    try:
                        out[field] = float(m.group(1))
                    except ValueError:
                        pass
    return out


def rgb_dist(a, b) -> float:
    return math.sqrt((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)


def clamp_cloth_rgb(rgb):
    """Evita blancos quemados (>232) o negros absolutos (<26) bajo gl_compatibility."""
    r, g, b = int(rgb[0]), int(rgb[1]), int(rgb[2])
    r = max(28, min(230, r))
    g = max(28, min(230, g))
    b = max(28, min(230, b))
    return [r, g, b]


def extract_flag_palette(tag: str, fallback_rgb: list) -> tuple:
    """Extrae 2-3 colores heraldicos contrastados desde gfx/flags/<TAG>.tga (solo lectura)."""
    base = clamp_cloth_rgb(fallback_rgb)
    flag_path = ROOT / "gfx" / "flags" / f"{tag}.tga"
    if not HAS_PIL or not flag_path.exists():
        sec = clamp_cloth_rgb([235 - base[0] // 2, 215 - base[1] // 2, 180 - base[2] // 2])
        trim = [224, 188, 66] if rgb_dist(base, [224, 188, 66]) > 90 else [228, 224, 214]
        return base, sec, trim

    try:
        im = Image.open(flag_path).convert("RGB").resize((24, 24), Image.Resampling.BILINEAR)
        pixels = list(im.getdata())
    except Exception:
        sec = clamp_cloth_rgb([228, 222, 208] if sum(base) < 380 else [52, 48, 54])
        trim = [224, 188, 66]
        return base, sec, trim

    # Cuantizar a cubetas de 24 niveles para detectar colores heraldicos dominantes
    buckets = Counter()
    bucket_sums = {}
    for r, g, b in pixels:
        key = (r // 28, g // 28, b // 28)
        buckets[key] += 1
        if key not in bucket_sums:
            bucket_sums[key] = [0, 0, 0, 0]
        bucket_sums[key][0] += r
        bucket_sums[key][1] += g
        bucket_sums[key][2] += b
        bucket_sums[key][3] += 1

    ranked = []
    for key, cnt in buckets.most_common(12):
        sr, sg, sb, n = bucket_sums[key]
        avg = clamp_cloth_rgb([sr // n, sg // n, sb // n])
        ranked.append((avg, cnt))

    # Elegir primario cercano al color nacional o dominante de la bandera
    primary = base
    secondary = None
    trim = None

    # Si el color del mapa es demasiado palido o grisaceo, reforzar ligeramente con la bandera
    if ranked:
        dom_flag = ranked[0][0]
        # Mezclar suavemente 72% color pais + 28% color bandera dominante si no es muy similar
        if rgb_dist(base, dom_flag) < 120:
            primary = clamp_cloth_rgb([
                int(base[0] * 0.70 + dom_flag[0] * 0.30),
                int(base[1] * 0.70 + dom_flag[1] * 0.30),
                int(base[2] * 0.70 + dom_flag[2] * 0.30),
            ])
        for col, _ in ranked:
            if secondary is None and rgb_dist(primary, col) >= 75.0:
                secondary = col
            elif secondary is not None and trim is None and rgb_dist(primary, col) >= 65.0 and rgb_dist(secondary, col) >= 60.0:
                trim = col
                break

    if secondary is None:
        lum = 0.299 * primary[0] + 0.587 * primary[1] + 0.114 * primary[2]
        secondary = [226, 220, 206] if lum < 135 else [46, 44, 52]
    if trim is None:
        gold = [222, 186, 62]
        silver = [224, 222, 216]
        crimson = [174, 38, 38]
        for cand in (gold, silver, crimson):
            if rgb_dist(primary, cand) >= 65.0 and rgb_dist(secondary, cand) >= 55.0:
                trim = cand
                break
        if trim is None:
            trim = gold

    return primary, secondary, trim


def classify_archetype(tag: str, ideas: list, gc: str) -> str:
    if tag in COLONIAL_TAGS:
        return "colonial"
    if tag in MERCANTILE_TAGS:
        return "mercantile"
    if tag in IMPERIAL_TAGS:
        return "imperial"
    if tag in LAND_EXPANSION_TAGS:
        return "land_expansion"

    top4 = set(ideas[:4])
    if "quest_for_the_new_world" in top4 or "colonial_ventures" in top4:
        return "colonial"
    if ("shrewd_commerce_practise" in top4 or "national_trade_policy" in top4 or "merchant_adventures" in top4) and len(top4 & {"shrewd_commerce_practise", "national_trade_policy", "merchant_adventures", "excellent_shipwrights"}) >= 2:
        return "mercantile"
    if len(top4 & {"national_conscripts", "military_drill", "grand_army", "glorious_arms", "battlefield_commisions"}) >= 2:
        return "land_expansion"
    if gc == "latingfx" and ("patron_of_art" in top4 or "bureaucracy" in top4 or "cabinet" in top4):
        return "imperial"
    return "balanced"


def main() -> None:
    ct_map_path = ROOT / "common" / "countries.txt"
    ct_raw = strip_comments(ct_map_path.read_text(encoding="cp1252", errors="replace"))
    # Cargar ideas validas de internal_data.json
    internal_path = ROOT / "eu3_android" / "godot" / "data" / "internal_data.json"
    valid_ideas = set()
    if internal_path.exists():
        idata = json.loads(internal_path.read_text(encoding="utf-8"))
        valid_ideas = set(idata.get("ideas", {}).keys())

    # Cargar HRE electores/miembros desde authenticity_data.json si existe
    hre_electors = set()
    hre_members = set()
    auth_path = ROOT / "eu3_android" / "godot" / "data" / "authenticity_data.json"
    if auth_path.exists():
        adata = json.loads(auth_path.read_text(encoding="utf-8"))
        hre_electors = set(adata.get("hre", {}).get("electors", []))
        hre_members = set(adata.get("hre", {}).get("members", []))

    defines = parse_defines()
    profiles = {}
    arch_counts = Counter()
    gc_counts = Counter()
    flag_hits = 0

    for m in re.finditer(r'([A-Z0-9]{3})\s*=\s*"([^"]+)"', ct_raw):
        tag = m.group(1)
        rel_path = m.group(2)
        cfile = ROOT / "common" / rel_path
        if not cfile.exists():
            continue
        txt = strip_comments(cfile.read_text(encoding="cp1252", errors="replace"))

        gc_m = re.search(r"graphical_culture\s*=\s*(\w+)", txt)
        gc = gc_m.group(1) if gc_m else "latingfx"

        col_m = re.search(r"color\s*=\s*\{\s*(\d+)\s+(\d+)\s+(\d+)\s*\}", txt)
        color = [int(col_m.group(1)), int(col_m.group(2)), int(col_m.group(3))] if col_m else [140, 120, 90]

        hi_m = re.search(r"historical_ideas\s*=\s*\{([^}]*)\}", txt, re.S)
        raw_ideas = re.findall(r"[a-z_]+", hi_m.group(1)) if hi_m else []
        hist_ideas = [i for i in raw_ideas if (not valid_ideas or i in valid_ideas)]

        hu_m = re.search(r"historical_units\s*=\s*\{([^}]*)\}", txt, re.S)
        hist_units = re.findall(r"[a-z0-9_]+", hu_m.group(1)) if hu_m else []

        arch = classify_archetype(tag, hist_ideas, gc)
        if tag in hre_electors and arch == "balanced":
            arch = "imperial"
        goals = list(HISTORICAL_GOALS.get(tag, []))
        if not goals:
            if arch == "colonial":
                goals = ["atlantic_colonies", "naval_supremacy"]
            elif arch == "mercantile":
                goals = ["cot_dominance", "trade_routes"]
            elif arch == "imperial" or tag in hre_electors:
                goals = ["hre_electors", "imperial_diplomacy"]
            elif arch == "land_expansion":
                goals = ["continental_expansion"]
            else:
                goals = ["regional_stability"]

        if tag in CURATED_UNIFORMS:
            u = CURATED_UNIFORMS[tag]
            u_pri, u_sec, u_trim, u_style = u["primary"], u["secondary"], u["trim"], u["style"]
            flag_hits += 1
        else:
            u_pri, u_sec, u_trim = extract_flag_palette(tag, color)
            u_style = "default"
            if (ROOT / "gfx" / "flags" / f"{tag}.tga").exists():
                flag_hits += 1

        profiles[tag] = {
            "tag": tag,
            "graphical_culture": gc,
            "color": color,
            "historical_ideas": hist_ideas,
            "historical_units": hist_units[:16],
            "archetype": arch,
            "historical_goals": goals,
            "uniform_primary": u_pri,
            "uniform_secondary": u_sec,
            "uniform_trim": u_trim,
            "uniform_style": u_style,
            "is_hre_elector": tag in hre_electors,
            "is_hre_member": tag in hre_members,
        }
        arch_counts[arch] += 1
        gc_counts[gc] += 1

    # Perfil explicito para rebeldes REB
    profiles["REB"] = {
        "tag": "REB",
        "graphical_culture": "rebel",
        "color": [40, 36, 36],
        "historical_ideas": [],
        "historical_units": [],
        "archetype": "rebel",
        "historical_goals": [],
        "uniform_primary": [42, 38, 40],
        "uniform_secondary": [168, 32, 32],
        "uniform_trim": [188, 152, 92],
        "uniform_style": "rebel",
        "is_hre_elector": False,
        "is_hre_member": False,
    }

    payload = {
        "meta": {
            "source": "common/countries/*.txt + common/defines.txt + gfx/flags/*.tga (solo lectura, juego base EU3)",
            "total_countries": len(profiles) - 1,
            "flag_palettes_extracted": flag_hits,
            "has_pil": HAS_PIL,
            "archetypes": dict(arch_counts),
            "graphical_cultures": dict(gc_counts),
        },
        "ai_defines": defines,
        "countries": profiles,
    }
    OUT_PATH.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"OK: {len(profiles)-1} perfiles exportados a {OUT_PATH}")
    print("Arquetipos:", dict(arch_counts))
    print("Culturas graficas:", dict(gc_counts))
    print("AI defines:", defines)
    for sample in ["CAS", "FRA", "ENG", "HAB", "TUR", "POR", "VEN", "MOS", "GRA"]:
        p = profiles[sample]
        print(f"  {sample}: arch={p['archetype']:14s} gc={p['graphical_culture']:10s} style={p['uniform_style']:10s} ideas={p['historical_ideas'][:3]} pri={p['uniform_primary']} sec={p['uniform_secondary']}")


if __name__ == "__main__":
    main()
