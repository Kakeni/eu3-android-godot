#!/usr/bin/env python3
"""Genera texturas 3D Remastered del mapa a partir de los archivos locales de EU3 (solo lectura).

Salidas en eu3_android/godot/assets/map3d/:
  - heightmap.png      (1872x720, L)   Relieve suavizado con nivel del mar plano y cordilleras claras.
  - normalmap.png      (2808x1080, RGB) Normales HD (filtro Scharr + micro-relieve alpino/colinas).
  - colormap.png       (1872x720, RGB) Color natural de terreno (colormap.dds + biomas + nieve + AO).
  - water_depth.png    (1872x720, RGB) R=profundidad costera, G=tinte oceanico, B=espuma de costa.
  - rivers_mask.png    (2808x1080, L)  Mascara limpia anti-aliased de rios desde rivers.bmp.
  - water_normal.png   (512x512, RGB)  Mapa de normales tileable de olas (map/terrain/water.png).
  - parchment_tile.png (512x512, L)    Grano cartografico/pergamino (map/terrain/map_overlay_tile.dds).
"""
import argparse
import gzip
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

Image.MAX_IMAGE_PIXELS = None


def gaussian_blur_f32(arr: np.ndarray, radius: float) -> np.ndarray:
    """Desenfoque gaussiano rapido en C usando Pillow sobre float32."""
    if radius <= 0.01:
        return arr.astype(np.float32, copy=True)
    lo = float(arr.min())
    hi = float(arr.max())
    if hi - lo < 1e-6:
        return arr.astype(np.float32, copy=True)
    scaled = np.clip((arr - lo) / (hi - lo) * 255.0, 0.0, 255.0).astype(np.uint8)
    blurred = Image.fromarray(scaled, mode="L").filter(ImageFilter.GaussianBlur(radius=radius))
    return np.asarray(blurred, dtype=np.float32) / 255.0 * (hi - lo) + lo


def distance_transform_iter(seed_mask: np.ndarray, max_steps: int) -> np.ndarray:
    """Distancia euclidiana aproximada (8 vecinos) desde seed_mask==True, en pixeles."""
    h, w = seed_mask.shape
    inf_val = float(max_steps + 2)
    dist = np.where(seed_mask, 0.0, inf_val).astype(np.float32)
    d_diag = 1.41421356
    for _ in range(max_steps):
        # Vecinos ortogonales (wrap horizontal porque el mapa es cilindrico, clamp vertical)
        left = np.roll(dist, 1, axis=1) + 1.0
        right = np.roll(dist, -1, axis=1) + 1.0
        up = np.empty_like(dist)
        up[0, :] = dist[0, :] + 1.0
        up[1:, :] = dist[:-1, :] + 1.0
        down = np.empty_like(dist)
        down[-1, :] = dist[-1, :] + 1.0
        down[:-1, :] = dist[1:, :] + 1.0

        # Diagonales
        ul = np.roll(up - 1.0, 1, axis=1) + d_diag
        ur = np.roll(up - 1.0, -1, axis=1) + d_diag
        dl = np.roll(down - 1.0, 1, axis=1) + d_diag
        dr = np.roll(down - 1.0, -1, axis=1) + d_diag

        new_d = np.minimum(dist, np.minimum(np.minimum(left, right), np.minimum(up, down)))
        new_d = np.minimum(new_d, np.minimum(np.minimum(ul, ur), np.minimum(dl, dr)))
        if np.array_equal(new_d, dist):
            break
        dist = new_d
    return np.clip(dist, 0.0, float(max_steps))


def value_noise_2d(h: int, w: int, grid_h: int, grid_w: int, seed: int) -> np.ndarray:
    """Ruido suave tileable en X para micro-relieve de montañas y colinas."""
    rng = np.random.default_rng(seed)
    base = rng.uniform(0.0, 255.0, size=(grid_h, grid_w)).astype(np.uint8)
    img = Image.fromarray(base, mode="L").resize((w, h), resample=Image.Resampling.BICUBIC)
    return np.asarray(img, dtype=np.float32) / 255.0


def dilate_mask(mask: np.ndarray, radius_px: int) -> np.ndarray:
    if radius_px <= 0:
        return mask
    img = Image.fromarray((mask.astype(np.uint8) * 255), mode="L")
    img = img.filter(ImageFilter.MaxFilter(size=radius_px * 2 + 1))
    return np.asarray(img) > 127


