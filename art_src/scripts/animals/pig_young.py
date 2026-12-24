# The piglet: a young pig made from the sow's numbers with young proportions (quadlib.young), not a shrunk sow.
# Rebuild + pictures:   tools/art_animal_build.sh pig_young
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from pig import PIG

PIGLET = Q.young(PIG, "pig_young", size=0.42, legs=1.10, body=0.90, short=0.86, head=1.24, elbow=0.30, drop_tubes=())
PIGLET["lineup"] = [("assets/models/toon/ranch/pig.glb", 0.874, -1.3), ("assets/models/toon/ranch/goat_young.glb", 0.624, 1.2)]

if __name__ == "__main__":
    Q.run(PIGLET)
