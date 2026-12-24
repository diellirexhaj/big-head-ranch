# The lamb: a young sheep from the ewe's numbers (quadlib.young), with a short first fleece.
# Rebuild + pictures:   tools/art_animal_build.sh sheep_young
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from sheep import SHEEP

LAMB = Q.young(SHEEP, "sheep_young", size=0.58, drop_tubes=())
F = LAMB["fleece"]
F["thick"] = [t * 0.40 for t in F["thick"]]
F["legs"] = [(i, n, t * 0.40) for (i, n, t) in F["legs"]]
F["lump"] = 0.010
F["shorn"] = 0.005
LAMB["lineup"] = [("assets/models/toon/ranch/sheep.glb", 1.085, -1.3), ("assets/models/toon/ranch/goat_young.glb", 0.624, 1.2)]

if __name__ == "__main__":
    Q.run(LAMB)
