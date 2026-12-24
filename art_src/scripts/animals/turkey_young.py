# The poult (young turkey): the chick's frame a fifth bigger, longer-legged, buff with a darker back.
# It is the young model of the turkey ("turkey_young"). Rebuild + pictures:   tools/art_animal_build.sh turkey_young
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import birdlib as B
from chick import CHICK

K = 1.22


def grow(p):
    x, y, z = p
    return (x * K, y * K, z * K + 0.010 * min(1.0, max(0.0, (z - 0.005) / 0.025)))


P = B.remap(CHICK, grow, K, "turkey_young")
P["palette"] = dict(CHICK["palette"], coat="#c9a46a", speck="#b48c56", light="#e9d4a8", dark="#7a5a38", beak="#d8b48a",
                    leg="#d6b09a", comb="#d8b48a")
P["coats"] = {"white": {"coat": "#f1e6c8", "speck": "#e6d9b8", "light": "#f8f0dc", "dark": "#dccbaa"},
              "black": {"coat": "#3a3430", "speck": "#4a423a", "light": "#cdbb94", "dark": "#26211e", "beak": "#6a5a4a", "leg": "#8a7a6a"}}
P["paint"] = P["paint"] + [(1, 9, ["spine", 0], "dark")]           # a darker stripe down the back
P["lineup"] = [("assets/models/toon/ranch/turkey.glb", 0.906, 0.55), ("assets/models/toon/ranch/chick.glb", 0.121, -0.30)]
P["lineup_cam"] = (0.1, 0.4, 6.5)
POULT = P

if __name__ == "__main__":
    B.run(POULT)
