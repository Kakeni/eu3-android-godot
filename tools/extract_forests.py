#!/usr/bin/env python3
"""Extrae posiciones distribuidas de bosques desde map/terrain.bmp (solo lectura) para MultiMeshInstance3D.

Salida: eu3_android/godot/data/forest_points.json (~35 KB, ~2200 grupos de arboles en 8 regiones).
"""
import argparse
import gzip
import json
from pathlib import Path

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None


def main() -> None:
    here = Path(__file__).resolve()
    ap = argparse.ArgumentParser()
    ap.add_argument("--eu3-root", default=str(here.parents[2]))
    ap.add_argument("--godot-dir", default=str(here.parents[1] / "godot"))
    args = ap.parse_args()

    root = Path(args.eu3_root)
    godot_dir = Path(args.godot_dir)

    ter = np.asarray(Image.open(root / "map" / "terrain.bmp"), dtype=np.uint8)
    riv = np.asarray(Image.open(root / "map" / "rivers.bmp"), dtype=np.uint8)
    pj = json.loads((godot_dir / "data" / "provinces.json").read_text(encoding="utf-8"))
    mw = int(pj["meta"]["map_width"])
    mh = int(pj["meta"]["map_height"])
    sea_ids = np.array([int(k) for k, v in pj["provinces"].items() if v.get("type") == "sea"], dtype=np.uint16)
    ids = np.frombuffer(gzip.open(godot_dir / "data" / "province_ids.bin.gz", "rb").read(), dtype=np.uint16).reshape(mh, mw)
    land = (~np.isin(ids, sea_ids)) & (ids > 0)

    # Indice de terreno: 12..15 forest (pinos/taiga), 20..23 woods (bosque templado), 40..43 jungle
    is_pine = (ter >= 12) & (ter <= 15)
    is_woods = (ter >= 20) & (ter <= 23)
    is_jungle = (ter >= 40) & (ter <= 43)
    is_forest = (is_pine | is_woods | is_jungle) & land & (riv > 11)

    # Evitar centros exactos de ciudades/ejercitos (dejar un radio libre de 9px alrededor de cada centroide)
    centroids = []
    for p in pj["provinces"].values():
        if p.get("type") == "land" and "centroid" in p:
            centroids.append((float(p["centroid"][0]), float(p["centroid"][1])))
    c_arr = np.array(centroids, dtype=np.float32)

    rng = np.random.default_rng(1399)
    points = []
    # Muestrear rejilla con jitter (paso 24px -> ~2200 grupos bien espaciados en el mapa mundial)
    step = 24
    for gy in range(16, mh - 16, step):
        for gx in range(16, mw - 16, step):
            jx = gx + int(rng.integers(-8, 9))
            jy = gy + int(rng.integers(-8, 9))
            if not is_forest[jy, jx]:
                continue
            # Verificar que el entorno 5x5 sea tierra (evitar arboles flotando sobre la costa)
            if not land[jy - 4:jy + 5, jx - 4:jx + 5].all():
                continue
            # Evitar pisar el centroide de una provincia (donde va la ciudad/ejercito)
            dx = c_arr[:, 0] - jx
            dy = c_arr[:, 1] - jy
            if (dx * dx + dy * dy).min() < 81.0:
                continue
            pid = int(ids[jy, jx])
            # Tipo: 0=pine, 1=woods, 2=jungle
            t_kind = 0 if is_pine[jy, jx] else (2 if is_jungle[jy, jx] else 1)
            sc = round(float(rng.uniform(0.78, 1.24)), 2)
            rot = round(float(rng.uniform(0.0, 6.28)), 2)
            points.append([jx, jy, pid, t_kind, sc, rot])

    out_path = godot_dir / "data" / "forest_points.json"
    out_path.write_text(json.dumps(points, separators=(",", ":")), encoding="utf-8")
    print(f"[forests] {len(points)} grupos de arboles guardados en {out_path.name} ({out_path.stat().st_size / 1024.0:.1f} KB)")


if __name__ == "__main__":
    main()
