# The billy goat: the doe's anatomy a little bigger and heavier in the neck and shoulder, long swept-back
# horns, a long beard. Same bones, clips and colour sets as the doe (model row "goat_billy").
# Rebuild + pictures:   tools/art_animal_build.sh goat_billy
import sys, os, copy, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from goat import GOAT

B = copy.deepcopy(GOAT)
B["name"] = "goat_billy"
tr = B["trunk"]
for i in range(6, 12):                 # heavier shoulder and neck
    tr[i]["w"] *= 1.14
    tr[i]["hh"] *= 1.08
for i in range(2, 6):
    tr[i]["w"] *= 1.06
horns = B["tubes"][0]                   # long horns sweeping back in an arc and out a little
base = horns["pts"][0]["p"]
A_BACK = math.radians(24.0)
for j, d in enumerate(horns["pts"]):
    p = d["p"]
    vx, vy, vz = (p[0] - base[0]) * 1.5, (p[1] - base[1]) * 1.45, (p[2] - base[2]) * 1.45
    vy, vz = vy * math.cos(A_BACK) + vz * math.sin(A_BACK), -vy * math.sin(A_BACK) + vz * math.cos(A_BACK)
    d["p"] = (base[0] + vx, base[1] + vy, base[2] + vz)
    d["rf"] *= 1.35
    d["rs"] *= 1.35
beard = B["tubes"][1]                   # a long beard
top = beard["pts"][0]["p"]
for d in beard["pts"]:
    p = d["p"]
    d["p"] = (p[0], top[1] + (p[1] - top[1]) * 1.3, top[2] + (p[2] - top[2]) * 2.1)
    d["rf"] *= 1.3
    d["rs"] *= 1.3
B["lineup"] = [("assets/models/toon/ranch/goat.glb", 1.233, -1.3), ("deer", 1.45, 1.6)]
BILLY = B


def grow(spec, k):
    """Every point and size times k (a buck stands about 8 % taller than the doe)."""
    for s in spec["trunk"]:
        s["c"] = (s["c"][0] * k, s["c"][1] * k)
        s["hh"] *= k
        s["w"] *= k
    for leg in spec["legs"]:
        for d in leg["pts"]:
            d["p"] = tuple(v * k for v in d["p"])
            d["rf"] *= k
            d["rs"] *= k
        leg["hoof"] = leg.get("hoof", 1.0) * k
    for t in spec["tubes"]:
        for d in t["pts"]:
            d["p"] = tuple(v * k for v in d["p"])
            d["rf"] *= k
            d["rs"] *= k
    for e in spec["ears"]:
        e["base"] = tuple(v * k for v in e["base"])
        e["tip"] = tuple(v * k for v in e["tip"])
        e["hh"] *= k
        e["th"] *= k
    for e in spec["eyes"]:
        e["c"] = tuple(v * k for v in e["c"])
        e["r"] *= k
        e["depth"] *= k
    spec["bones"] = [(n, p, tuple(v * k for v in h), tuple(v * k for v in t)) for (n, p, h, t) in spec["bones"]]
    spec["contact"] = {a: v * k for a, v in spec["contact"].items()}
    A = spec["anim"]
    for g in ("walk", "trot"):
        for key in ("stride", "lift_f", "lift_b", "drop", "bob"):
            A[g][key] *= k
    A["rest"]["down"] *= k
    A["rest"]["front_fold"] = tuple(v * k for v in A["rest"]["front_fold"])
    A["death"]["down"] *= k


grow(BILLY, 1.08)

if __name__ == "__main__":
    Q.run(BILLY)
