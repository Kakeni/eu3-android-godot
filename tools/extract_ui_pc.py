#!/usr/bin/env python3
"""Extrae y mejora en alta definicion los recursos originales de interfaz de EU3 (solo lectura).

Lee unicamente desde gfx/interface/ del juego base local y escribe PNGs optimizados en:
  eu3_android/godot/assets/ui_pc/
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageEnhance, ImageFilter

RELIGION_ORDER = [
    "catholic", "protestant", "reformed", "orthodox",
    "sunni", "shiite", "buddhism", "hinduism",
    "confucianism", "shinto", "animism", "shamanism",
]

TRADE_GOODS_ORDER = [
    "grain", "wine", "wool", "cloth", "fish", "fur", "salt",
    "naval_supplies", "copper", "gold", "iron", "slaves", "ivory",
    "tea", "chinaware", "spices", "coffee", "cotton", "sugar",
    "tobacco", "unknown",
]

# Mapeo de edificios base de EU3 -> indice de frame (0..22) en buildings_latingfx.dds (23 frames)
BUILDING_FRAME_MAP = {
    "temple": 0,
    "workshop": 1,
    "courthouse": 2,
    "regimental_camp": 3,
    "shipyard": 4,
    "constable": 5,
    "marketplace": 6,
    "customs_house": 7,
    "tax_assessor": 8,
    "cathedral": 9,
    "fort1": 10,
    "fort2": 11,
    "fort3": 12,
    "fort4": 13,
    "fort5": 14,
    "fort6": 15,
    "refinery": 16,
    "wharf": 17,
    "weapons": 18,
    "textile": 19,
    "fine_arts_academy": 20,
    "university": 21,
    "war_college": 22,
    # Mapeos coherentes para edificios restantes del listado base
    "admiralty": 4,
    "dock": 4,
    "drydock": 4,
    "grand_shipyard": 4,
    "naval_arsenal": 17,
    "naval_base": 17,
    "armory": 3,
    "training_fields": 3,
    "barracks": 3,
    "arsenal": 18,
    "conscription_center": 22,
    "spy_agency": 2,
    "town_hall": 2,
    "college": 21,
    "counting_house": 1,
    "treasury_office": 5,
    "mint": 8,
    "stock_exchange": 6,
    "trade_depot": 6,
    "canal": 1,
    "road_network": 1,
    "post_office": 7,
    "embassy": 2,
    "glorious_monument": 20,
    "march": 12,
    "grain_depot": 1,
    "royal_palace": 20,
}

TERRAIN_SOURCE_MAP = {
    "plains": "combat_terrain_plains.dds",
    "farmlands": "combat_terrain_farmland.dds",
    "forest": "combat_terrain_coniferous.dds",
    "woods": "combat_terrain_decidious.dds",
    "hills": "combat_terrain_grass.dds",
    "mountain": "combat_terrain_mountains.dds",
    "impassable_mountains": "combat_terrain_mountains.dds",
    "desert": "combat_terrain_desert.dds",
    "coastal_desert": "combat_terrain_desert.dds",
    "steppe": "combat_terrain_steppe.dds",
    "jungle": "combat_terrain_jungle.dds",
    "marsh": "combat_terrain_marsh.dds",
    "arctic": "combat_terrain_coniferous.dds",
}


def load_rgba(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def upscale_crisp(img: Image.Image, target_size: tuple[int, int], sharpen: float = 1.25) -> Image.Image:
    if img.size != target_size:
        img = img.resize(target_size, Image.Resampling.LANCZOS)
    if sharpen > 1.0:
        rgb = img.convert("RGB")
        a = img.getchannel("A")
        rgb = ImageEnhance.Sharpness(rgb).enhance(sharpen)
        img = rgb.convert("RGBA")
        img.putalpha(a)
    return img


def slice_strip(img: Image.Image, n_frames: int) -> list[Image.Image]:
    w, h = img.size
    fw = w // n_frames
    frames = []
    for i in range(n_frames):
        frames.append(img.crop((i * fw, 0, (i + 1) * fw, h)))
    return frames


def tint_button_variants(base_img: Image.Image, out_dir: Path, prefix: str) -> None:
    """Genera estados normal, hover, pressed y disabled a partir de un boton real de EU3."""
    base_img.save(out_dir / f"{prefix}_normal.png", optimize=True)

    # Hover: brillo calido dorado sutil
    rgb = base_img.convert("RGB")
    a = base_img.getchannel("A")
    hov = ImageEnhance.Brightness(rgb).enhance(1.16)
    hov = ImageEnhance.Contrast(hov).enhance(1.06)
    hov_rgba = hov.convert("RGBA")
    hov_rgba.putalpha(a)
    hov_rgba.save(out_dir / f"{prefix}_hover.png", optimize=True)

    # Pressed: ligeramente oscurecido y con sensacion de relieve hundido
    prs = ImageEnhance.Brightness(rgb).enhance(0.80)
    prs = ImageEnhance.Contrast(prs).enhance(1.12)
    prs_rgba = prs.convert("RGBA")
    prs_rgba.putalpha(a)
    prs_rgba.save(out_dir / f"{prefix}_pressed.png", optimize=True)

    # Disabled: desaturado sepia apagado
    dis = ImageEnhance.Color(rgb).enhance(0.28)
    dis = ImageEnhance.Brightness(dis).enhance(0.62)
    dis_rgba = dis.convert("RGBA")
    dis_rgba.putalpha(a.point(lambda p: int(p * 0.78)))
    dis_rgba.save(out_dir / f"{prefix}_disabled.png", optimize=True)


def compose_9patch_panel(fill_patch: Image.Image, frame_src: Image.Image, size: int = 256, darken: float = 1.0) -> Image.Image:
    """Combina un fondo real (marmol verde o pergamino) con el marco dorado de tiles_dialog.dds."""
    # Rellenar el lienzo con mosaico suave del fondo real
    canvas = Image.new("RGBA", (size, size), (20, 26, 20, 255))
    fw, fh = fill_patch.size
    tile = fill_patch
    if darken != 1.0:
        rgb = ImageEnhance.Brightness(tile.convert("RGB")).enhance(darken)
        tile = rgb.convert("RGBA")
        tile.putalpha(fill_patch.getchannel("A"))
    for ty in range(0, size, fh):
        for tx in range(0, size, fw):
            canvas.paste(tile, (tx, ty))

    # Escalar tiles_dialog.dds (96x96) conservando su marco dorado de esquinas ornamentadas
    # En tiles_dialog.dds, el centro es gris oscuro plano; extraemos solo el marco/filigrana dorada por mascara de borde
    fr = upscale_crisp(frame_src, (size, size), sharpen=1.35)
    fr_arr = np.asarray(fr, dtype=np.float32)
    # Detectar pixeles del marco (borde exterior 14px o pixeles dorados/claros de filigrana en esquinas)
    yy, xx = np.mgrid[0:size, 0:size]
    edge_dist = np.minimum(np.minimum(xx, size - 1 - xx), np.minimum(yy, size - 1 - yy))
    r, g, b, a = fr_arr[:, :, 0], fr_arr[:, :, 1], fr_arr[:, :, 2], fr_arr[:, :, 3]
    is_gold = ((r - b) > 22.0) & (r > 90.0) & (g > 75.0)
    is_outer = edge_dist < 10
    border_mask = (is_gold | is_outer) & (a > 20.0)

    # Agregar un borde oscuro de madera/bronce exterior + sombra interior para relieve HD
    out_arr = np.asarray(canvas, dtype=np.float32)
    # Sombra interior sutil de 18px
    inner_shadow = np.clip((edge_dist - 6.0) / 18.0, 0.0, 1.0)
    out_arr[:, :, :3] *= (0.68 + 0.32 * inner_shadow[:, :, None])
    # Borde exterior oscuro de 4px
    outer_rim = edge_dist < 4
    out_arr[outer_rim, :3] = np.array([22.0, 16.0, 10.0], dtype=np.float32)
    # Filigrana dorada de tiles_dialog.dds encima
    out_arr[border_mask, :3] = fr_arr[border_mask, :3]
    out_arr[:, :, 3] = 248.0
    # Transparentar 2px de las puntas mas externas si frame_src es transparente ahi
    out_arr[a < 16.0, 3] = 0.0
    return Image.fromarray(np.clip(out_arr, 0, 255).astype(np.uint8), mode="RGBA")


def main() -> None:
    here = Path(__file__).resolve()
    ap = argparse.ArgumentParser()
    ap.add_argument("--eu3-root", default=str(here.parents[2]))
    ap.add_argument("--godot-dir", default=str(here.parents[1] / "godot"))
    args = ap.parse_args()

    gfx = Path(args.eu3_root) / "gfx" / "interface"
    out = Path(args.godot_dir) / "assets" / "ui_pc"
    for sub in ("", "icons", "religions", "goods", "buildings", "ideas", "advisors", "terrains"):
        (out / sub).mkdir(parents=True, exist_ok=True)

    # 1) Paneles 9-patch y fondos principales de PC
    prov_bg = load_rgba(gfx / "province_bg.dds")
    event_bg = load_rgba(gfx / "event_bg.dds")
    tiles_gold = load_rgba(gfx / "tiles_dialog.dds")
    tiles_dark = load_rgba(gfx / "tiles_dialog_type2.dds")

    # Recortar textura limpia de marmol verde oscuro de province_bg.dds (zona izquierda limpia sin cinta roja)
    marble_crop = prov_bg.crop((24, 30, 320, 326))
    panel_marble = compose_9patch_panel(marble_crop, tiles_gold, size=256, darken=0.92)
    panel_marble.save(out / "panel_marble_frame.png", optimize=True)

    # Fondo completo de evento historico (pergamino + cinta carmesi + astas doradas)
    ev_bbox = event_bg.getbbox()
    ev_trimmed = event_bg.crop(ev_bbox) if ev_bbox else event_bg
    ev_hd = upscale_crisp(ev_trimmed, (640, 560), sharpen=1.18)
    ev_hd.save(out / "event_scroll_bg.png", optimize=True)

    # Recortar textura 100% pura de pergamino antiguo del interior de ev_hd (sin zonas transparentes)
    parch_crop = ev_hd.crop((78, 125, 558, 395)).resize((256, 256), Image.Resampling.LANCZOS)
    panel_parch = compose_9patch_panel(parch_crop, tiles_gold, size=256, darken=0.98)
    panel_parch.save(out / "panel_parchment_frame.png", optimize=True)

    # Barra superior (topbar.dds marmol verde + ribete dorado inferior)
    topbar = load_rgba(gfx / "topbar.dds")
    tb_bbox = topbar.getbbox()
    if tb_bbox:
        topbar = topbar.crop(tb_bbox)
    tb_hd = upscale_crisp(topbar, (1024, 72), sharpen=1.2)
    # Añadir ribete dorado fino en la parte inferior para remate HD
    tb_arr = np.asarray(tb_hd, dtype=np.uint8).copy()
    tb_arr[-3:-1, :, :3] = [196, 158, 78]
    tb_arr[-1:, :, :3] = [48, 34, 16]
    tb_arr[:, :, 3] = 248
    Image.fromarray(tb_arr, mode="RGBA").save(out / "topbar_bg.png", optimize=True)

    # Cinta carmesi para encabezados (frontend_banner.dds)
    banner = load_rgba(gfx / "frontend_banner.dds")
    bb = banner.getbbox()
    if bb:
        banner = banner.crop(bb)
    upscale_crisp(banner, (540, 62), sharpen=1.2).save(out / "banner_crimson.png", optimize=True)

    # 2) Botones ornamentados (dorado clasico button_type_4.dds + marmol oscuro + sello cerrar)
    btn4 = load_rgba(gfx / "button_type_4.dds")
    b4_box = btn4.getbbox()
    if b4_box:
        btn4 = btn4.crop(b4_box)
    btn_gold = upscale_crisp(btn4, (280, 52), sharpen=1.28)
    tint_button_variants(btn_gold, out, "btn_gold")

    # Boton oscuro de marmol con borde dorado fino (desde tiles_dialog.dds, limpio sin halo)
    btn_dark = compose_9patch_panel(marble_crop.crop((0, 0, 128, 128)), tiles_gold, size=128, darken=1.08)
    tint_button_variants(btn_dark, out, "btn_dark")

    # Boton cerrar (closebutton.dds)
    close_img = load_rgba(gfx / "closebutton.dds")
    upscale_crisp(close_img, (56, 56), sharpen=1.3).save(out / "btn_close.png", optimize=True)

    # 3) Marcos y mascaras de escudos (Grande con leones barrocos + Pequeño)
    upscale_crisp(load_rgba(gfx / "largeshield_frame.dds"), (160, 160), sharpen=1.22).save(out / "shield_large_frame.png", optimize=True)
    upscale_crisp(load_rgba(gfx / "largeshield_mask.dds"), (160, 160), sharpen=1.0).save(out / "shield_large_mask.png", optimize=True)
    upscale_crisp(load_rgba(gfx / "shield_frame.dds"), (84, 84), sharpen=1.22).save(out / "shield_small_frame.png", optimize=True)
    upscale_crisp(load_rgba(gfx / "shield_mask.dds"), (84, 84), sharpen=1.0).save(out / "shield_small_mask.png", optimize=True)

    # 4) Ilustraciones tematicas (Mercader CoT sin barra numerada lateral, Grabado de Evento)
    cot_bg = load_rgba(gfx / "cot_bg.dds")
    cot_art = cot_bg.crop((10, 14, 174, 228))
    upscale_crisp(cot_art, (164, 196), sharpen=1.18).save(out / "cot_merchant_art.png", optimize=True)

    ill_rel = load_rgba(gfx / "illustration_religion.dds")
    # 4 grabados horizontales de 128x128: el primero es un grabado historico europeo clasico
    ev_art = ill_rel.crop((0, 0, 128, 128))
    upscale_crisp(ev_art, (148, 148), sharpen=1.2).save(out / "event_header_art.png", optimize=True)

    # 5) Iconos individuales principales -> res://assets/ui_pc/icons/
    icons_dir = out / "icons"
    single_icons = {
        "gold": gfx / "icon_gold.dds",
        "manpower": gfx / "icon_manpower.dds",
        "stability": gfx / "icon_stability.dds",
        "prestige": gfx / "in_nomine_interface" / "icon_prestige.dds",
        "infamy": gfx / "httt_interface" / "icon_infamy.dds",
        "colonist": gfx / "icon_envoy_settler.dds",
        "diplomat": gfx / "icon_envoy_diplomat.dds",
        "missionary": gfx / "icon_envoy_missionary.dds",
        "merchant": gfx / "icon_envoy_merchant.dds",
        "fort": gfx / "fort_icon.dds",
        "relations": gfx / "ledger_relations.dds",
        "truce": gfx / "ledger_truce.dds",
        "casus_belli": gfx / "ledger_casus_belli_a.dds",
        "war_swords": gfx / "ledger_o_shock.dds",
        "hammer": gfx / "ledger_build_hammer.dds",
        "menu": gfx / "button_menu.dds",
        "star": gfx / "stars_1.dds",
    }
    for name, src in single_icons.items():
        if src.exists():
            im = load_rgba(src)
            upscale_crisp(im, (48, 48), sharpen=1.25).save(icons_dir / f"{name}.png", optimize=True)

    # Indicadores de velocidad (6 frames: 0=pausa, 1..5=velocidades)
    spd_frames = slice_strip(load_rgba(gfx / "speed_indicator.dds"), 6)
    for idx, fr in enumerate(spd_frames):
        upscale_crisp(fr, (40, 40), sharpen=1.25).save(icons_dir / f"speed_{idx}.png", optimize=True)

    # Iconos de modos de mapa (frame 1 = activo / dorado)
    mm_files = [
        ("mapmode_0", "mapmode_political.dds"),
        ("mapmode_1", "mapmode_religion.dds"),
        ("mapmode_2", "mapmode_diplomatic.dds"),
        ("mapmode_3", "mapmode_trade.dds"),
    ]
    for mname, fn in mm_files:
        fp = gfx / fn
        if fp.exists():
            frs = slice_strip(load_rgba(fp), 2)
            upscale_crisp(frs[1], (36, 40), sharpen=1.25).save(icons_dir / f"{mname}.png", optimize=True)

    # Tipos de unidad (8 frames en unit_types_strip.dds)
    unit_frames = slice_strip(load_rgba(gfx / "unit_types_strip.dds"), 8)
    unit_names = ["infantry", "cavalry", "artillery", "big_ship", "light_ship", "galley", "transport"]
    for idx, uname in enumerate(unit_names):
        if idx < len(unit_frames):
            upscale_crisp(unit_frames[idx], (48, 48), sharpen=1.2).save(icons_dir / f"unit_{uname}.png", optimize=True)

    # Pestañas del panel de gobierno (2 frames -> frame 1 brillante)
    tab_files = {
        "tab_tech": "tab_domestic_economy.dds",
        "tab_policies": "tab_domestic_policies.dds",
        "tab_advisors": "tab_domestic_court.dds",
        "tab_religion": "tab_domestic_religion.dds",
    }
    for tname, fn in tab_files.items():
        fp = gfx / fn
        if fp.exists():
            frs = slice_strip(load_rgba(fp), 2)
            upscale_crisp(frs[1], (48, 48), sharpen=1.2).save(icons_dir / f"{tname}.png", optimize=True)

    # Iconos para las 5 ramas tecnologicas (reutilizando graficos reales del juego base)
    upscale_crisp(slice_strip(load_rgba(gfx / "tab_domestic_court.dds"), 2)[1], (48, 48), 1.2).save(icons_dir / "tech_government.png", optimize=True)
    upscale_crisp(load_rgba(gfx / "ledger_build_hammer.dds"), (48, 48), 1.25).save(icons_dir / "tech_production.png", optimize=True)
    upscale_crisp(slice_strip(load_rgba(gfx / "tab_domestic_economy.dds"), 2)[1], (48, 48), 1.2).save(icons_dir / "tech_trade.png", optimize=True)
    upscale_crisp(unit_frames[3], (48, 48), 1.2).save(icons_dir / "tech_naval.png", optimize=True)
    upscale_crisp(unit_frames[0], (48, 48), 1.2).save(icons_dir / "tech_land.png", optimize=True)

    # 6) Religiones (13 frames en icon_religion.dds -> 12 religiones del juego base)
    rel_frames = slice_strip(load_rgba(gfx / "icon_religion.dds"), 13)
    for idx, rname in enumerate(RELIGION_ORDER):
        if idx < len(rel_frames):
            upscale_crisp(rel_frames[idx], (56, 56), sharpen=1.18).save(out / "religions" / f"{rname}.png", optimize=True)

    # 7) Bienes comerciales (21 frames en resources.dds)
    good_frames = slice_strip(load_rgba(gfx / "resources.dds"), 21)
    for idx, gname in enumerate(TRADE_GOODS_ORDER):
        if idx < len(good_frames):
            upscale_crisp(good_frames[idx], (56, 56), sharpen=1.18).save(out / "goods" / f"{gname}.png", optimize=True)

    # 8) Edificios base (23 frames en buildings_latingfx.dds)
    bld_frames = slice_strip(load_rgba(gfx / "buildings_latingfx.dds"), 23)
    for bname, fidx in BUILDING_FRAME_MAP.items():
        if 0 <= fidx < len(bld_frames):
            upscale_crisp(bld_frames[fidx], (52, 52), sharpen=1.18).save(out / "buildings" / f"{bname}.png", optimize=True)

    # 9) Ideas Nacionales (todas las .tga de gfx/interface/ideas/)
    ideas_count = 0
    for f in sorted((gfx / "ideas").glob("*.tga")):
        im = load_rgba(f)
        upscale_crisp(im, (64, 64), sharpen=1.15).save(out / "ideas" / f"{f.stem.lower()}.png", optimize=True)
        ideas_count += 1

    # 10) Retratos de Consejeros (todas las .tga de gfx/interface/advisors/)
    adv_count = 0
    for f in sorted((gfx / "advisors").glob("*.tga")):
        im = load_rgba(f)
        upscale_crisp(im, (64, 64), sharpen=1.15).save(out / "advisors" / f"{f.stem.lower()}.png", optimize=True)
        adv_count += 1

    # 11) Ilustraciones de terreno para cabecera de ProvincePanel (combat_terrain_*.dds)
    ter_count = 0
    for tname, fn in TERRAIN_SOURCE_MAP.items():
        fp = gfx / fn
        if fp.exists():
            im = load_rgba(fp)
            upscale_crisp(im, (420, 84), sharpen=1.15).save(out / "terrains" / f"{tname}.png", optimize=True)
            ter_count += 1

    # Resumen
    files = list(out.rglob("*.png"))
    total_kb = sum(p.stat().st_size for p in files) / 1024.0
    print(f"[ui_pc] Extraidos {len(files)} PNGs ({total_kb:.1f} KB = {total_kb/1024.0:.2f} MB)")
    print(f"  religions={len(RELIGION_ORDER)}, goods={len(TRADE_GOODS_ORDER)}, buildings={len(BUILDING_FRAME_MAP)}, ideas={ideas_count}, advisors={adv_count}, terrains={ter_count}")


if __name__ == "__main__":
    main()
