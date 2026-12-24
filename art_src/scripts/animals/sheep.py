# The ranch sheep (a Suffolk-type ewe: black wool-free face with a Roman nose, black legs and ears, a deep
# cream fleece). The shorn body under the fleece is its own skin; the fleece is a second mesh "Fleece" with
# the shape key "Shorn" (the game turns the key and hides the fleece when the sheep is shorn).
# Rebuild + pictures:   tools/art_animal_build.sh sheep
# Coats (by material name): Suffolk (the file), all cream, brown.
import sys, os, math, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from goat import GOAT, FX, HX

ALL = ["spine", 0, 1, 2, 3, 4, "belly"]
S = copy.deepcopy(GOAT)
S["name"] = "sheep"
S["palette"] = {"coat": "#d8cbb0", "dark": "#2b2624", "light": "#e6dac4", "horn": "#8f8468",
                "hoof": "#221c19", "muzzle": "#3a3330", "eye": "#7a5a2a", "pupil": "#100d0c", "wool": "#e8dcc2"}
S["mat_names"] = dict(GOAT["mat_names"], wool="Wool")
S["coat_name"] = "suffolk"
S["coats"] = {
    "cream": {"dark": "#d6c9ae", "muzzle": "#c9a99a", "hoof": "#6a5a4a", "eye": "#8a6a3a"},
    "brown": {"coat": "#7a5a40", "light": "#8a6a4e", "wool": "#6e4f38", "dark": "#3a2a20", "muzzle": "#4a3a30"},
}
# the body: the goat's frame, a little deeper and wider, the head longer with a Roman nose and no beard
tr = S["trunk"]
for i in range(2, 9):
    tr[i]["hh"] *= 1.06
    tr[i]["w"] *= 1.10
head = {12: (0.000, 0.004, 1.05, 1.08), 13: (-0.006, 0.012, 1.05, 1.15), 14: (-0.016, 0.016, 1.10, 1.25),
        15: (-0.028, 0.014, 1.15, 1.30), 16: (-0.036, 0.008, 1.10, 1.25)}
for i, (dy, dz, khh, kw) in head.items():
    tr[i]["c"] = (tr[i]["c"][0] + dy, tr[i]["c"][1] + dz)
    tr[i]["hh"] *= khh
    tr[i]["w"] *= kw
S["paint"] = [
    (11, 15, ALL, "dark"),               # black face
    (15, 15, ["belly", 4], "muzzle"),
]
S["rump_mat"] = "wool"
S["nose_mat"] = "muzzle"
for leg in S["legs"]:
    leg["mats"] = ["coat", "coat", "coat", "dark", "dark", "dark", "dark", "dark", "dark"]
# no horns, no beard; the tail is woolly
tail = S["tubes"][2]
tail["mats"] = ["wool"]
for d in tail["pts"]:
    d["rf"] *= 1.6
    d["rs"] *= 1.6
tail["pts"][-1]["p"] = (0.0, 0.506, 0.640)            # hangs down
tail["pts"][-2]["p"] = (0.0, 0.506, 0.690)
tail["pts"][0]["t"] = (0.0, 0.8, -0.3)
S["tubes"] = [tail]
# ears: out to the side and a little down, black
S["ears"] = [{"base": (0.058, -0.530, 1.010), "tip": (0.198, -0.500, 0.968), "hh": 0.032, "th": 0.010, "droop": -0.010,
              "mat_out": "dark", "mat_in": "dark", "wt": {"Ear.L": 1}}]
S["eyes"] = [{"c": (0.0640, -0.600, 1.010), "r": 0.0190, "depth": 0.012, "wt": {"Head": 1}}]
# the fleece: rump to the middle of the neck, the tops of the legs
S["fleece"] = {"span": (0, 10), "thick": [0.060, 0.105, 0.125, 0.132, 0.134, 0.132, 0.126, 0.112, 0.090, 0.066, 0.036],
               "sub": 2, "side": 1.18, "shorn": 0.008, "lump": 0.022,
               "legs": [(0, 5, 0.060), (1, 5, 0.068)], "key": "wool"}
S["lineup"] = [("cow", 1.55, -2.0), ("assets/models/toon/ranch/goat.glb", 1.233, 2.0)]

SHEEP = S

if __name__ == "__main__":
    Q.run(SHEEP)