def main() -> None:
    here = Path(__file__).resolve()
    ap = argparse.ArgumentParser()
    ap.add_argument("--eu3-root", default=str(here.parents[2]))
    ap.add_argument("--godot-dir", default=str(here.parents[1] / "godot"))
    args = ap.parse_args()

    root = Path(args.eu3_root)
    godot_dir = Path(args.godot_dir)
    out_dir = godot_dir / "assets" / "map3d"
    out_dir.mkdir(parents=True, exist_ok=True)

    # 1) Cargar mascaras exactas de mar/tierra desde province_ids.bin.gz (alineado 100% con provinces.bmp)
    pj = json.loads((godot_dir / "data" / "provinces.json").read_text(encoding="utf-8"))
    mw = int(pj["meta"]["map_width"])   # 5616
    mh = int(pj["meta"]["map_height"])  # 2160
    sea_ids = np.array([int(k) for k, v in pj["provinces"].items() if v.get("type") == "sea"], dtype=np.uint16)
    id_bytes = gzip.open(godot_dir / "data" / "province_ids.bin.gz", "rb").read()
    ids = np.frombuffer(id_bytes, dtype=np.uint16).reshape(mh, mw)
    land_full = (~np.isin(ids, sea_ids)) & (ids > 0)
    del ids, id_bytes

    # Resoluciones objetivo (multiplos limpios de 1872x720 = 1/3 de 5616x2160)
    w_base, h_base = 1872, 720
    w_hd, h_hd = 2808, 1080

    land_base_cov = land_full.reshape(h_base, 3, w_base, 3).mean(axis=(1, 3)).astype(np.float32)
    land_base = land_base_cov > 0.35

    # 2) Leer topology.bmp (1872x720, orientacion normal) y terrain.bmp (5616x2160, orientacion normal)
    topo_raw = np.asarray(Image.open(root / "map" / "topology.bmp"), dtype=np.float32)
    if topo_raw.shape != (h_base, w_base):
        topo_raw = np.asarray(
            Image.fromarray(topo_raw.astype(np.uint8), mode="L").resize((w_base, h_base), Image.Resampling.BILINEAR),
            dtype=np.float32,
        )

    ter_full = np.asarray(Image.open(root / "map" / "terrain.bmp"), dtype=np.uint8)
    # Clasificar biomas desde map/terrain.txt:
    # 0..3 arctic, 4..7 plains, 8..11 farmlands, 12..15 forest, 16..19 hills,
    # 20..23 woods, 24..31 mountain, 32..35 plains, 36..39 steppe, 40..43 jungle,
    # 44..47 marsh, 48..55 desert, 56..63 mountain, 64..252 pti, 253..254 ocean
    def ds_mask(cond: np.ndarray, tw: int, th: int) -> np.ndarray:
        if tw == w_base and th == h_base:
            return cond.reshape(h_base, 3, w_base, 3).mean(axis=(1, 3)).astype(np.float32)
        return cond.reshape(h_hd, 2, w_hd, 2).mean(axis=(1, 3)).astype(np.float32)

    is_mtn_full = ((ter_full >= 24) & (ter_full <= 31)) | ((ter_full >= 56) & (ter_full <= 63))
    is_hill_full = (ter_full >= 16) & (ter_full <= 19)
    is_forest_full = ((ter_full >= 12) & (ter_full <= 15)) | ((ter_full >= 20) & (ter_full <= 23)) | ((ter_full >= 40) & (ter_full <= 43))
    is_desert_full = (ter_full >= 48) & (ter_full <= 55)
    is_arctic_full = (ter_full <= 3)

    mtn_base = ds_mask(is_mtn_full, w_base, h_base)
    hill_base = ds_mask(is_hill_full, w_base, h_base)
    forest_base = ds_mask(is_forest_full, w_base, h_base)
    desert_base = ds_mask(is_desert_full, w_base, h_base)
    arctic_base = ds_mask(is_arctic_full, w_base, h_base)

    mtn_hd = ds_mask(is_mtn_full, w_hd, h_hd)
    hill_hd = ds_mask(is_hill_full, w_hd, h_hd)
    del ter_full, is_mtn_full, is_hill_full, is_forest_full, is_desert_full, is_arctic_full

    # 3) Construir HEIGHTMAP (1872x720) suavizado con costas limpias y cordilleras dramaticas
    # Rellenar pixeles de tierra donde topology.bmp sea 0 (pequenas islas/costas) con valor base 18
    topo_land = np.where(land_base, np.maximum(topo_raw, 18.0), 0.0)
    # Normalizar elevacion de tierra: 16..125 -> 0..1 con realce no lineal en montañas
    elev = np.clip((topo_land - 16.0) / 96.0, 0.0, 1.35)
    # Curva suave: llanuras bajas (0.08..0.22), colinas (0.22..0.46), montañas altas (0.46..1.0)
    elev_curved = 0.08 + 0.34 * elev + 0.56 * np.power(np.clip(elev, 0.0, 1.2), 1.65)
    # Refuerzo adicional en biomas de montaña y colina (Alpes, Pirineos, Apeninos, Carpatos, Noruega)
    elev_curved += mtn_base * 0.16 + hill_base * 0.06
    elev_curved = np.clip(elev_curved, 0.0, 1.0)

    # Distancia hacia tierra adentro para suavizar la subida costera (evita acantilados en cada playa)
    dist_inland = distance_transform_iter(~land_base, max_steps=8)
    coast_ramp = np.clip(dist_inland / 3.5, 0.0, 1.0)
    # En tierra costera inmediata empieza suave (~0.025) y sube naturalmente hacia el interior
    height_raw = np.where(land_base, 0.02 + elev_curved * (0.35 + 0.65 * coast_ramp), 0.0)

    # Suavizado gaussiano en dos escalas respetando el nivel del mar
    h_smooth_soft = gaussian_blur_f32(height_raw, radius=1.2)
    h_smooth_broad = gaussian_blur_f32(height_raw, radius=2.6)
    height_f = np.where(land_base, np.clip(0.55 * h_smooth_soft + 0.45 * h_smooth_broad, 0.015, 1.0), 0.0)
    # Un ultimo pulido minimo (0.7px) en toda la mascara para evitar escalones en costas
    height_f = np.where(land_base_cov > 0.05, np.maximum(height_f, 0.012 * land_base_cov), 0.0)
    height_u8 = np.clip(np.round(height_f * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(height_u8, mode="L").save(out_dir / "heightmap.png", optimize=True)
    print(f"[map3d] heightmap.png {w_base}x{h_base} (land p50={np.median(height_u8[land_base]):.1f}, p95={np.percentile(height_u8[land_base], 95):.1f}, max={height_u8.max()})")

    # 4) Construir NORMALMAP HD (2808x1080) con filtro Scharr + detalle alpino fino
    # Escalar topology suavizado a 2808x1080 con bicubica + detalle de terreno + micro-ruido fractal
    h_hd_base = np.asarray(
        Image.fromarray(height_u8, mode="L").resize((w_hd, h_hd), Image.Resampling.BICUBIC),
        dtype=np.float32,
    ) / 255.0
    # Conservar crestas mas nitidas desde topology.bmp original (menos suavizado) para normales HD
    topo_sharp = np.where(land_base, np.clip((np.maximum(topo_raw, 16.0) - 16.0) / 88.0, 0.0, 1.25), 0.0)
    topo_sharp_hd = np.asarray(
        Image.fromarray(np.clip(topo_sharp * 255.0, 0, 255).astype(np.uint8), mode="L").resize((w_hd, h_hd), Image.Resampling.BICUBIC),
        dtype=np.float32,
    ) / 255.0
    land_hd = land_full.reshape(h_hd, 2, w_hd, 2).mean(axis=(1, 3)) > 0.35

    # Micro-relieve multi-octava solo en montañas y colinas para crestas rocosas detalladas al hacer zoom
    n1 = value_noise_2d(h_hd, w_hd, 270, 702, seed=1399)
    n2 = value_noise_2d(h_hd, w_hd, 540, 1404, seed=1453)
    ridge = 1.0 - np.abs(n1 * 2.0 - 1.0)
    ridge2 = 1.0 - np.abs(n2 * 2.0 - 1.0)
    micro = (ridge * 0.65 + ridge2 * 0.35 - 0.5)

    relief_hd = h_hd_base * 0.52 + topo_sharp_hd * 0.48
    relief_hd += micro * (0.065 * mtn_hd + 0.032 * hill_hd + 0.008 * land_hd.astype(np.float32))
    relief_hd = np.where(land_hd, relief_hd, 0.0)

    # Filtro Scharr 3x3 (wrap horizontal, clamp vertical)
    def shift(a: np.ndarray, dy: int, dx: int) -> np.ndarray:
        r = np.roll(a, -dx, axis=1)
        if dy == 0:
            return r
        out = np.empty_like(r)
        if dy > 0:
            out[:-dy, :] = r[dy:, :]
            out[-dy:, :] = r[-1:, :]
        else:
            out[-dy:, :] = r[:dy, :]
            out[:-dy, :] = r[:1, :]
        return out

    tl, tc, tr = shift(relief_hd, -1, -1), shift(relief_hd, -1, 0), shift(relief_hd, -1, 1)
    ml, mr = shift(relief_hd, 0, -1), shift(relief_hd, 0, 1)
    bl, bc, br = shift(relief_hd, 1, -1), shift(relief_hd, 1, 0), shift(relief_hd, 1, 1)

    gx = ((3.0 * tr + 10.0 * mr + 3.0 * br) - (3.0 * tl + 10.0 * ml + 3.0 * bl)) / 32.0
    gy = ((3.0 * bl + 10.0 * bc + 3.0 * br) - (3.0 * tl + 10.0 * tc + 3.0 * tr)) / 32.0

    # Escala de pendiente pensada para relieve Remastered nitido pero elegante
    slope_strength = 18.0
    nx = -gx * slope_strength
    nz = -gy * slope_strength
    ny = np.ones_like(nx, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len

    # En mar: normal plana vertical (0, 1, 0) -> RGB (128, 128, 255)
    nx = np.where(land_hd, nx, 0.0)
    nz = np.where(land_hd, nz, 0.0)
    ny = np.where(land_hd, ny, 1.0)

    # Guardar en formato tangente estandar: R=nx, G=nz (eje mapa Y/Z), B=ny (arriba)
    norm_rgb = np.stack([
        np.clip(np.round((nx * 0.5 + 0.5) * 255.0), 0, 255),
        np.clip(np.round((nz * 0.5 + 0.5) * 255.0), 0, 255),
        np.clip(np.round((ny * 0.5 + 0.5) * 255.0), 0, 255),
    ], axis=-1).astype(np.uint8)
    Image.fromarray(norm_rgb, mode="RGB").save(out_dir / "normalmap.png", optimize=True)
    print(f"[map3d] normalmap.png {w_hd}x{h_hd} listo")
    del tl, tc, tr, ml, mr, bl, bc, br, gx, gy, nx, ny, nz, norm_rgb, relief_hd

    # 5) Construir COLORMAP natural mejorado (1872x720) desde colormap.dds (invertido en Y!) + biomas + nieve + AO
    cm_dds = np.asarray(Image.open(root / "map" / "terrain" / "colormap.dds").convert("RGB"), dtype=np.float32)[::-1] / 255.0
    if cm_dds.shape[:2] != (h_base, w_base):
        cm_dds = np.asarray(
            Image.fromarray((cm_dds * 255).astype(np.uint8)).resize((w_base, h_base), Image.Resampling.BILINEAR),
            dtype=np.float32,
        ) / 255.0

    # Realce sutil de saturacion y calidez cartografica sobre colormap.dds original
    col = cm_dds.copy()
    # Oscurecer ligeramente bosques densos, aclarar desiertos y dar tono granito/nieve en cumbres
    forest_tint = np.array([0.24, 0.38, 0.19], dtype=np.float32)
    col = col * (1.0 - 0.28 * forest_base[..., None]) + forest_tint * (0.28 * forest_base[..., None])

    desert_tint = np.array([0.79, 0.71, 0.50], dtype=np.float32)
    col = col * (1.0 - 0.22 * desert_base[..., None]) + desert_tint * (0.22 * desert_base[..., None])

    rock_tint = np.array([0.46, 0.44, 0.41], dtype=np.float32)
    mtn_rock = np.clip((height_f - 0.38) / 0.30, 0.0, 1.0) * (0.45 + 0.55 * mtn_base)
    col = col * (1.0 - 0.50 * mtn_rock[..., None]) + rock_tint * (0.50 * mtn_rock[..., None])

    # Nieve en picos altos (Alpes, Pirineos, Himalayas, Andes) y zonas articas del norte
    lat_y = np.linspace(0.0, 1.0, h_base, dtype=np.float32)[:, None]
    northern_boost = np.clip((0.22 - lat_y) / 0.22, 0.0, 1.0) * 0.25
    snow_mask = np.clip((height_f + northern_boost - 0.56) / 0.24, 0.0, 1.0) * (0.55 + 0.45 * mtn_base)
    snow_mask = np.maximum(snow_mask, arctic_base * 0.65) * land_base.astype(np.float32)
    snow_col = np.array([0.92, 0.94, 0.97], dtype=np.float32)
    col = col * (1.0 - snow_mask[..., None]) + snow_col * snow_mask[..., None]

    # Ambient Occlusion suave en valles profundos (altura local vs media ancha)
    h_wide = gaussian_blur_f32(height_f, radius=5.0)
    valley_ao = np.clip(1.0 + (height_f - h_wide) * 1.4, 0.78, 1.12)
    col = np.clip(col * valley_ao[..., None], 0.0, 1.0)

    col_u8 = np.clip(np.round(col * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(col_u8, mode="RGB").save(out_dir / "colormap.png", optimize=True)
    print(f"[map3d] colormap.png {w_base}x{h_base} listo")

    # 6) Construir WATER_DEPTH (1872x720, RGB):
    #    R = cercania costera (1 en costa -> 0 en alta mar), G = tinte colormap_water.dds, B = mascara espuma costera
    dist_sea = distance_transform_iter(land_base, max_steps=48)
    shallow = np.exp(-dist_sea / 11.5).astype(np.float32)
    # Suavizado ligero para degradado turquesa -> azul profundo sin bandas
    shallow = gaussian_blur_f32(shallow, radius=1.5)
    foam = np.exp(-dist_sea / 2.2).astype(np.float32) * (~land_base).astype(np.float32)

    cmw_dds = np.asarray(Image.open(root / "map" / "terrain" / "colormap_water.dds").convert("RGB"), dtype=np.float32)[::-1]
    cmw_img = Image.fromarray(cmw_dds.astype(np.uint8), mode="RGB").resize((w_base, h_base), Image.Resampling.BILINEAR)
    cmw_arr = np.asarray(cmw_img, dtype=np.float32) / 255.0
    # Canal G guarda la luminosidad/claridad cartografica del mar original de EU3
    water_shelf = np.clip(cmw_arr[:, :, 1] * 0.65 + cmw_arr[:, :, 2] * 0.35, 0.0, 1.0)

    water_depth_rgb = np.stack([
        np.clip(np.round(shallow * 255.0), 0, 255),
        np.clip(np.round(water_shelf * 255.0), 0, 255),
        np.clip(np.round(foam * 255.0), 0, 255),
    ], axis=-1).astype(np.uint8)
    Image.fromarray(water_depth_rgb, mode="RGB").save(out_dir / "water_depth.png", optimize=True)
    print(f"[map3d] water_depth.png {w_base}x{h_base} listo")

    # 7) Construir RIVERS_MASK (2808x1080, L) anti-aliased desde rivers.bmp
    riv_raw = np.asarray(Image.open(root / "map" / "rivers.bmp"), dtype=np.uint8)
    # Indices 0..11 son pixeles de rio; mayor indice => rio mas caudaloso
    riv_any = riv_raw <= 11
    riv_med = (riv_raw >= 5) & (riv_raw <= 11)
    riv_wide = (riv_raw >= 8) & (riv_raw <= 11)

    # Dilatar progresivamente en resolucion 5616x2160 antes de bajar a 2808x1080 para trazos suaves sin cortes
    r_thin = dilate_mask(riv_any, 1).astype(np.float32) * 0.72
    r_mid = dilate_mask(riv_med, 2).astype(np.float32) * 0.90
    r_big = dilate_mask(riv_wide, 3).astype(np.float32) * 1.00
    riv_full = np.maximum(r_thin, np.maximum(r_mid, r_big))
    # Restringir rios a tierra (+1px en desembocadura)
    land_plus1 = dilate_mask(land_full, 1)
    riv_full = np.where(land_plus1, riv_full, 0.0)

    # Bajar 2x2 con promedio anti-aliased a 2808x1080 y realzar nitidez
    riv_hd = riv_full.reshape(h_hd, 2, w_hd, 2).mean(axis=(1, 3))
    riv_hd = np.clip(riv_hd * 1.35, 0.0, 1.0)
    riv_hd = gaussian_blur_f32(riv_hd, radius=0.45)
    riv_u8 = np.clip(np.round(riv_hd * 255.0), 0, 255).astype(np.uint8)
    Image.fromarray(riv_u8, mode="L").save(out_dir / "rivers_mask.png", optimize=True)
    print(f"[map3d] rivers_mask.png {w_hd}x{h_hd} (pixeles rio >32: {int((riv_u8 > 32).sum())})")

    # 8) Copiar/convertir texturas tileables locales de olas y pergamino
    water_norm = Image.open(root / "map" / "terrain" / "water.png").convert("RGB")
    water_norm.save(out_dir / "water_normal.png", optimize=True)
    parch = Image.open(root / "map" / "terrain" / "map_overlay_tile.dds").convert("L")
    parch.save(out_dir / "parchment_tile.png", optimize=True)
    print("[map3d] water_normal.png y parchment_tile.png (512x512) listos")

    # Resumen de tamaños
    total = 0
    for f in sorted(out_dir.glob("*.png")):
        sz = f.stat().st_size
        total += sz
        print(f"  {f.name:20s} {sz / 1024.0:8.1f} KB")
    print(f"[map3d] TOTAL: {total / (1024.0 * 1024.0):.2f} MB")


if __name__ == "__main__":
    main()
