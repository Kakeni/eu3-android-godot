#!/usr/bin/env python3
import gzip
import json
import sys
from pathlib import Path

d = Path(__file__).resolve().parents[1] / "godot" / "data"
P = json.load(open(d / "provinces.json", encoding="utf-8"))
C = json.load(open(d / "countries.json", encoding="utf-8"))
provs = P["provinces"]
meta = P["meta"]
fails = 0


def check(name, cond):
    global fails
    print(("OK   " if cond else "FAIL ") + name)
    if not cond:
        fails += 1


p1 = provs["1"]
s = p1["state"]
check("prov 1 estado SWE/SWE/5/swedish/catholic/land",
      s.get("owner") == "SWE" and s.get("controller") == "SWE" and s.get("base_tax") == 5
      and s.get("culture") == "swedish" and s.get("religion") == "catholic" and p1["type"] == "land")
check("6<->12 vecinos", 12 in provs["6"]["neighbors"] and 6 in provs["12"]["neighbors"])
check("crossing 6->12 through 1258",
      any(c["to"] == 12 and c["through"] == 1258 for c in provs["6"]["crossings"]))
sym = all(int(k) in provs[str(n)]["neighbors"] for k, v in provs.items() for n in v["neighbors"] if str(n) in provs)
check("vecinos simetricos", sym)
check("todos los vecinos existen", all(str(n) in provs for v in provs.values() for n in v["neighbors"]))
check("1250 y 1741 son mar", provs["1250"]["type"] == "sea" and provs["1741"]["type"] == "sea")
raw = gzip.decompress(open(d / "province_ids.bin.gz", "rb").read())
check("tamano ids = w*h*2", len(raw) == meta["map_width"] * meta["map_height"] * 2)
import numpy as np
u = np.unique(np.frombuffer(raw, dtype="<u2"))
check("ids no nulos en provinces.json", all(str(int(i)) in provs for i in u if i != 0))
miss = sorted({v["state"][k] for v in provs.values() for k in ("owner", "controller")
               if k in v["state"] and v["state"][k] not in C and v["state"][k] != "REB"})
check("owners existen en countries.json (faltan: %s)" % miss, not miss)
print("Provincia 1:", p1["name"], p1["centroid"], s)
print("RESULTADO:", "OK" if fails == 0 else "%d FALLOS" % fails)
sys.exit(1 if fails else 0)
