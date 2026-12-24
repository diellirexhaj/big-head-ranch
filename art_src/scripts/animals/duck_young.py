# The duckling: the chick's round fluffy frame with a duck's flat bill and webbed feet, all yellow.
# It is the young model of the duck ("duck_young"). Rebuild + pictures:   tools/art_animal_build.sh duck_young
import sys, os, copy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import birdlib as B
from chick import CHICK, LX

D = copy.deepcopy(CHICK)
D["name"] = "duck_young"
D["palette"] = {"coat": "#f6d34e", "speck": "#efc846", "light": "#fbe58e", "dark": "#e9bb3c", "beak": "#e38a3a",
                "leg": "#e5903c", "comb": "#d07a2a", "eye": "#17110c", "pupil": "#070504"}
D["coats"] = {"khaki": {"coat": "#7a5e3c", "speck": "#6a5034", "light": "#e6cf8c", "dark": "#4e3a24", "beak": "#4a4a3a", "leg": "#9a7a4a"},
              "black": {"coat": "#2c2925", "speck": "#3a3530", "light": "#e0cf96", "dark": "#1d1b19", "beak": "#3a3530", "leg": "#4a4038"}}
D.pop("beak")
D["nose_mat"] = "beak"
D["tubes"] = [{"sides": 6, "mats": ["beak"], "tip": False, "pts": [
    {"p": (0.0, -0.0735, 0.1040), "rf": 0.0050, "rs": 0.0068, "wt": {"Head": 1}, "t": (0.0, -1.0, -0.2)},
    {"p": (0.0, -0.0820, 0.1018), "rf": 0.0033, "rs": 0.0078, "wt": {"Head": 1}},
    {"p": (0.0, -0.0905, 0.0996), "rf": 0.0024, "rs": 0.0074, "wt": {"Head": 1}},
    {"p": (0.0, -0.0940, 0.0984), "rf": 0.0015, "rs": 0.0040, "wt": {"Head": 1}}]}]


def toe(tx, ty):
    return {"pts": [{"p": (LX, 0.0, 0.004), "rf": 0.0025, "rs": 0.0024, "wt": {"Foot.L": 1}},
                    {"p": (LX + tx, ty, 0.001), "rf": 0.0, "rs": 0.0, "wt": {"Foot.L": 1}}]}


D["legs"][0]["toes"] = [toe(0.0005, -0.018), toe(-0.008, -0.014), toe(0.009, -0.014)]
D["plates"] = D["plates"] + [{"pair": True, "pts": [(LX, 0.0, 0.0018), (LX + 0.009, -0.014, 0.0012), (LX + 0.0005, -0.018, 0.0012),
                                                     (LX - 0.008, -0.014, 0.0012)],
                              "n": (0, 0, 1), "th": 0.0012, "bulge": 0.0, "mat": "leg", "wt": {"Foot.L": 1}}]
D["lineup"] = [("assets/models/toon/ranch/duck.glb", 0.407, 0.42), ("assets/models/toon/ranch/chick.glb", 0.121, -0.30)]
DUCKLING = D

if __name__ == "__main__":
    B.run(DUCKLING)
