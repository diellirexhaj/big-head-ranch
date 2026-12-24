# The kid: a young goat made from the doe's numbers with young proportions (quadlib.young), not a shrunk doe.
#   blender -b --factory-startup -P art_src/scripts/animals/goat_young.py -- [--pics] [--noexport]
#   python tools/art_animal_sheets.py goat_young
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quadlib as Q
from goat import GOAT

KID = Q.young(GOAT, "goat_young")
# stands beside its mother and the pack deer in the comparison picture
KID["lineup"] = [("assets/models/toon/ranch/goat.glb", 1.233, -1.3), ("deer", 1.45, 1.6)]

if __name__ == "__main__":
    Q.run(KID)
