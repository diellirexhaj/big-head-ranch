# -*- coding: utf-8 -*-
"""Master plan of the new map ("Evergreen Valley") -> data/map_plan.json + top-down pictures.

Run:  python tools/map_plan_gen.py            (from the project folder)
The roads are AUTHORED here as named centre lines with a class. Everything else is DERIVED:
junction nodes (snapping + crossings), junction types, graded heights, bridges, lots with a front on
a street (the lot grammar), house numbers, place pads, drive times - and the checks that must stay 0.
The game never types a coordinate again: builders read data/map_plan.json (scripts/mapplan/map_plan.gd).
"""
import io, json, math, os, sys, heapq
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BOUNDS = (-1500.0, -1050.0, 1400.0, 1000.0)   # x0, z0, x1, z1 (x east, z south, metres)
RIM = 110.0                                     # forest + mountain rim inside the bounds: nothing is built there
# TWO FRAMES. This file is written in the TOWN frame (Old Town plaza near 150, 45; Main Street on z = 0), which keeps
# the street numbers readable. The game uses the PLAN frame = town frame + ORIGIN, chosen so that the ranch gate
# stands at (-168, 0) with the drive running west along z = 0 and the home clearing at height 0: exactly where
# today's ranch is. So every number of scripts/ranch_spots.gd, ranch_v2.gd, the land parcels and the build rules
# stays valid on the new map without touching them. Everything is moved by ORIGIN when the JSON is written.
ORIGIN = (682.0, -250.0)
def L(x, z): return [x - ORIGIN[0], z - ORIGIN[1]]                 # a point given in today's ranch numbers -> town frame
def LR(x, z, w, d): return [x - ORIGIN[0], z - ORIGIN[1], w, d]    # the same for a rectangle
HOME = LR(-282, -72, 128, 144)   # today's ranch clearing (RanchSpots.AREA) + 14 m: level, at height 0
HOME_BLEND = 40.0

# class: half width of the carriageway, sidewalk (or buffer) outside it, traffic speed m/s, player cruise m/s,
# max grade, lanes drawn, surface
CLASSES = {
    "highway": dict(w=14.0, walk=0.0, buffer=14.0, speed=24.0, cruise=30.0, grade=0.05, lanes=4, surface="asphalt", lots=False),
    "main":    dict(w=12.0, walk=3.0, buffer=0.0, speed=14.0, cruise=19.0, grade=0.06, lanes=2, surface="asphalt", lots=True),
    "road":    dict(w=9.0,  walk=0.0, buffer=5.0, speed=17.0, cruise=22.0, grade=0.07, lanes=2, surface="asphalt", lots=True),
    "street":  dict(w=8.0,  walk=2.0, buffer=0.0, speed=10.0, cruise=13.0, grade=0.07, lanes=2, surface="asphalt", lots=True),
    "lane":    dict(w=6.5,  walk=0.0, buffer=3.0, speed=11.0, cruise=15.0, grade=0.09, lanes=2, surface="dirt", lots=True),
    "alley":   dict(w=5.0,  walk=0.0, buffer=0.5, speed=5.0,  cruise=7.0,  grade=0.07, lanes=1, surface="asphalt", lots=False),
    "drive":   dict(w=5.0,  walk=0.0, buffer=2.0, speed=6.0,  cruise=10.0, grade=0.10, lanes=1, surface="gravel", lots=False),
}
# lot kinds: frontage, depth, front yard (setback of the building from the lot front), building box, gap between lots
LOTS = {
    "house": dict(front=22.0, depth=30.0, setback=6.0, bld=(12.0, 10.0), drive=True),
    "shop":  dict(front=14.0, depth=24.0, setback=0.6, bld=(12.5, 14.0), drive=False),
    "block": dict(front=24.0, depth=36.0, setback=1.0, bld=(22.0, 26.0), drive=False),
    "big":   dict(front=52.0, depth=46.0, setback=14.0, bld=(34.0, 22.0), drive=True),
    "rural": dict(front=54.0, depth=56.0, setback=18.0, bld=(14.0, 11.0), drive=True),
    "pocket": dict(front=12.0, depth=18.0, setback=1.0, bld=(8.0, 8.0), drive=False),   # leftover gaps in town: a pocket park or a small car park, on purpose
    "ruin":  dict(front=24.0, depth=28.0, setback=4.0, bld=(12.0, 10.0), drive=False),
}
CIRCLE_R = 11.0   # turning circle at the end of a cul-de-sac (kerb radius)
MAX_CUT = 3.5     # an ordinary lot is not made where its level pad would be cut or filled by more than this
MAX_CUT_PAD = 8.5 # a named place's pad may be cut deeper (a cliff behind the cave bar); more is a finding

# ------------------------------------------------------------------ authored: water, hills, roads
LAKE = dict(name="Glimmerfrost Lake", c=(-400.0, -512.0), rx=170.0, rz=108.0)
RIVERS = [
    dict(name="Silverrun (upper)", w=22.0, pts=[(-420, -1050), (-405, -800), (-400, -618)]),
    dict(name="Silverrun River", w=28.0, pts=[(-232, -512), (-60, -520), (120, -505), (240, -400), (330, -280), (355, -150),
                                               (355, 0), (355, 150), (380, 300), (430, 430), (520, 540), (700, 640), (1000, 660), (1400, 720)]),
]
HILLS = [  # x, z, radius, height (smooth bumps on a gently rolling base)
    (-960, -770, 270, 66),    # Snowcrown mountain (the castle stands on its very top)
    (-700, -180, 150, 26),    # Sled Hill
    (-650, 190, 120, 16),     # the ridge between the town road and the ranch valley (the road crosses its saddle)
    (-1040, -190, 260, 22),   # the rolling hills of Whitetail Meadows, north of the ranch valley
    (-1192, 135, 70, 9),      # Hill Top on the ranch (the best view)
    (-1120, 680, 240, 28),    # hills south of the ranch valley
    (1085, -400, 80, 24),     # Larkspur Ridge (hides the mansion from the ring)
    (1150, -560, 120, 20),    # Wolf Ridge
    (300, -780, 260, 22),     # Bear Woods rise
    (-150, -250, 160, 9),     # Maple Hill
    (680, -380, 220, 8),      # Pinewood Heights
    (120, 800, 200, -3),      # raceway bowl
]

R = []   # authored roads


def road(name, cls, pts, smooth=True, closed=False, lots=None, ends=(None, None), district="", note="", bridge_ok=True):
    R.append(dict(name=name, cls=cls, pts=[(float(x), float(z)) for x, z in pts], smooth=smooth, closed=closed,
                  lots=lots or {}, ends=list(ends), district=district, note=note))


# --- the ring (one fast road around the city) and the main roads between districts
road("Evergreen Ring", "highway", [(-460, 0), (-440, -200), (-330, -330), (-120, -430), (150, -560), (500, -610), (820, -590),
                                   (980, -420), (1010, -150), (1010, 150), (960, 420), (800, 560), (500, 590), (150, 585),
                                   (-200, 540), (-400, 380), (-455, 180)], closed=True, district="ring")
road("Main Street", "main", [(-460, 0), (-250, 0), (-200, 0), (0, 0), (100, 0), (200, 0), (302, 0), (420, 0), (520, 0), (620, 0), (720, 0), (820, 0), (920, 0), (1015, 0)],   # ends on the ring
     smooth=False, lots={"L": "shop", "R": "shop"}, district="oldtown")
road("Holly Street", "main", [(-120, -430), (-40, -330), (0, -230), (0, -100), (0, 0), (0, 90), (0, 230), (0, 390), (-10, 480), (-20, 573.51)],   # ends on the ring (the roundabout), where Raceway Road begins
     lots={"L": "house", "R": "house"}, district="oldtown")
road("Juniper Avenue", "main", [(621.4, -614.15), (620, -500), (620, -350), (620, -200), (620, -100), (620, 0), (620, 100), (620, 200), (620, 330), (620, 450), (620, 588)],
     smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Mill Road", "main", [(0, -230), (150, -236), (300, -206), (420, -200), (520, -200), (620, -200), (720, -200), (820, -200), (935, -200), (1008, -200)],
     lots={"L": "block", "R": "block"}, district="downtown")
road("Foundry Road", "main", [(0, 230), (150, 236), (322, 216), (420, 200), (520, 200), (620, 200), (720, 200), (820, 200), (1005, 205)],
     lots={"L": "block", "R": "block"}, district="downtown")
road("Airport Road", "main", [(960, 420), (1002, 443), (1012, 525), (975, 625), (940, 690)], district="airport")
road("Terminal Loop", "street", [(940, 690), (870, 715), (940, 745), (1010, 715)], closed=True, district="airport")
road("Hangar Lane", "street", [(870, 715), (760, 715), (650, 715)], smooth=False, ends=(None, "circle"), district="airport")
# --- New Evergreen downtown: a real grid (100 m blocks), two service alleys in the core
road("Quay Avenue", "street", [(420, -200), (420, -100), (420, 0), (420, 100), (420, 200)], smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Larch Avenue", "street", [(520, -200), (520, -100), (520, 0), (520, 100), (520, 200)], smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Hazel Avenue", "street", [(720, -200), (720, -100), (720, 0), (720, 100), (720, 200)], smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Station Avenue", "street", [(820, -200), (820, -100), (820, 0), (820, 100), (820, 200), (820, 330)], smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Frost Street", "street", [(420, -100), (520, -100), (620, -100), (720, -100), (820, -100), (920, -100)], smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Ember Street", "street", [(420, 100), (520, 100), (620, 100), (720, 100), (820, 100), (920, 100)], smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Depot Street", "street", [(920, -100), (920, 0), (920, 100)], smooth=False, lots={"L": "block", "R": "block"}, district="downtown")
road("Tinsel Alley", "alley", [(520, -50), (620, -50), (720, -50)], smooth=False, district="downtown")
road("Lantern Alley", "alley", [(520, 50), (620, 50), (720, 50)], smooth=False, district="downtown")
# --- Old Town (west bank): short blocks around the plaza, the river drive
road("Gingerbread Lane", "street", [(0, -100), (100, -100), (200, -100), (304, -100)], smooth=False, lots={"L": "shop", "R": "shop"}, district="oldtown")
road("Clocktower Street", "street", [(0, 90), (100, 90), (200, 90), (308, 90)], smooth=False, lots={"L": "shop", "R": "shop"}, district="oldtown")
road("Bell Street", "street", [(100, -100), (100, 0), (100, 90)], smooth=False, lots={"L": "shop", "R": "shop"}, district="oldtown")
road("Chapel Street", "street", [(200, -232), (200, -100), (200, 0), (200, 90)], smooth=False, lots={"L": "shop", "R": "shop"}, district="oldtown")
road("Riverside Drive", "street", [(300, -206), (305, -100), (302, 0), (308, 90), (322, 216), (330, 330), (300, 440), (150, 480), (-10, 480)],
     lots={"L": "house", "R": "house"}, district="riverside")
# --- Maple Hill (north-west): a collector, a crescent, one real cul-de-sac
road("Maple Lane", "street", [(-250, 0), (-255, -100), (-225, -215), (-130, -285), (-40, -330)], lots={"L": "house", "R": "house"}, district="maple")
road("Sugarplum Street", "street", [(-255, -100), (-130, -100), (0, -100)], smooth=False, lots={"L": "house", "R": "house"}, district="maple")
road("Chestnut Crescent", "street", [(-253, -55), (-340, -75), (-375, -150), (-320, -215), (-225, -215)], lots={"L": "house", "R": "house"}, district="maple")
road("Mistletoe Court", "street", [(-130, -100), (-130, -190)], smooth=False, ends=(None, "circle"), lots={"L": "house", "R": "house"}, district="maple")
# --- Riverside (south-west)
road("Birch Loop", "street", [(-200, 0), (-205, 90), (-250, 240), (-180, 350), (-60, 388), (0, 390)], lots={"L": "house", "R": "house"}, district="riverside")
road("Willow Way", "street", [(-205, 90), (-100, 90), (0, 90)], smooth=False, lots={"L": "house", "R": "house"}, district="riverside")
road("Snowdrop Street", "street", [(-250, 240), (-120, 236), (0, 230)], lots={"L": "house", "R": "house"}, district="riverside")
road("Candy Cane Court", "street", [(-224, 152), (-305, 160)], smooth=False, ends=(None, "circle"), lots={"L": "house", "R": "house"}, district="riverside")
road("Pond Lane", "street", [(150, 236), (160, 330), (100, 388), (0, 390)], lots={"L": "house", "R": "house"}, district="riverside")
# --- Pinewood Heights (north-east)
road("Pinewood Loop", "street", [(520, -200), (515, -300), (480, -420), (540, -505), (620, -500), (720, -500), (800, -430), (825, -300), (820, -200)],
     lots={"L": "house", "R": "house"}, district="pinewood")
road("Spruce Avenue", "street", [(508, -350), (620, -350), (720, -350), (822, -350)], smooth=False, lots={"L": "house", "R": "house"}, district="pinewood")
road("Nutcracker Court", "street", [(720, -350), (720, -428)], smooth=False, ends=(None, "circle"), lots={"L": "house", "R": "house"}, district="pinewood")
road("Garland Street", "street", [(825, -300), (930, -300), (935, -200)], lots={"L": "house", "R": "house"}, district="pinewood")
# --- Motor Mile and the works (south-east)
road("Motor Mile", "main", [(620, 330), (820, 330), (900, 350), (960, 420)], lots={"L": "big", "R": "big"}, district="works")
road("Sawmill Street", "street", [(620, 450), (760, 455), (820, 400), (820, 330)], lots={"L": "big", "R": "big"}, district="works")
# --- country roads: every one is part of a loop
road("Valley Road", "road", [(-460, 0), (-560, 30), (-700, 130), (-800, 250)], lots={"L": "rural", "R": "rural"}, district="valley")
road("Old Creek Lane", "road", [(-800, 250), (-815, 430), (-700, 580), (-470, 670), (-200, 700), (-20, 680)], lots={"L": "rural", "R": "rural"}, district="valley")
road("Raceway Road", "road", [(-20, 573.51), (-20, 680)], district="raceway")
road("Paddock Lane", "street", [(-20, 680), (40, 705)], ends=(None, "lot"), district="raceway")
road("Dragway Lane", "lane", [(-200, 700), (-200, 792)], smooth=False, ends=(None, "lot"), district="raceway")
road("Ranch Drive", "drive", [(-800, 250), (-850, 250), (-898, 250)], smooth=False, ends=(None, "lot"), district="ranch",
     note="from Valley Road through the gate (plan frame -168, 0) to the yard, where today's ranch drive ends")
road("Meadow Track", "lane", [(-620, -120), (-700, -150), (-790, -160)], ends=(None, "circle"), district="whitetail",
     note="dirt road to the Whitetail Meadows trailhead: sign, turning circle, room to park a pickup and trailer")
road("Lakeshore Drive", "lane", [(-330, -330), (-352, -354), (-400, -352), (-470, -350), (-590, -400), (-640, -520), (-590, -650), (-420, -690), (-250, -660), (-100, -610),
                                 (40, -625), (120, -622), (142, -598), (150, -560)],
     district="lake")
road("Sled Hill Road", "lane", [(-560, 30), (-620, -120), (-610, -280), (-590, -400)], lots={"L": "rural", "R": "rural"}, district="valley")
road("Castle Road", "lane", [(-640, -520), (-760, -505), (-880, -530), (-960, -590), (-880, -620), (-800, -650), (-880, -690), (-980, -660),
                             (-1070, -690), (-1120, -755), (-1095, -800), (-1040, -780)], ends=(None, "circle"), district="castle",
     note="the mountain road: three hairpins, about a kilometre, never steeper than a lane may be")
road("Bear Woods Road", "lane", [(621.4, -614.15), (650, -760), (520, -870), (250, -850), (-50, -750), (-100, -610)], district="bearwoods")   # meets Lakeshore Drive near square
road("Old Mill Road", "lane", [(820, -590), (900, -680), (1000, -720)], district="ruins")
road("Hollow Street", "lane", [(1000, -720), (1100, -700), (1220, -740), (1240, -860), (1120, -920), (1000, -860)], closed=True, lots={"L": "ruin", "R": "ruin"}, district="ruins")
road("Mill Row", "lane", [(1100, -700), (1130, -810), (1120, -920)], lots={"L": "ruin", "R": "ruin"}, district="ruins")
road("(unsigned lane)", "drive", [(1013, -330), (1065, -345), (1100, -330), (1150, -350), (1185, -400)], ends=(None, "circle"), district="mansion",
     note="no sign, looks like a logging track from the ring; the gate stands after the bend, out of sight")
road("Station Road", "street", [(1015, 0), (1082, 0)], smooth=False, ends=(None, "circle"), district="station")

RAIL = [(1136, 110), (1136, -60), (1140, -200), (1142, -330), (1120, -520), (1092, -672)]   # old branch line: station -> the mill (no trains)
RAIL_OUT = [(1136, 110), (1145, 300), (1235, 470), (1400, 560)]

# ------------------------------------------------------------------ authored: districts, wild areas, the ranch
DISTRICTS = [
    dict(id="oldtown", name="Old Town", kind="town", poly=[(-10, -240), (310, -215), (320, 100), (-10, 100)], budget=dict(draws=900, tris=450000),
         why="the historic heart on the west bank: plaza, shops, chapel - where the valley road has always crossed the river"),
    dict(id="downtown", name="New Evergreen", kind="city", poly=[(400, -215), (1000, -215), (1000, 215), (400, 215)], budget=dict(draws=1000, tris=600000),
         why="the newer city on the flat east bank between the river and the railway: a grid, tall fronts, casino, cinema, arcade"),
    dict(id="maple", name="Maple Hill", kind="homes", poly=[(-450, -10), (-440, -200), (-330, -320), (-120, -420), (-10, -240), (-10, -10)], budget=dict(draws=600, tris=300000),
         why="the old family neighbourhood on the gentle hill north-west of Old Town"),
    dict(id="riverside", name="Riverside", kind="homes", poly=[(-450, 10), (-10, 10), (-10, 100), (320, 100), (340, 440), (150, 575), (-200, 530), (-395, 375)], budget=dict(draws=600, tris=300000),
         why="homes on the river meadow south of Old Town, the river drive along the bank"),
    dict(id="pinewood", name="Pinewood Heights", kind="homes", poly=[(440, -215), (1000, -215), (975, -420), (820, -580), (500, -600), (440, -420)], budget=dict(draws=600, tris=300000),
         why="the newer suburb above downtown, the avenues simply carry on north into a loop"),
    dict(id="works", name="Motor Mile & the Works", kind="industry", poly=[(540, 215), (1000, 215), (955, 420), (800, 550), (560, 575), (540, 480)], budget=dict(draws=500, tris=300000),
         why="noisy trades sit downwind by the ring exit to the airport: dealership row, garage, mills"),
    dict(id="airport", name="Northwind Airfield", kind="airport", poly=[(540, 680), (1340, 680), (1340, 930), (540, 930)], budget=dict(draws=350, tris=200000),
         why="the only big flat plain, across the river, clear approaches east and west"),
    dict(id="ranch", name="The Ranch (your valley)", kind="ranch", poly=[(-1250, 80), (-850, 80), (-850, 420), (-1250, 420)], budget=dict(draws=700, tris=400000),
         why="its own valley behind a ridge, 45 seconds from town"),
    dict(id="lake", name="Glimmerfrost Lake", kind="park", poly=[(-650, -330), (-300, -330), (-180, -480), (-240, -700), (-600, -700), (-660, -520)], budget=dict(draws=350, tris=200000),
         why="the ring runs along the south shore: everybody driving round sees the ice and the rink"),
    dict(id="castle", name="Snowcrown Castle", kind="landmark", poly=[(-1180, -960), (-700, -960), (-700, -500), (-1180, -560)], budget=dict(draws=500, tris=350000),
         why="on its mountain in the north-west, seen from the whole valley: the landmark you steer by"),
    dict(id="bearwoods", name="Bear Woods", kind="wild", poly=[(-80, -930), (780, -930), (780, -650), (200, -640), (-80, -650)], budget=dict(draws=250, tris=150000),
         why="deep forest north of the ring; the bear lives here"),
    dict(id="ruins", name="Hollowbrook (the ruined town)", kind="ruins", poly=[(960, -940), (1280, -940), (1280, -660), (960, -660)], budget=dict(draws=600, tris=350000),
         why="the far north-east corner at the dead end of the old branch line: fenced, one gate"),
    dict(id="mansion", name="Starfall House (hidden)", kind="secret", poly=[(1155, -500), (1290, -500), (1290, -60), (1225, -60), (1225, -300), (1155, -300)], budget=dict(draws=400, tris=250000),
         why="behind Larkspur Ridge and the old railway; no sign on the ring"),
    dict(id="raceway", name="Frostbite Raceway & Drag Strip", kind="fun", poly=[(-660, 640), (460, 640), (460, 880), (-660, 880)], budget=dict(draws=400, tris=250000),
         why="south of the ring where noise bothers nobody"),
    dict(id="valley", name="Farms of the West Valley", kind="farms", poly=[(-840, -100), (-640, -430), (-470, -330), (-470, 420), (-60, 600), (-60, 790), (-900, 790), (-900, 520), (-760, 240)], budget=dict(draws=400, tris=250000),
         why="neighbours' farms line the country road between town and your ranch"),
    dict(id="whitetail", name="Whitetail Meadows", kind="wild", poly=[(-1380, -330), (-820, -330), (-770, -180), (-800, -60), (-1380, -40)], budget=dict(draws=200, tris=120000),
         why="rolling meadows north of the ranch valley: deer and hares, no predators; a dirt track from Sled Hill Road"),
    dict(id="wolfridge", name="Wolf Ridge", kind="wild", poly=[(900, -650), (1290, -650), (1290, -500), (1150, -500), (1150, -310), (1070, -310), (1045, -430), (960, -560)], budget=dict(draws=200, tris=120000),
         why="the forested ridge between Hollowbrook and Starfall House: the hidden lane runs through it"),
    dict(id="station", name="Evergreen Station", kind="landmark", poly=[(1040, -70), (1150, -70), (1150, 120), (1040, 120)], budget=dict(draws=200, tris=120000),
         why="Main Street ends at the station front: a landmark closes the view at both ends of the street"),
]
# Wild areas (design 9.1 and 13.1; ids are what HuntExt.zone_at() answers). predators=False: a hunting ground only.
# signs: where a road or path enters - a wooden sign with a paw (or antlers) stands there.
WILD = [
    dict(id="bear_woods", name="Bear Woods", animals=["bear", "deer", "boar"], predators=True,
         poly=[(-80, -930), (780, -930), (780, -650), (200, -640), (-80, -650)], signs=[(640, -650), (-80, -640), (250, -640)]),
    dict(id="wolf_ridge", name="Wolf Ridge", animals=["wolf", "deer", "boar"], predators=True,
         poly=[(900, -650), (1290, -650), (1290, -500), (1150, -500), (1150, -310), (1070, -310), (1045, -430), (960, -560)],
         signs=[(1072, -338), (905, -655)]),
    dict(id="hollowbrook", name="Hollowbrook", animals=["wild_dog", "wolf"], predators=True,
         poly=[(965, -740), (990, -690), (1100, -668), (1240, -700), (1272, -860), (1140, -950), (990, -900), (965, -770)], signs=[(992, -716)]),
    dict(id="whitetail_meadows", name="Whitetail Meadows", animals=["deer", "hare"], predators=False,
         poly=[(-1380, -330), (-820, -330), (-770, -180), (-800, -60), (-1380, -40)], signs=[(-792, -166)]),
]

# The ranch (design 7.1). The start seat builds the run-down things at these spots; the land seat lays its
# parcels in the wild belt. Zone rects are [x, z, w, d].
RANCH = dict(
    plot=LR(-568, -170, 400, 340),                 # 400 x 340 m = 13.6 hectares (today's ranch is 100 x 116 m; the design asks at least 320 x 280)
    gate=L(-168, 0), gate_road="Ranch Drive", yard=L(-225, 0),
    home=LR(-268, -58, 100, 116),                  # today's ranch clearing (RanchSpots.AREA): the home yard at the gate, level, height 0
    fence="old rail fence with gaps on all four sides; forest behind it on three, the county road on the fourth",
    zones=[dict(id="yard", rect=LR(-268, -58, 100, 116), use="home yard at the gate (today's ranch clearing): cabin, porch, well, tool shed with the saw bench, woodpile, parking pad, the first field block, the old barn and coop"),
           dict(id="parcels", rect=LR(-292, -72, 124, 198), use="the nine wild parcels of the land seat round the home yard (unchanged numbers)"),
           dict(id="barn_meadow", rect=LR(-400, -50, 100, 100), use="Barn Meadow: flat, for animal houses with yards and barns"),
           dict(id="fields", rect=LR(-275, -165, 105, 85), use="room for more fields north of the home yard"),
           dict(id="hill_top", rect=LR(-560, -165, 100, 100), use="Hill Top: the best view, for a big house"),
           dict(id="woodlot", rect=LR(-440, -165, 160, 80), use="woodlot: at least 120 trees on the plot itself"),
           dict(id="west_meadow", rect=LR(-560, -55, 150, 120), use="open meadow for the players' own layout"),
           dict(id="creek_pasture", rect=LR(-560, 75, 250, 60), use="Creek Pasture: flat meadow with the pond and the creek"),
           dict(id="pond", rect=LR(-437, 90, 34, 28), use="small pond (later fishing, ducks)"),
           dict(id="far_meadow", rect=LR(-560, 138, 240, 30), use="Far Meadow: a flat strip 240 x 30 m kept free for the ranch airstrip")],
    # the design's 24 ranch spots, at the numbers scripts/spots.gd derives from RanchSpots today (so both maps agree)
    spots=dict(gate=L(-168, 0), mailbox=L(-170, 6), cabin_door=L(-241, -32), cabin_bed=L(-238, -32), cabin_stove=L(-246, -32), cabin_shelf=L(-246, -34),
               toolbox=L(-246, -30), roof_hole_1=L(-248, -32), roof_hole_2=L(-244, -32), porch_chair=L(-238, -30), well=L(-237, -8), shed=L(-197, -36),
               saw_bench=L(-201, -36), woodpile=L(-238.5, -41), parking=L(-240, 30), barn_site=L(-250, 30), barn_stall_3=L(-250, 30), coop_site=L(-208.5, 45.5),
               coop_gap_1=L(-214, 45.5), coop_gap_2=L(-208.5, 40), coop_gap_3=L(-203, 45.5), field_block_1=L(-212, -38), woodlot=L(-360, -125), far_meadow=L(-440, 153)),
    wild_ring=90.0,   # wild forest to clear around the plot on the north, west and south sides
)


# reserved ground: no automatic lots here (parks, squares, special pads). [name, x, z, w, d]
RESERVED = [
    ["Old Town Plaza", 106, 6, 88, 78],
    ["Riverbank Park (west)", 312, -200, 26, 400], ["Quay Gardens (east bank)", 372, -200, 40, 400],
    ["The ranch and its wild belt", -1340, -10, 490, 520],
    ["Runway, taxiway and apron", 560, 800, 780, 110],
    ["Drag strip", -650, 800, 420, 26],
    ["Hollowbrook square", 1068, -836, 48, 44],
    ["Starfall airstrip", 1240, -305, 30, 240],
]
# ground features that are not streets (drawn and built from here; nothing else may stand on them)
FEATURES = [
    dict(id="runway", name="Runway 09/27 (760 m)", kind="runway", w=30.0, pts=[(570, 880), (1330, 880)]),
    dict(id="taxiway", name="Taxiway", kind="taxiway", w=12.0, pts=[(600, 880), (640, 830), (1260, 830), (1300, 880)]),
    dict(id="apron", name="Apron", kind="apron", rect=[700, 806, 420, 20]),
    dict(id="dragstrip", name="Snowblast Dragway (402 m)", kind="strip", w=14.0, pts=[(-232, 813), (-640, 813)]),
    dict(id="circuit", name="Frostbite Raceway circuit", kind="track", w=14.0, closed=True,
         pts=[(130, 700), (300, 680), (420, 720), (440, 800), (360, 850), (240, 815), (150, 850), (105, 780)]),
    dict(id="plaza", name="Old Town Plaza (the big tree, the clock, the Ranch Goods Stall)", kind="square", rect=[106, 6, 88, 78]),
    dict(id="hb_square", name="Hollowbrook square", kind="square", rect=[1068, -836, 48, 44]),
    dict(id="ruin_fence", name="Hollowbrook fence (one chained gate at Old Mill Road)", kind="fence", closed=True,
         pts=[(965, -740), (990, -690), (1100, -668), (1240, -700), (1272, -860), (1140, -950), (990, -900), (965, -770)], gate=[1000, -720]),
    dict(id="hb_gate", name="Hollowbrook chained gate", kind="gate", pts=[(1000, -720)]),
    dict(id="hide_road_gate", name="Gate on the hidden lane (after the bend, unseen from the ring)", kind="gate", pts=[(1150, -350)]),
    dict(id="sf_strip", name="Starfall airstrip (230 m)", kind="runway", w=22.0, pts=[(1255, -300), (1255, -70)]),
    dict(id="ranch_gate", name="Ranch gate (arch, mailbox)", kind="gate", pts=[tuple(L(-168, 0))]),
    dict(id="ranch_strip", name="Far Meadow (ranch airstrip later, 240 m)", kind="strip", w=22.0, pts=[tuple(L(-560, 153)), tuple(L(-320, 153))]),
    dict(id="ranch_pond", name="Ranch pond", kind="pond", rect=LR(-437, 90, 34, 28)),
    # the Big Freeze ice rink lies ON the frozen lake (cleared ice, flags round it), 3 m inside the shore below the rink
    # village's pad (cabins, benches, cocoa hut, pad_rink on Lakeshore Drive); a path runs from the pad to the ice
    dict(id="rink_ice", name="The Big Freeze ice rink (on Glimmerfrost Lake)", kind="ice_rink", rect=LR(199, -736, 165, 65), yaw=0.0),
    dict(id="rink_path", name="Path from the rink village to the ice", kind="path", w=3.0, pts=[tuple(L(281.5, -626.0)), tuple(L(281.5, -671.0))]),
]
# level ground (the land is flattened to one height here and blended over `blend` metres): [id, x, z, w, d, blend]
FLATS = [
    ["airfield", 560, 800, 780, 110, 30.0], ["dragstrip", -650, 804, 420, 18, 14.0], ["sf_strip", 1242, -305, 26, 240, 16.0],
    ["far_meadow"] + LR(-560, 138, 240, 30) + [12.0], ["plaza", 106, 6, 88, 78, 4.0],
    ["hb_square", 1068, -836, 48, 44, 6.0], ["barn_meadow"] + LR(-400, -50, 100, 100) + [12.0], ["creek_pasture"] + LR(-560, 75, 250, 60) + [16.0],
    ["castle_rock", -1055, -825, 155, 145, 45.0],
    ["hill_top"] + LR(-532, -137, 44, 44) + [18.0],   # Hill Top's summit: a level 44 x 44 m for a big house with the best view   # the mountain's top is a level shelf for the castle (no pit round its walls)
]



def pad(id, name, kind, road_name, near, w, d, setback=4.0, today="", note="", buys=False, level=True, bld=None):
    """bld = (width, depth) of the level box behind the door line (default 70 % x 55 % of the pad)"""
    PADS.append(dict(id=id, name=name, kind=kind, road=road_name, near=near, w=w, d=d, setback=setback, today=today, note=note, buys=buys, level=level, bld=bld))


def assign(id, name, kind, road_name, near, today="", note="", buys=False):
    ASSIGN.append(dict(id=id, name=name, kind=kind, road=road_name, near=near, today=today, note=note, buys=buys))


PADS = []
ASSIGN = []
# --- big places get their own pad: a rectangle with its front on a named street (door faces that street).
#     Names are the game design's (docs/full/GAME_DESIGN.md, 10.3 and 16). buys=True: the shop has a buying door at the kerb.
pad("casino", "The Lucky Reindeer (casino)", "fun", "Main Street", (470, 30), 70, 60, 3, "CasinoExt (New Evergreen)")
pad("cinema", "Snow Globe Picture House", "fun", "Main Street", (770, -30), 60, 56, 3, "CinemaExt at (252,240)")
pad("arcade", "Pixel Sleigh Arcade", "fun", "Ember Street", (670, 80), 44, 34, 2, "ArcadeExt")
pad("bank_hq", "Snowcap Savings", "shop", "Main Street", (570, -30), 44, 34, 2, "MoneyExt bank", buys=True)
pad("cityhall", "City Hall & Sheriff", "civic", "Main Street", (770, 30), 60, 50, 6, "police start (police_nav)")
pad("gym", "Snowglove Gym (boxing ring)", "fun", "Frost Street", (570, -120), 44, 34, 2, "NEW: boxing")
pad("hotel", "Marshmallow Motel", "shop", "Main Street", (870, 30), 60, 44, 4, "MapDense business")
pad("carpark", "Juniper Car Park", "parking", "Ember Street", (570, 120), 60, 50, 1, "NEW: parked cars use it")
pad("market", "FreshMart", "shop", "Main Street", (670, 30), 44, 34, 2, "SHOP_SPOTS.market + Pallet market stalls", buys=True)
pad("clinic", "Doc Hazel's Clinic", "shop", "Frost Street", (870, -80), 40, 34, 3, "SHOP_SPOTS.clinic")
pad("dealer", "Sleighway Motors (cars, trucks, tractor, trailers)", "shop", "Motor Mile", (720, 360), 110, 60, 16, "SHOP_SPOTS.dealer + MapDense.CAR_LOT; now a real lot", buys=True)
pad("tuning", "Tinsel & Torque (tuning)", "shop", "Motor Mile", (720, 300), 60, 46, 12, "TuningExt at (262,193)")
pad("garage", "Wrench & Wreath (garage)", "shop", "Motor Mile", (655, 300), 50, 46, 12, "SHOP_SPOTS.garage")
pad("gas2", "Snowcap Gas (Motor Mile)", "shop", "Motor Mile", (870, 310), 44, 34, 10, "SHOP_SPOTS.gas2")
pad("lumber", "Timberline Lumber Mill", "work", "Sawmill Street", (700, 490), 80, 50, 12, "MapExpansion._lumber_mill: logs in, planks out", buys=True)
pad("trailers", "Sleighway trailer yard", "shop", "Sawmill Street", (700, 420), 70, 40, 10, "NEW: stock and flat trailers to rent and buy")
pad("gas", "Snowcap Gas (west gate)", "shop", "Main Street", (-340, 30), 44, 34, 10, "SHOP_SPOTS.gas")
pad("butcher", "The Honest Cut (butcher)", "shop", "Main Street", (238, -22), 22, 26, 0.6, "NEW (design 10.3): buys all meat and hides", buys=True)
pad("furniture", "Hearth & Home (furniture)", "shop", "Main Street", (262, 22), 28, 26, 0.6, "NEW (design 10.3)")
pad("outfitters", "Bonk & Bramble Outfitters", "shop", "Main Street", (60, 22), 26, 26, 0.6, "CombatExt shop (gun rack wall inside)", buys=True)
pad("chapel", "Chapel", "civic", "Chapel Street", (230, -160), 34, 40, 8, "MapDressing._chapel")
pad("library", "Old Town Library", "civic", "Gingerbread Lane", (150, -130), 40, 30, 3, "MapExpansion back street")
pad("watertower", "Water tower", "landmark", "Gingerbread Lane", (50, -130), 24, 24, 4, "MapDressing._water_tower")
pad("toyworks", "Toy workshop", "work", "Chapel Street", (170, -170), 40, 34, 4, "MapDense._toy_workshop")
pad("radio", "Radio station", "civic", "Mill Road", (100, -265), 40, 34, 6, "MapDense._radio_station")
pad("xmasmarket", "Christmas Market", "xmas", "Clocktower Street", (150, 120), 70, 30, 2, "MapDressing._xmas_market", level=False)
pad("funfair", "Fun fair", "fun", "Riverside Drive", (285, 290), 60, 44, 6, "MapDense._fun_fair", level=False)
pad("windmillgreen", "Windmill Green", "park", "Pond Lane", (120, 285), 46, 36, 4, "HomesExt Windmill Green", level=False)
pad("snowmanpark", "Snowman park", "park", "Sugarplum Street", (-190, -140), 60, 50, 3, "MapDense._snowman_park", level=False)
pad("school", "Maple Hill School", "civic", "Maple Lane", (-190, -260), 60, 44, 8, "NEW (gives the hill a centre)")
pad("rink", "The Big Freeze Rink & Cocoa Cabins", "fun", "Lakeshore Drive", (-400, -372), 60, 26, 2, "WinterExt rink (moved from (-252,166) onto the real lake shore)")   # a 165 x 65 pad does not fit between this curving road and the lake (see MAP_PLAN 5)
pad("pondpark", "Lake park & warming hut", "park", "Lakeshore Drive", (-585, -455), 36, 26, 3, "MapDressing._pond_park", level=False)
pad("cavebar", "The Hollow Note (cave bar)", "fun", "Castle Road", (-880, -648), 50, 30, 2, "CaveExt at (0,-398): now cut into the cliff above the second leg of Castle Road",
    bld=(16.0, 26.0))   # the level box: a 14 m forecourt (path, lanterns, parking) + the 10 m tunnel and its rocks; the mountain rises behind
pad("castle", "Snowcrown Castle", "landmark", "Castle Road", "head", 120, 110, 8, "PoiCastle",
    bld=(112.0, 96.0))   # the castle AND its forecourt on the summit; Castle Road arrives at the forecourt gate
pad("sledhill", "Sled Hill", "fun", "Sled Hill Road", (-660, -200), 60, 40, 4, "MapExpansion._sled_hill", level=False)
pad("treefarm", "Tree farm", "farm", "Sled Hill Road", (-570, -260), 70, 60, 8, "MapDense._tree_farm", level=False)
pad("livestock", "Bramble Livestock Market (yard, ramp, trailers)", "shop", "Valley Road", (-745, 150), 90, 70, 18,
    "SHOP_SPOTS.livestock: now a yard at the corner of your drive - pens, a loading ramp, room for a pickup with a trailer to turn", buys=True)
pad("auction", "Horse auction & grandstand", "farm", "Old Creek Lane", (-760, 360), 80, 60, 10, "MapDressing._horse_auction / _grandstand")
pad("snowberry", "Snowberry Farm", "farm", "Valley Road", (-540, -20), 70, 60, 10, "EXTRA_FLAT Snowberry Farm")
pad("windmills", "Windmills", "landmark", "Old Creek Lane", (-640, 660), 80, 60, 12, "MapExpansion._windmills")
pad("raceway", "Frostbite Raceway (paddock)", "fun", "Paddock Lane", "head", 70, 50, 2, "PoiRaceway: circuit lies east of the paddock inside the district")
pad("dragstrip", "Snowblast Dragway (staging)", "fun", "Dragway Lane", "head", 60, 40, 2, "RacingExt DragStrip: the 402 m strip runs west from here")
pad("campground", "Campground", "fun", "Bear Woods Road", (700, -770), 70, 60, 6, "MapExpansion._campground", level=False)
pad("northpole", "North Pole Lodge", "xmas", "Bear Woods Road", (390, -900), 70, 50, 6, "MapExpansion._north_pole")
pad("range", "Bramble's Range", "fun", "Bear Woods Road", (120, -830), 70, 50, 6, "CombatExt GunRange: out of earshot of the houses")
pad("meadows_trailhead", "Whitetail Meadows trailhead", "wild", "Meadow Track", "head", 40, 30, 2, "NEW (design 9.1): sign with antlers, parking for a pickup and trailer", level=False)
pad("hb_school", "Hollowbrook schoolhouse (ruin)", "ruin", "Hollow Street", (1050, -885), 40, 30, 5, "NEW (story chapter 5)")
pad("hb_workshop", "The Thistle workshop (ruin)", "ruin", "Mill Row", (1150, -760), 40, 34, 5, "NEW (story)")
pad("hb_tower", "Hollowbrook clock tower (the Star frame)", "ruin", "Hollow Street", (1250, -800), 30, 30, 5, "NEW (story chapter 8): the far, east end of the town")
pad("ruin_mill", "The old mill (ruin)", "ruin", "Mill Row", (1160, -850), 60, 50, 6, "NEW: end of the old branch line")
pad("mansion", "Starfall House", "secret", "(unsigned lane)", "head", 80, 60, 10, "NEW: the hidden mansion (kitchen door, hall, workshop)")
pad("station", "Evergreen Station", "landmark", "Station Road", "head", 60, 26, 3, "MapExpansion._train_station")
pad("terminal", "Northwind Airfield office", "airport", "Terminal Loop", (940, 790), 90, 36, 4, "NEW (design 12.7): Juno's office, the freight board")
pad("hangars", "Hangars 1 to 4", "airport", "Hangar Lane", (740, 760), 100, 44, 6, "NEW: hangar 3 holds the Barn Swallow")
# --- small named places take an ordinary lot on their street (nearest free lot to the point)
for nid, nm, pt, td, by in [
        ("general", "Holly's General & Seed", (24, -20), "SHOP_SPOTS.general", True), ("diner", "Jingle Diner", (44, -20), "SHOP_SPOTS.diner", True),
        ("post", "Old Town Post Office (order board)", (64, -20), "SHOP_SPOTS.post", False), ("bank", "Old Town Savings", (150, -20), "SHOP_SPOTS.bank", True),
        ("hardware", "Nailed It Hardware", (175, -20), "SHOP_SPOTS.hardware", True), ("clothes", "Cozy Threads", (24, 20), "SHOP_SPOTS.clothes", True),
        ("coffee", "The Mitten Cup", (222, 20), "MapDense business (coffee)", False), ("toys", "Tumbletop Toys", (222, -20), "MapDense business (toys)", True),
        ("realty", "Realty office", (84, -20), "SHOP_SPOTS.realty", False)]:
    assign(nid, nm, "shop", "Main Street", pt, td, buys=by)
for i, p in enumerate([(-130, -160), (-300, -100), (-150, 250), (60, 360), (700, -470)]):
    assign("gift%d" % (i + 1), "Gift house %d" % (i + 1), "gift", ["Mistletoe Court", "Chestnut Crescent", "Snowdrop Street", "Pond Lane", "Pinewood Loop"][i], p, "GIFT_HOUSES[%d]" % i)


# ------------------------------------------------------------------ geometry helpers
def sub(a, b): return (a[0] - b[0], a[1] - b[1])
def add(a, b): return (a[0] + b[0], a[1] + b[1])
def mul(a, s): return (a[0] * s, a[1] * s)
def dot(a, b): return a[0] * b[0] + a[1] * b[1]
def crs(a, b): return a[0] * b[1] - a[1] * b[0]
def ln(a): return math.hypot(a[0], a[1])
def dist(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])
def norm(a):
    l = ln(a)
    return (a[0] / l, a[1] / l) if l > 1e-9 else (1.0, 0.0)


def seg_closest(p, a, b):
    ab = sub(b, a)
    l2 = dot(ab, ab)
    t = 0.0 if l2 < 1e-12 else max(0.0, min(1.0, dot(sub(p, a), ab) / l2))
    return add(a, mul(ab, t)), t


def catmull(pts, closed, step=10.0):
    n = len(pts)
    out = []
    spans = n if closed else n - 1
    for i in range(spans):
        p1, p2 = pts[i], pts[(i + 1) % n]
        p0 = pts[(i - 1) % n] if (closed or i > 0) else add(p1, sub(p1, p2))
        p3 = pts[(i + 2) % n] if (closed or i + 2 < n) else add(p2, sub(p2, p1))
        k = max(2, int(round(dist(p1, p2) / step)))
        for j in range(k):
            t = j / k
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[c]) + (-p0[c] + p2[c]) * t + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t2 + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t3) for c in (0, 1)))
    out.append(pts[0] if closed else pts[-1])
    return out


def straight(pts, step=20.0):
    out = []
    for i in range(len(pts) - 1):
        k = max(1, int(math.ceil(dist(pts[i], pts[i + 1]) / step)))
        for j in range(k):
            out.append(add(pts[i], mul(sub(pts[i + 1], pts[i]), j / k)))
    out.append(pts[-1])
    return out


def cum_len(poly):
    c = [0.0]
    for i in range(1, len(poly)):
        c.append(c[-1] + dist(poly[i - 1], poly[i]))
    return c


def at(poly, cum, s):
    s = max(0.0, min(cum[-1], s))
    lo, hi = 0, len(cum) - 1
    while hi - lo > 1:
        m = (lo + hi) // 2
        if cum[m] <= s:
            lo = m
        else:
            hi = m
    a, b = poly[lo], poly[lo + 1]
    d = cum[lo + 1] - cum[lo]
    t = 0.0 if d < 1e-9 else (s - cum[lo]) / d
    return add(a, mul(sub(b, a), t)), norm(sub(b, a))


def nearest_on(poly, p):
    best = (1e18, None, 0, 0.0)
    for i in range(len(poly) - 1):
        q, t = seg_closest(p, poly[i], poly[i + 1])
        d = dist(p, q)
        if d < best[0]:
            best = (d, q, i, t)
    return best


def in_poly(p, poly):
    c = False
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            c = not c
    return c


# ------------------------------------------------------------------ 1. centre lines, snapping, crossings -> nodes and edges
def build_network():
    for r in R:
        r["poly"] = catmull(r["pts"], r["closed"]) if r["smooth"] else straight(r["pts"])
    J = []   # junction points

    def jpoint(p):
        for q in J:
            if dist(p, q) < 1.5:
                return q
        J.append(p)
        return p

    # ends that meet another road are moved exactly onto it
    for ri, r in enumerate(R):
        if r["closed"]:
            jpoint(r["poly"][0])
            continue
        for e in (0, 1):
            if r["ends"][e] in ("circle", "lot"):
                continue
            p = r["poly"][0 if e == 0 else -1]
            best = (1e18, None, -1, 0, 0.0)
            for oi, o in enumerate(R):
                if oi == ri:
                    continue
                d, q, i, t = nearest_on(o["poly"], p)
                if d < best[0]:
                    best = (d, q, oi, i, t)
            if best[0] < 26.0:
                q = jpoint(best[1])
                r["poly"][0 if e == 0 else -1] = q
                o = R[best[2]]
                if min(dist(q, v) for v in o["poly"]) > 1.5:
                    o["poly"].insert(best[3] + 1, q)
                r["ends"][e] = "joined"
    # crossings
    ins = [[] for _ in R]
    for i in range(len(R)):
        for j in range(i + 1, len(R)):
            a, b = R[i]["poly"], R[j]["poly"]
            ax0, ax1 = min(p[0] for p in a), max(p[0] for p in a)
            az0, az1 = min(p[1] for p in a), max(p[1] for p in a)
            bx0, bx1 = min(p[0] for p in b), max(p[0] for p in b)
            bz0, bz1 = min(p[1] for p in b), max(p[1] for p in b)
            if ax1 < bx0 - 2 or bx1 < ax0 - 2 or az1 < bz0 - 2 or bz1 < az0 - 2:
                continue
            for m in range(len(a) - 1):
                p, r_ = a[m], sub(a[m + 1], a[m])
                for n in range(len(b) - 1):
                    q, s_ = b[n], sub(b[n + 1], b[n])
                    den = crs(r_, s_)
                    if abs(den) < 1e-9:
                        continue
                    t = crs(sub(q, p), s_) / den
                    u = crs(sub(q, p), r_) / den
                    if -1e-9 <= t <= 1 + 1e-9 and -1e-9 <= u <= 1 + 1e-9:
                        x = jpoint(add(p, mul(r_, t)))
                        ins[i].append((m, t, x))
                        ins[j].append((n, u, x))
    for i, r in enumerate(R):
        poly = r["poly"]
        for m, t, x in sorted(ins[i], key=lambda v: (-v[0], -v[1])):
            if min(dist(x, v) for v in poly[max(0, m - 1):m + 3]) > 1.5:
                poly.insert(m + 1, x)
        # snap vertices to junction points, drop doubles
        out = []
        for v in poly:
            for q in J:
                if dist(v, q) < 1.5:
                    v = q
                    break
            if not out or dist(out[-1], v) > 0.05:
                out.append(v)
        r["poly"] = out
    for r in R:
        if not r["closed"]:
            jpoint(r["poly"][0])
            jpoint(r["poly"][-1])
    key = lambda p: (round(p[0], 2), round(p[1], 2))
    jset = {key(p): idx for idx, p in enumerate(J)}
    nodes = [dict(id=i, x=round(p[0], 2), z=round(p[1], 2), arms=[]) for i, p in enumerate(J)]
    edges = []
    for ri, r in enumerate(R):
        poly = r["poly"]
        idxs = [k for k, v in enumerate(poly) if key(v) in jset]
        if r["closed"] and idxs and idxs[0] != 0:
            poly = poly[idxs[0]:-1] + poly[:idxs[0] + 1]
            r["poly"] = poly
            idxs = [k for k, v in enumerate(poly) if key(v) in jset]
        for a, b in zip(idxs[:-1], idxs[1:]):
            e = dict(id=len(edges), road=ri, name=r["name"], cls=r["cls"], a=jset[key(poly[a])], b=jset[key(poly[b])], pts=poly[a:b + 1])
            e["len"] = cum_len(e["pts"])[-1]
            edges.append(e)
            nodes[e["a"]]["arms"].append(e["id"])
            nodes[e["b"]]["arms"].append(e["id"])
    return nodes, edges


def junction_types(nodes, edges):
    for n in nodes:
        arms = n["arms"]
        cls = [edges[a]["cls"] for a in arms]
        deg = len(arms)
        n["deg"] = deg
        if deg == 1:
            e = edges[arms[0]]
            r = R[e["road"]]
            end = r["ends"][0] if (abs(r["poly"][0][0] - n["x"]) < 0.02 and abs(r["poly"][0][1] - n["z"]) < 0.02) else r["ends"][1]
            n["type"] = {"circle": "turning_circle", "lot": "ends_in_place"}.get(end, "DEAD_END")
        elif deg == 2:
            n["type"] = "bend"
        elif "highway" in cls:
            n["type"] = "roundabout" if any(c in ("main", "road") for c in cls) else "t_give_way"
        elif "alley" in cls or "drive" in cls:
            n["type"] = "driveway_apron"
        elif cls.count("main") >= 3 or (cls.count("main") == 2 and deg == 4 and any(edges[a]["name"] == "Main Street" for a in arms)):
            n["type"] = "signal"
        elif "main" in cls or "road" in cls:
            n["type"] = "stop_side_road"
        else:
            n["type"] = "all_way_stop" if deg >= 4 else "t_give_way"


# ------------------------------------------------------------------ 2. heights: gentle base, graded roads
def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def raw_h(x, z):
    h = 2.2 * math.sin(x * 0.0061 + 1.3) * math.cos(z * 0.0053 - 0.4) + 1.4 * math.sin(x * 0.013 - z * 0.011)
    for hx, hz, hr, hh in HILLS:
        d2 = (x - hx) ** 2 + (z - hz) ** 2
        h += hh * math.exp(-d2 / (2.0 * (hr * 0.5) ** 2))
    edge = min(x - BOUNDS[0], BOUNDS[2] - x, z - BOUNDS[1], BOUNDS[3] - z)
    if edge < RIM:
        t = 1.0 - max(0.0, edge) / RIM
        h += 48.0 * t * t * (3 - 2 * t)
    return h + 6.0


DATUM = None   # the height of the raw land at the ranch home: taken off everywhere, so the home clearing is at 0


def base_h(x, z):
    """the land before roads and lots (town frame): waves + hills + rim, the ranch home levelled at height 0"""
    global DATUM
    if DATUM is None:
        DATUM = raw_h(HOME[0] + HOME[2] * 0.5, HOME[1] + HOME[3] * 0.5)
    h = raw_h(x, z) - DATUM
    ddx = max(HOME[0] - x, x - HOME[0] - HOME[2], 0.0)
    ddz = max(HOME[1] - z, z - HOME[1] - HOME[3], 0.0)
    if ddx < HOME_BLEND and ddz < HOME_BLEND:
        h *= smoothstep(0.0, HOME_BLEND, math.hypot(ddx, ddz))
    return h



STEP_WALL = 0.5     # a pad this far above or below its street gets steps or a low retaining wall at the front (lots builder)
BOX_GAP = 3.0       # every building box stands at least this far from a road corridor's edge: the 2 m beside a
                    # corridor stay at the road's height, the last metre blends up or down to the pad
MIN_STEP = 3.0      # no two points of a road's centre line closer than this (the road meshes need room)
JOLT = 3.0          # m/s2: the most a fast driver (1.3 x the class's cruise speed) is pushed up or down at a crest or dip


def densify(e, step):
    """puts a point at least every `step` metres along the centre line (a vertical curve needs points to bend through)"""
    pts = e["pts"]
    out = [pts[0]]
    for i in range(1, len(pts)):
        a, b = pts[i - 1], pts[i]
        n = max(0, min(int(dist(a, b) / step), int(dist(a, b) / MIN_STEP) - 1))   # never closer than MIN_STEP
        for k in range(1, n + 1):
            t = k / (n + 1.0)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        out.append(b)
    e["pts"] = out


def space_points(e):
    """drops inner points closer than MIN_STEP to the one kept before them (and to the end)"""
    pts = e["pts"]
    if len(pts) <= 2:
        return
    keep = [pts[0]]
    for q in pts[1:-1]:
        if dist(q, keep[-1]) >= MIN_STEP:
            keep.append(q)
    while len(keep) > 1 and dist(keep[-1], pts[-1]) < MIN_STEP:
        keep.pop()
    keep.append(pts[-1])
    e["pts"] = keep
    e["len"] = cum_len(keep)[-1]


def vertical_curves(nodes, edges):
    """rounds every crest and dip: along each road (through its bend nodes) the change of slope per metre stays under
    JOLT / v^2, so a car at speed v is never thrown more than JOLT up or down. Junctions, turning-circle stretches and
    the ends of a road keep their heights; bend nodes move with the road."""
    deg = defaultdict(list)
    for e in edges:
        deg[e["a"]].append(e)
        deg[e["b"]].append(e)
    seen = set()
    for e0 in edges:
        if e0["id"] in seen:
            continue
        # walk the chain of edges joined at bend nodes (degree 2, same road class)
        chain = [(e0, False)]
        seen.add(e0["id"])
        for forward in (True, False):
            cur, at_b = e0, forward
            while True:
                nid = cur["b"] if at_b else cur["a"]
                if len(deg[nid]) != 2:
                    break
                nxt = deg[nid][0] if deg[nid][1] is cur else deg[nid][1]
                if nxt["id"] in seen or nxt["cls"] != e0["cls"]:
                    break
                seen.add(nxt["id"])
                rev = nxt["b"] == nid
                if forward:
                    chain.append((nxt, rev))
                else:
                    chain.insert(0, (nxt, not rev))
                cur, at_b = nxt, not rev
        # one profile along the chain
        P, Y, owners, fixed = [], [], [], set()
        for ci, (e, rev) in enumerate(chain):
            pts = list(reversed(e["pts"])) if rev else e["pts"]
            ys = list(reversed(e["ys"])) if rev else e["ys"]
            lv = set((len(ys) - 1 - i) if rev else i for i in e.get("level_idx", []))
            for i in range(len(pts)):
                if ci > 0 and i == 0:
                    continue   # the shared bend node
                P.append(pts[i])
                Y.append(ys[i])
                owners.append((ci, (len(pts) - 1 - i) if rev else i))
                if i in lv:
                    fixed.add(len(P) - 1)
        fixed.add(0)
        fixed.add(len(P) - 1)
        cum = cum_len(P)
        v = CLASSES[e0["cls"]]["cruise"] * 1.3
        kmax = JOLT / (v * v)
        for it in range(3000):
            worst = 0.0
            for i in range(1, len(Y) - 1):
                d1, d2 = cum[i] - cum[i - 1], cum[i + 1] - cum[i]
                if d1 < 0.05 or d2 < 0.05:
                    continue
                m = (d1 + d2) * 0.5
                k = ((Y[i + 1] - Y[i]) / d2 - (Y[i] - Y[i - 1]) / d1) / m
                if abs(k) <= kmax:
                    continue
                ex = abs(k) - kmax
                sg = 1.0 if k > 0 else -1.0
                if i not in fixed:
                    Y[i] += 0.6 * ex / ((1.0 / d1 + 1.0 / d2) / m) * sg
                elif i - 1 not in fixed:
                    Y[i - 1] -= 0.6 * ex * m * d1 * sg   # a fixed point (level stretch, junction): round its free neighbour
                elif i + 1 not in fixed:
                    Y[i + 1] -= 0.6 * ex * m * d2 * sg
                else:
                    continue
                worst = max(worst, ex)
            if worst < kmax * 0.003:
                break
        for j, (ci, i) in enumerate(owners):
            chain[ci][0]["ys"][i] = Y[j]
        for e, rev in chain:   # the bend nodes follow
            nodes[e["a"]]["y"] = e["ys"][0]
            nodes[e["b"]]["y"] = e["ys"][-1]
    for e in edges:
        cum = cum_len(e["pts"])
        e["max_grade"] = max([abs(e["ys"][i] - e["ys"][i - 1]) / max(cum[i] - cum[i - 1], 1e-6) for i in range(1, len(e["ys"]))] + [0.0])


DENSE_STEP = {"lane": 4.0, "road": 5.0}   # centre-line point spacing for vertical curves


def grade_roads(nodes, edges):
    for e in edges:
        space_points(e)
    for n in nodes:
        n["y"] = base_h(n["x"], n["z"])
    for it in range(60):   # relax junction heights until no edge is steeper than its class allows
        moved = 0.0
        for e in edges:
            g = CLASSES[e["cls"]]["grade"] * 0.8
            a, b = nodes[e["a"]], nodes[e["b"]]
            if a is b:
                continue
            over = abs(a["y"] - b["y"]) - g * e["len"]
            if over > 0:
                s = 0.5 * over * (1 if a["y"] > b["y"] else -1)
                a["y"] -= s
                b["y"] += s
                moved += over
        if moved < 0.01:
            break
    for e in edges:
        # a street that ends in a turning circle gets a point where its level last stretch begins
        for nd_id, at_end in ((e["a"], False), (e["b"], True)):
            c0 = cum_len(e["pts"])
            if nodes[nd_id].get("type") == "turning_circle" and c0[-1] > 2.0 * (CIRCLE_R + 4.0):
                s_ins = c0[-1] - (CIRCLE_R + 4.0) if at_end else CIRCLE_R + 4.0
                q, _t = at(e["pts"], c0, s_ins)
                k = next(i for i in range(len(c0)) if c0[i] > s_ins)
                kn = k - 1 if dist(q, e["pts"][k - 1]) < dist(q, e["pts"][k]) else k
                if dist(q, e["pts"][kn]) > MIN_STEP:
                    e["pts"].insert(k, q)
                elif 0 < kn < len(e["pts"]) - 1:
                    e["pts"][kn] = q   # a vertex this near becomes the start of the level stretch (no points closer than MIN_STEP)
                else:
                    e["pts"].insert(k, q)
        # ... and a point where its junction platform ends (the level stretch across the other roads' corridors)
        for nd_id, at_end in ((e["a"], False), (e["b"], True)):
            nd = nodes[nd_id]
            if nd.get("deg", 0) < 3 or nd.get("type") in ("roundabout",) or e["cls"] == "highway" or "turning_circle" in (nodes[e["a"]].get("type"), nodes[e["b"]].get("type")):
                continue
            arms = [ed for ed in edges if (ed["a"] == nd_id or ed["b"] == nd_id) and ed is not e]
            J = max([corridor(ed["cls"]) for ed in arms] + [0.0]) + 3.0
            c0 = cum_len(e["pts"])
            if c0[-1] < 2.0 * J + 2.0 * MIN_STEP:
                continue
            s_ins = c0[-1] - J if at_end else J
            q, _t = at(e["pts"], c0, s_ins)
            k = next(i for i in range(len(c0)) if c0[i] > s_ins)
            kn = k - 1 if dist(q, e["pts"][k - 1]) < dist(q, e["pts"][k]) else k
            if dist(q, e["pts"][kn]) > MIN_STEP:
                e["pts"].insert(k, q)
            elif 0 < kn < len(e["pts"]) - 1:
                e["pts"][kn] = q
        if e["cls"] in DENSE_STEP:
            densify(e, DENSE_STEP[e["cls"]])
        pts = e["pts"]
        cum = cum_len(pts)
        L = max(cum[-1], 1e-6)
        ya, yb = nodes[e["a"]]["y"], nodes[e["b"]]["y"]
        g = CLASSES[e["cls"]]["grade"]
        ys = []
        for i, p in enumerate(pts):
            t = cum[i] / L
            lin = ya + (yb - ya) * t
            ease = min(1.0, min(cum[i], L - cum[i]) / 30.0)   # flat-ish through the junction, follows the land between
            ys.append(lin + (base_h(p[0], p[1]) - lin) * 0.6 * ease)
        ys[0], ys[-1] = ya, yb
        # a junction is a level platform: each arm keeps its junction's height across the other roads' corridors
        # (+3 m), so a street climbing into a main road does not tilt the main road's carriageway
        plat = set()
        for nd_id, rev in ((e["a"], False), (e["b"], True)):
            nd = nodes[nd_id]
            if nd.get("deg", 0) < 3 or nd.get("type") in ("roundabout",) or e["cls"] == "highway" or "turning_circle" in (nodes[e["a"]].get("type"), nodes[e["b"]].get("type")):
                continue   # every arm but the ring's (and a cul-de-sac's) levels out where it meets the other roads
            arms = [ed for ed in edges if (ed["a"] == nd_id or ed["b"] == nd_id) and ed is not e]
            J = max([corridor(ed["cls"]) for ed in arms] + [0.0]) + 3.0
            if L < 2.0 * J + 2.0 * MIN_STEP:
                continue
            for i in range(len(ys)):
                if (L - cum[i] if rev else cum[i]) <= J:
                    ys[i] = nd["y"]
                    plat.add(i)
        # a turning circle is level, and so is the last stretch of the street that runs into it (no step at its rim)
        for nd, rev in ((nodes[e["a"]], False), (nodes[e["b"]], True)):
            if nd.get("type") == "turning_circle":
                for i in range(len(ys)):
                    if (L - cum[i] if rev else cum[i]) < CIRCLE_R + 6.0:
                        ys[i] = nd["y"]
        level = [i for i in range(len(ys)) if any(nd.get("type") == "turning_circle" and (L - cum[i] if rev else cum[i]) < CIRCLE_R + 6.0
                                                    for nd, rev in ((nodes[e["a"]], False), (nodes[e["b"]], True)))]
        level = sorted(set(level) | plat)
        for _ in range(4):
            for i in range(len(ys) - 2, 0, -1):
                if i in plat:
                    continue
                d = cum[i + 1] - cum[i]
                ys[i] = max(ys[i + 1] - g * d, min(ys[i + 1] + g * d, ys[i]))
            for i in range(1, len(ys) - 1):
                if i in level:
                    continue
                d = cum[i] - cum[i - 1]
                ys[i] = max(ys[i - 1] - g * d, min(ys[i - 1] + g * d, ys[i]))
        e["ys"] = ys
        e["level_idx"] = [i for i in level if any(nd.get("type") == "turning_circle" and (L - cum[i] if rev else cum[i]) < CIRCLE_R + 1.5
                                                  for nd, rev in ((nodes[e["a"]], False), (nodes[e["b"]], True)))]   # the rim stays level; the stretch before it may round
        e["max_grade"] = max([abs(ys[i] - ys[i - 1]) / max(cum[i] - cum[i - 1], 1e-6) for i in range(1, len(ys))] + [0.0])
    vertical_curves(nodes, edges)


# ------------------------------------------------------------------ 3. water, bridges
def river_dist(p):
    best = 1e18
    for rv in RIVERS:
        d = nearest_on(rv["poly"], p)[0] - rv["w"] * 0.5
        best = min(best, d)
    lx, lz = (p[0] - LAKE["c"][0]) / LAKE["rx"], (p[1] - LAKE["c"][1]) / LAKE["rz"]
    r = math.hypot(lx, lz)
    best = min(best, (r - 1.0) * min(LAKE["rx"], LAKE["rz"]))
    return best


def find_bridges(edges):
    out = []
    for e in edges:
        pts = e["pts"]
        cum = cum_len(pts)
        inside = None
        for i, p in enumerate(pts):
            w = river_dist(p) < 0.0
            if w and inside is None:
                inside = i
            if not w and inside is not None:
                a, b = max(0, inside - 1), i
                mid = pts[(a + b) // 2]
                out.append(dict(edge=e["id"], road=e["name"], x=round(mid[0], 1), z=round(mid[1], 1), s0=round(cum[a], 1), s1=round(cum[b], 1),
                                span=round(cum[b] - cum[a], 1), deck_y=round(e["ys"][(a + b) // 2], 2)))
                inside = None
    return out


# ------------------------------------------------------------------ 4. the lot grammar
class Hash:
    def __init__(self, cell=60.0):
        self.c = cell
        self.d = {}

    def _keys(self, x0, z0, x1, z1):
        for ix in range(int(math.floor(x0 / self.c)), int(math.floor(x1 / self.c)) + 1):
            for iz in range(int(math.floor(z0 / self.c)), int(math.floor(z1 / self.c)) + 1):
                yield (ix, iz)

    def put(self, x0, z0, x1, z1, v):
        for k in self._keys(x0, z0, x1, z1):
            self.d.setdefault(k, []).append(v)

    def get(self, x0, z0, x1, z1):
        seen = set()
        for k in self._keys(x0, z0, x1, z1):
            for v in self.d.get(k, ()):
                if id(v) not in seen:
                    seen.add(id(v))
                    yield v


KIND_OF = {"town": "shop", "city": "block", "homes": "house", "industry": "big", "farms": "rural", "ruins": "ruin"}
DENSE_HOMES = ("maple", "pinewood", "riverside")   # house lots 18 m wide here (22 m elsewhere)
DENSE_FRONT = 16.0
TOWNHOUSE_R = 300.0                                # house lots this near Old Town's middle become town-house rows (block lots)
OLDTOWN_C = None                                   # set from the district polygon when the lots are laid


def district_at(p):
    for ds in DISTRICTS:
        if in_poly(p, ds["poly"]):
            return ds
    return None


def radial_lot(r, c, dvec, off, w, d, setback, bld, kind, y):
    """a lot that looks back at point c along -dvec (round a turning circle, or at the head of a road)"""
    cc = add(c, mul(dvec, off + d * 0.5))
    ax = (-dvec[1], dvec[0])
    door = add(c, mul(dvec, off + setback))
    bw, bd = min(bld[0], w - 3.0), min(bld[1], d - setback - 2.0)
    return dict(road=r["name"], side="C", s=0.0, kind=kind, x=round(cc[0], 2), z=round(cc[1], 2),
                yaw=round(math.degrees(math.atan2(-dvec[0], -dvec[1])), 1), w=w, d=d, corners=rect_corners(cc, ax, w, d),
                front=[round(c[0] + dvec[0] * off, 2), round(c[1] + dvec[1] * off, 2)], door=[round(door[0], 2), round(door[1], 2)],
                face=[round(-dvec[0], 3), round(-dvec[1], 3)],
                bld=dict(x=round(door[0] + dvec[0] * bd * 0.5, 2), z=round(door[1] + dvec[1] * bd * 0.5, 2), w=round(bw, 1), d=round(bd, 1)),
                curb=[round(c[0] + dvec[0] * (off - 0.6), 2), round(c[1] + dvec[1] * (off - 0.6), 2)], y=round(y, 2), use=kind, district=r["district"])


def corridor(cls):
    c = CLASSES[cls]
    return c["w"] * 0.5 + c["walk"] + c["buffer"]


def rect_corners(c, ax, w, d):
    """c centre, ax unit vector along the frontage, w frontage, d depth"""
    nz = (-ax[1], ax[0])
    return [add(add(c, mul(ax, sx * w * 0.5)), mul(nz, sz * d * 0.5)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]


def rect_samples(cs, step=3.0):
    out = []
    for i in range(4):
        a, b = cs[i], cs[(i + 1) % 4]
        k = max(1, int(dist(a, b) / step))
        for j in range(k):
            out.append(add(a, mul(sub(b, a), j / k)))
    cx = sum(p[0] for p in cs) / 4
    cz = sum(p[1] for p in cs) / 4
    out.append((cx, cz))
    for p in cs:
        out.append(((p[0] + cx) / 2, (p[1] + cz) / 2))
    return out


def sat_overlap(a, b, shrink=0.25):
    for poly in (a, b):
        for i in range(4):
            ax = norm(sub(poly[(i + 1) % 4], poly[i]))
            n = (-ax[1], ax[0])
            pa = [dot(p, n) for p in a]
            pb = [dot(p, n) for p in b]
            if max(pa) - shrink <= min(pb) + shrink or max(pb) - shrink <= min(pa) + shrink:
                return False
    return True


class Ground:
    """Everything a lot must keep off: road corridors (carriageway + sidewalk/buffer), water, reserved ground, other lots."""

    def __init__(self, edges):
        self.segs = Hash()
        self.lots = Hash()
        for e in edges:
            hw = corridor(e["cls"])
            for i in range(len(e["pts"]) - 1):
                a, b = e["pts"][i], e["pts"][i + 1]
                self.segs.put(min(a[0], b[0]) - 30, min(a[1], b[1]) - 30, max(a[0], b[0]) + 30, max(a[1], b[1]) + 30, (a, b, hw, e["name"]))

    def add_disc(self, c, r, name):
        self.segs.put(c[0] - r - 30, c[1] - r - 30, c[0] + r + 30, c[1] + r + 30, (c, c, r, name))

    def box_near_road(self, l, gap):
        """the name of a road whose corridor comes nearer than `gap` to the lot's building box ("" if none)"""
        f, b = l["face"], l["bld"]
        sd = (f[1], -f[0])
        cs = [(b["x"] + f[0] * b["d"] * 0.5 * u + sd[0] * b["w"] * 0.5 * v, b["z"] + f[1] * b["d"] * 0.5 * u + sd[1] * b["w"] * 0.5 * v)
              for u, v in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
        xs = [p[0] for p in cs]
        zs = [p[1] for p in cs]
        samples = rect_samples(cs)
        for (a, bb, hw, name) in self.segs.get(min(xs) - gap, min(zs) - gap, max(xs) + gap, max(zs) + gap):
            for p in samples:
                q, _t = seg_closest(p, a, bb)
                if dist(p, q) < hw + gap:
                    return name
        return ""

    def why_not(self, cs, ignore=None):
        xs = [p[0] for p in cs]
        zs = [p[1] for p in cs]
        if min(xs) < BOUNDS[0] + RIM or max(xs) > BOUNDS[2] - RIM or min(zs) < BOUNDS[1] + RIM or max(zs) > BOUNDS[3] - RIM:
            return "rim"
        samples = rect_samples(cs)
        for (a, b, hw, name) in self.segs.get(min(xs), min(zs), max(xs), max(zs)):
            if name == ignore:
                continue
            for p in samples:
                q, _t = seg_closest(p, a, b)
                if dist(p, q) < hw - 0.05:
                    return "road:" + name
        for p in samples:
            if river_dist(p) < 5.0:
                return "water"
        for rs in RESERVED:
            rc = [(rs[1], rs[2]), (rs[1] + rs[3], rs[2]), (rs[1] + rs[3], rs[2] + rs[4]), (rs[1], rs[2] + rs[4])]
            if sat_overlap(cs, rc, 0.0):
                return "reserved:" + rs[0]
        for o in self.lots.get(min(xs), min(zs), max(xs), max(zs)):
            if sat_overlap(cs, o["corners"]):
                return "lot:" + o["id"]
        return ""

    def take(self, lot):
        xs = [p[0] for p in lot["corners"]]
        zs = [p[1] for p in lot["corners"]]
        self.lots.put(min(xs), min(zs), max(xs), max(zs), lot)


def make_lot(r, cum, s, side, kind, w, d, setback, road_y_fn, extra=0.0, bld=None):
    p, t = at(r["poly"], cum, s)
    n = (-t[1] * side, t[0] * side)
    off = corridor(r["cls"]) + 0.6 + extra
    c = add(p, mul(n, off + d * 0.5))
    cs = rect_corners(c, t, w, d)
    setback = max(setback, BOX_GAP - 0.6 - extra)   # the building box stays BOX_GAP from the corridor's edge
    bw, bd = bld if bld else (LOTS[kind]["bld"] if kind in LOTS else (w * 0.7, d * 0.55))
    bw, bd = min(bw, w - 3.0), min(bd, d - setback - 2.0)
    door = add(p, mul(n, off + setback))
    return dict(road=r["name"], side="L" if side < 0 else "R", s=round(s, 1), kind=kind, x=round(c[0], 2), z=round(c[1], 2),
                yaw=round(math.degrees(math.atan2(-n[0], -n[1])), 1), w=w, d=d, corners=cs, front=[round(p[0] + n[0] * off, 2), round(p[1] + n[1] * off, 2)],
                door=[round(door[0], 2), round(door[1], 2)], face=[round(-n[0], 3), round(-n[1], 3)],
                bld=dict(x=round(door[0] + n[0] * bd * 0.5, 2), z=round(door[1] + n[1] * bd * 0.5, 2), w=round(bw, 1), d=round(bd, 1)),
                curb=[round(p[0] + n[0] * CLASSES[r["cls"]]["w"] * 0.5, 2), round(p[1] + n[1] * CLASSES[r["cls"]]["w"] * 0.5, 2)],
                y=round(road_y_fn(r["name"], p), 2), use="", district=r["district"])


def lots_and_places(nodes, edges):
    global OLDTOWN_C
    ot = next(ds for ds in DISTRICTS if ds["id"] == "oldtown")["poly"]
    OLDTOWN_C = (sum(q[0] for q in ot) / len(ot), sum(q[1] for q in ot) / len(ot))
    g = Ground(edges)
    by_name = {r["name"]: r for r in R}
    # heights of a road at a point: nearest edge vertex
    evs = {}
    for e in edges:
        evs.setdefault(e["name"], []).append(e)

    def road_y(name, p):
        """the road's height at the point of its centre line nearest to p (interpolated: a pad meets its street)"""
        best = (1e18, 0.0)
        for e in evs.get(name, []):
            pts, ys = e["pts"], e["ys"]
            for i in range(len(pts) - 1):
                a, b = pts[i], pts[i + 1]
                ab = sub(b, a)
                l2 = dot(ab, ab)
                t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, dot(sub(p, a), ab) / l2))
                d = dist(p, add(a, mul(ab, t)))
                if d < best[0]:
                    best = (d, ys[i] + (ys[i + 1] - ys[i]) * t)
            if len(pts) == 1 and dist(p, pts[0]) < best[0]:
                best = (dist(p, pts[0]), ys[0])
        return best[1]

    circles = []
    for r in R:
        if r["ends"][1] == "circle":
            c = r["poly"][-1]
            g.add_disc(c, CIRCLE_R + CLASSES[r["cls"]]["walk"], r["name"] + " (turning circle)")
            circles.append(dict(road=r["name"], x=round(c[0], 2), z=round(c[1], 2), r=CIRCLE_R, y=round(road_y(r["name"], c), 2)))
    lots, findings, places = [], [], []
    # --- pads first (named big places)
    for pd in PADS:
        r = by_name[pd["road"]]
        cum = cum_len(r["poly"])
        if pd["near"] == "head":
            c = r["poly"][-1]
            tg = norm(sub(r["poly"][-1], r["poly"][-2]))
            circ = r["ends"][1] == "circle"
            off = (CIRCLE_R + CLASSES[r["cls"]]["walk"] if circ else 0.0) + 0.6
            sb = max(pd["setback"], BOX_GAP - 0.6) if circ else max(pd["setback"], corridor(r["cls"]) + BOX_GAP - off)   # the box clear of the road's end
            ok = radial_lot(r, c, tg, off, pd["w"], pd["d"], sb, pd.get("bld") or (pd["w"] * 0.7, pd["d"] * 0.55), "pad", road_y(r["name"], c))
            why = g.why_not(ok["corners"], None if circ else r["name"])
            if why:
                findings.append(dict(what="pad does not fit", id=pd["id"], why=why, near="head of " + r["name"]))
                continue
            ok["id"] = "pad_" + pd["id"]
            ok["use"] = "place:" + pd["id"]
            ok["head"] = True
            ok["level"] = pd["level"]
            g.take(ok)
            lots.append(ok)
            places.append(dict(id=pd["id"], name=pd["name"], kind=pd["kind"], lot=ok["id"], today=pd["today"], note=pd["note"], district=r["district"], buys=pd["buys"]))
            continue
        d0, q, i, t = nearest_on(r["poly"], pd["near"])
        s = cum[i] + t * (cum[i + 1] - cum[i])
        s = max(pd["w"] * 0.5 + 4.0, min(cum[-1] - 1.0, s))
        if r["ends"][1] in ("circle", "lot") and s > cum[-1] - pd["w"] * 0.5:
            s = cum[-1] - 0.5
        p, tg = at(r["poly"], cum, s)
        side = 1 if crs(tg, sub(pd["near"], p)) > 0 else -1
        ok = None
        first = ""
        for extra in ((0.0, 3.0, 6.0, 10.0) if pd["w"] < 100 else (0.0, 4.0, 8.0, 12.0, 16.0, 20.0, 25.0)):   # on the inside of a bend a big pad stands back behind a forecourt
            for ds in [0, 6, -6, 12, -12, 20, -20, 30, -30]:
                lot = make_lot(r, cum, max(2.0, min(cum[-1] - 0.5, s + ds)), side, "pad", pd["w"], pd["d"], pd["setback"], road_y, extra, pd.get("bld"))
                why = g.why_not(lot["corners"])
                first = first or why
                if why == "":
                    ok = lot
                    break
            if ok is not None:
                break
        why = first
        if ok is None:
            findings.append(dict(what="pad does not fit", id=pd["id"], why=why, near=pd["near"]))
            continue
        ok["id"] = "pad_" + pd["id"]
        ok["use"] = "place:" + pd["id"]
        ok["kind"] = "pad"
        ok["level"] = pd["level"]
        g.take(ok)
        lots.append(ok)
        places.append(dict(id=pd["id"], name=pd["name"], kind=pd["kind"], lot=ok["id"], today=pd["today"], note=pd["note"], district=r["district"], buys=pd["buys"]))
    # --- ordinary lots along every street that asks for them
    for r in R:
        if not r["lots"]:
            continue
        cum = cum_len(r["poly"])
        L = cum[-1]
        js = [cum[k] for k, v in enumerate(r["poly"]) if any(abs(v[0] - n["x"]) < 0.02 and abs(v[1] - n["z"]) < 0.02 and n["deg"] != 2 for n in nodes)]
        for sname, side in (("L", -1), ("R", 1)):
            if not r["lots"].get(sname):
                continue
            num = 1 if side < 0 else 2
            s0 = 2.0   # leading edge of the next lot, metres along the street
            end = L - (CIRCLE_R + 3.0 if r["ends"][1] == "circle" else 2.0)
            while s0 < end:
                p, t = at(r["poly"], cum, s0 + 10.0)
                ds = district_at(add(p, mul((-t[1] * side, t[0] * side), corridor(r["cls"]) + 14.0)))
                kind = KIND_OF.get(ds["kind"]) if ds else None
                if kind is None:
                    s0 += 6.0
                    continue
                spec = LOTS[kind]
                if kind == "house" and ds["id"] in DENSE_HOMES:
                    # the owner: "dense with houses like a real residence and city" - narrower house lots, and
                    # rows of town houses (block lots) on the streets nearest Old Town
                    spec = dict(spec, front=DENSE_FRONT)
                    if dist(p, OLDTOWN_C) < TOWNHOUSE_R:
                        kind, spec = "block", LOTS["block"]
                s = s0 + spec["front"] * 0.5
                if s + spec["front"] * 0.5 > end:
                    break
                lot = make_lot(r, cum, s, side, kind, spec["front"], spec["depth"], spec["setback"], road_y)
                near_j = any(abs(s - j) < spec["front"] * 0.5 + 4.0 for j in js)
                why = "corner" if near_j else g.why_not(lot["corners"])
                if why == "" and g.box_near_road(lot, BOX_GAP - 0.1):
                    why = "box near a road"   # the 2 m beside every corridor stay at the road's height
                if why == "" and abs(base_h(lot["bld"]["x"], lot["bld"]["z"]) - lot["y"]) > MAX_CUT:
                    why = "steep"   # a level pad here would need a wall or a pit: leave the slope to the trees
                if why == "":
                    lot["id"] = "%s_%d" % (r["name"].replace(" ", "").replace("(", "").replace(")", ""), num)
                    lot["number"] = num
                    lot["address"] = "%d %s" % (num, r["name"])
                    lot["use"] = kind
                    lot["district"] = ds["id"]
                    g.take(lot)
                    lots.append(lot)
                    s0 += spec["front"]
                    num += 2
                else:
                    s0 += 3.0
        if r["ends"][1] == "circle":   # houses around the turning circle
            c = r["poly"][-1]
            t = norm(sub(r["poly"][-1], r["poly"][-2]))
            ds = district_at(c)
            kind = KIND_OF.get(ds["kind"]) if ds else None
            if kind is None or any(l.get("head") and l["road"] == r["name"] for l in lots):
                continue
            spec = LOTS[kind]
            base_num = 1 + 2 * sum(1 for l in lots if l["road"] == r["name"])
            for k, ang in enumerate((-100, -50, 0, 50, 100)):
                a = math.radians(ang)
                dvec = (t[0] * math.cos(a) - t[1] * math.sin(a), t[0] * math.sin(a) + t[1] * math.cos(a))
                off = CIRCLE_R + CLASSES[r["cls"]]["walk"] + 0.6
                lot = radial_lot(r, c, dvec, off, spec["front"] * 0.8, spec["depth"], spec["setback"], spec["bld"], kind, road_y(r["name"], c))
                if g.why_not(lot["corners"]) != "" or g.box_near_road(lot, BOX_GAP - 0.1) or abs(base_h(lot["bld"]["x"], lot["bld"]["z"]) - lot["y"]) > MAX_CUT:
                    continue
                lot["district"] = ds["id"]
                num = base_num + 2 * k
                lot["id"] = "%s_%d" % (r["name"].replace(" ", ""), num)
                lot["number"] = num
                lot["address"] = "%d %s" % (num, r["name"])
                g.take(lot)
                lots.append(lot)
    # --- small named places take the nearest free ordinary lot on their street
    for a in ASSIGN:
        cands = [l for l in lots if l["road"] == a["road"] and l["use"] in LOTS]
        if not cands:
            findings.append(dict(what="no lot for place", id=a["id"], road=a["road"]))
            continue
        l = min(cands, key=lambda l: dist((l["x"], l["z"]), a["near"]))
        l["use"] = "place:" + a["id"]
        places.append(dict(id=a["id"], name=a["name"], kind=a["kind"], lot=l["id"], address=l["address"], today=a["today"], note=a["note"], district=l["district"], buys=a["buys"]))
    # --- leftover gaps in the two town districts become pocket parks and small car parks, on purpose
    pk = 0
    for r in R:
        if not r["lots"]:
            continue
        cum = cum_len(r["poly"])
        spec = LOTS["pocket"]
        for sname, side in (("L", -1), ("R", 1)):
            s0 = 2.0
            while s0 + spec["front"] < cum[-1] - 2.0:
                p, t = at(r["poly"], cum, s0 + spec["front"] * 0.5)
                ds = district_at(add(p, mul((-t[1] * side, t[0] * side), corridor(r["cls"]) + 8.0)))
                if ds is None or ds["kind"] not in ("town", "city"):
                    s0 += 6.0
                    continue
                lot = make_lot(r, cum, s0 + spec["front"] * 0.5, side, "pocket", spec["front"], spec["depth"], spec["setback"], road_y)
                if g.why_not(lot["corners"]) == "":
                    pk += 1
                    lot["id"] = "pocket_%d" % pk
                    lot["use"] = "pocket_park" if pk % 3 else "parking"
                    lot["address"] = "%s (%s)" % (r["name"], "pocket park" if pk % 3 else "small car park")
                    lot["level"] = False
                    lot["district"] = ds["id"]
                    g.take(lot)
                    lots.append(lot)
                    s0 += spec["front"]
                else:
                    s0 += 3.0
    # --- driveways: on the right-hand margin of the lot (seen from the house), from the kerb to beside the building
    for l in lots:
        if not (LOTS.get(l["kind"], {}).get("drive") or (l["kind"] == "pad" and l["bld"]["z"] is not None and l.get("level", True)
                                                          and dist(tuple(l["door"]), tuple(l["front"])) >= 8.0)):
            continue
        f = l["face"]
        rr = (f[1], -f[0])
        k = l["w"] * 0.5 - (2.4 if l["w"] < 60 else 4.0)
        rd = by_name[l["road"]]
        hw = CLASSES[rd["cls"]]["w"] * 0.5
        tent = (l["front"][0] + rr[0] * k, l["front"][1] + rr[1] * k)
        if l["side"] == "C" and rd["ends"][1] == "circle" and not l.get("head"):
            c = rd["poly"][-1]
            dv = norm(sub(tent, c))
            kerb = add(c, mul(dv, CIRCLE_R))
        elif l.get("head"):
            kerb = add(tent, mul(f, 0.6))
        else:
            _d, q, si, _t = nearest_on(rd["poly"], tent)
            tg = norm(sub(rd["poly"][si + 1], rd["poly"][si]))
            nrm = (-tg[1], tg[0])
            if dot(nrm, sub((l["x"], l["z"]), q)) < 0:
                nrm = (-nrm[0], -nrm[1])
            kerb = add(q, mul(nrm, hw))
        back = dist(tuple(l["door"]), tuple(l["front"])) + (l["bld"]["d"] * 0.6 if l["w"] >= 20 else 0.0)   # narrow lots: the drive ends at the house front (the garage door), never beside a house that fills the lot
        l["curb"] = [round(kerb[0], 2), round(kerb[1], 2)]
        l["drive_end"] = [round(tent[0] - f[0] * back, 2), round(tent[1] - f[1] * back, 2)]
        l["drive_w"] = 3.2 if l["w"] < 60 else 6.0
    for pl in places:
        l = next(l for l in lots if l["id"] == pl["lot"])
        if "address" not in l:
            # a pad takes the next free number of its street on its side
            used = [o.get("number", 0) for o in lots if o["road"] == l["road"]]
            n = max(used + [0]) + 1
            if (n % 2 == 1) != (l["side"] == "L"):
                n += 1
            l["number"] = n
            l["address"] = "%d %s" % (n, l["road"])
        pl["address"] = l["address"]
        pl["x"], pl["z"] = l["x"], l["z"]
        if pl.get("buys"):
            # the buying door: a marked spot just inside the lot at its kerb side; the bay beside it on the carriageway
            f = l["face"]
            rr = (f[1], -f[0])
            k = (l["w"] * 0.5 - 2.5) * (-1.0 if "drive_end" in l else 1.0)   # the other margin when the lot has a driveway
            l["buy"] = [round(l["front"][0] + rr[0] * k - f[0] * 1.5, 2), round(l["front"][1] + rr[1] * k - f[1] * 1.5, 2)]
            # the bay lies on the carriageway of the lot's own street, at its edge on the lot's side (also on a bend)
            rd = by_name[l["road"]]
            tent = (l["front"][0] + rr[0] * k, l["front"][1] + rr[1] * k)
            _d, q, si, _t = nearest_on(rd["poly"], tent)
            tg = norm(sub(rd["poly"][si + 1], rd["poly"][si]))
            nrm = (-tg[1], tg[0])
            if dot(nrm, sub((l["x"], l["z"]), q)) < 0:
                nrm = (-nrm[0], -nrm[1])
            hw = CLASSES[rd["cls"]]["w"] * 0.5
            tv = (nrm[1], -nrm[0])   # direction of travel along this kerb (keep right: the kerb is on your right)
            l["buy_bay"] = [round(q[0] + nrm[0] * (hw - 1.15), 2), round(q[1] + nrm[1] * (hw - 1.15), 2), round(math.degrees(math.atan2(-tv[0], -tv[1])), 1)]
    for l in lots:
        l.setdefault("level", True)
    # how far a level pad stands above (+) or below (-) its street at the front corners of its building box: more than
    # STEP_WALL and the lots builder draws steps or a low retaining wall along the front
    for l in lots:
        if not l.get("level", True) or l["kind"] in ("pocket",):
            continue
        f, b = l["face"], l["bld"]
        side = (f[1], -f[0])
        worst = 0.0
        for sg in ((0.0,) if l.get("head") else (-1.0, 1.0)):   # a lot at a road's head meets it only in the middle
            q = (b["x"] + f[0] * b["d"] * 0.5 + side[0] * sg * b["w"] * 0.5, b["z"] + f[1] * b["d"] * 0.5 + side[1] * sg * b["w"] * 0.5)
            dz = l["y"] - road_y(l["road"], q)
            if abs(dz) > abs(worst):
                worst = dz
        l["front_step"] = round(worst, 2)
    return lots, places, circles, findings, g


# ------------------------------------------------------------------ 4b. water levels, level ground, parking, crossings, spots
def water_levels():
    """ice heights: the water never runs uphill (each point at most as high as the one before it)"""
    lk = LAKE
    shore = [base_h(lk["c"][0] + lk["rx"] * math.cos(a * math.pi / 12), lk["c"][1] + lk["rz"] * math.sin(a * math.pi / 12)) for a in range(24)]
    lake_y = min(shore) - 0.8
    up, low = RIVERS[0], RIVERS[1]
    ys = []
    for q in up["poly"]:
        y = max(base_h(q[0], q[1]) - 0.8, lake_y)
        ys.append(min(y, ys[-1]) if ys else y)
    ys[-1] = lake_y
    up["ys"] = ys
    ys = [lake_y]
    for q in low["poly"][1:]:
        ys.append(min(ys[-1], base_h(q[0], q[1]) - 0.8))
    low["ys"] = ys
    return lake_y


def flats(edges, lots=()):
    out = []
    for fid, x, z, w, d, blend in FLATS:
        c = (x + w * 0.5, z + d * 0.5)
        # a level pad standing on this flat sets its height (the castle's summit shelf is the castle's own floor)
        on = [l for l in lots if l["kind"] == "pad" and l.get("level", True) and x <= l["bld"]["x"] <= x + w and z <= l["bld"]["z"] <= z + d]
        if on:
            out.append(dict(id=fid, rect=[x, z, w, d], y=round(on[0]["y"] + 0.12, 2), blend=blend))
            continue
        best = (60.0, None)
        for e in edges:
            for q, y in zip(e["pts"], e["ys"]):
                dd = max(abs(q[0] - c[0]) - w * 0.5, abs(q[1] - c[1]) - d * 0.5, 0.0)
                if dd < best[0]:
                    best = (dd, y)
        ys = [base_h(x + w * u, z + d * v) for u in (0.0, 0.5, 1.0) for v in (0.0, 0.5, 1.0)]
        out.append(dict(id=fid, rect=[x, z, w, d], y=round(best[1] if best[1] is not None else sum(ys) / len(ys), 2), blend=blend))
    return out


def parking(nodes, edges, lots):
    """kerb bays on the right-hand side of every town street between the driveways; rows in car parks and forecourts"""
    bays = []
    curbs = [tuple(l["curb"]) for l in lots if LOTS.get(l["kind"], {}).get("drive") or l["kind"] == "pad"] + [tuple(l["buy_bay"][:2]) for l in lots if "buy_bay" in l]
    # kerb parking (the roads seat's rule): carriageways of 11 m and more on both sides, 8 to 10 m on ONE side only
    # (the side alternates block by block), narrower none; never within 15 m of a junction (bays start 15 m from
    # every node); the bay hugs the kerb (car 0.1..2.0 m from it), so 3 m stay clear each way past a parked car
    for e in edges:
        cw = CLASSES[e["cls"]]["w"]
        if e["cls"] not in ("street", "main") or e["len"] < 40.0 or cw < 8.0:
            continue
        if e["cls"] == "main" and cw < 11.0:
            continue
        sides = (1.0, -1.0) if cw >= 11.0 else ((1.0,) if e["id"] % 2 == 0 else (-1.0,))
        if e["cls"] == "main":
            continue   # main roads keep their kerbs for buses and buying bays (the rule would allow both sides)
        cum = cum_len(e["pts"])
        hw = cw * 0.5
        for side in sides:
          s = 15.0
          while s < e["len"] - 15.0:
            p, t = at(e["pts"], cum, s)
            n = (-t[1] * side, t[0] * side)
            c = add(p, mul(n, hw - 1.05))
            ds = district_at(add(p, mul(n, hw + 10.0)))
            if ds and ds["kind"] in ("town", "city", "homes", "industry") and river_dist(c) > 4.0 and all(dist(c, k) > 4.6 for k in curbs):
                bays.append(dict(x=round(c[0], 2), z=round(c[1], 2), yaw=round(math.degrees(math.atan2(-t[0], -t[1])), 1), road=e["name"], district=ds["id"], kind="kerb"))
            s += 6.4
    for l in lots:
        fore = l["kind"] == "big" or (l["kind"] == "pad" and l["use"] in ("place:carpark", "place:dealer", "place:market", "place:terminal", "place:livestock", "place:trailers", "place:station"))
        if not fore:
            continue
        f = l["face"]
        rr = (f[1], -f[0])
        rows = [3.2] if l["use"] != "place:carpark" else [3.2, 14.0, 19.4, 30.2, 35.6, 46.4]
        for back in rows:
            if back > l["d"] - 3.0:
                continue
            u = -l["w"] * 0.5 + 3.0
            while u < l["w"] * 0.5 - (7.0 if l["use"] != "place:carpark" else 3.0):
                c = (l["front"][0] + rr[0] * u - f[0] * back, l["front"][1] + rr[1] * u - f[1] * back)
                if l["use"] == "place:carpark" or dist(c, tuple(l["bld"][k] for k in ("x", "z"))) > max(l["bld"]["w"], l["bld"]["d"]) * 0.5 + 3.0:
                    bays.append(dict(x=round(c[0], 2), z=round(c[1], 2), yaw=l["yaw"], road=l["road"], district=l["district"], kind="lot", lot=l["id"]))
                u += 2.8
    return bays


def crossings(nodes, edges):
    out = []
    for n in nodes:
        if n["type"] not in ("signal", "stop_side_road", "all_way_stop"):
            continue
        reach = max(corridor(edges[a]["cls"]) for a in n["arms"]) + 2.5
        for a in n["arms"]:
            e = edges[a]
            if CLASSES[e["cls"]]["walk"] <= 0.0 or e["len"] < reach * 2 + 6.0:
                continue
            pts = e["pts"] if e["a"] == n["id"] else e["pts"][::-1]
            p, t = at(pts, cum_len(pts), reach)
            out.append(dict(node=n["id"], edge=e["id"], x=round(p[0], 2), z=round(p[1], 2), yaw=round(math.degrees(math.atan2(t[0], t[1])), 1),
                            len=CLASSES[e["cls"]]["w"], w=3.0))
    return out


SPOT_IDS = ["gate", "mailbox", "cabin_door", "cabin_bed", "cabin_stove", "cabin_shelf", "toolbox", "roof_hole_1", "roof_hole_2",
            "well", "shed", "saw_bench", "woodpile", "barn_site", "barn_stall_3", "coop_site", "coop_gap_1", "coop_gap_2",
            "coop_gap_3", "field_block_1", "woodlot", "far_meadow", "porch_chair", "parking",
            "hb_gate", "hb_school", "hb_workshop", "hb_tower", "hb_square", "air_office", "air_hangar3", "air_strip",
            "sf_strip", "sf_kitchen", "sf_hall", "sf_workshop", "sf_gate", "hide_road_gate", "meadows_sign", "ridge_sign",
            "outfitters", "market_ramp", "butcher_door", "diner_door", "mill_door", "post_board", "dealer_lot", "gym_ring"]   # = Spots.IDS (scripts/spots.gd)


def spots(lots, places, findings):
    sp = {k: [float(v[0]), float(v[1])] for k, v in RANCH["spots"].items()}
    lot_of = {pl["id"]: next(l for l in lots if l["id"] == pl["lot"]) for pl in places}

    def door(pid): return list(lot_of[pid]["door"])
    def buy(pid): return list(lot_of[pid].get("buy", lot_of[pid]["door"]))

    def rel(pid, right, back):
        l = lot_of[pid]
        f = l["face"]
        rr = (f[1], -f[0])
        return [round(l["bld"]["x"] + rr[0] * right - f[0] * back, 2), round(l["bld"]["z"] + rr[1] * right - f[1] * back, 2)]

    sp.update(hb_gate=[1000, -720], hb_school=door("hb_school"), hb_workshop=door("hb_workshop"), hb_tower=door("hb_tower"), hb_square=[1092, -814],
              air_office=door("terminal"), air_hangar3=rel("hangars", 12, -14), air_strip=[950, 880],
              sf_strip=[1255, -185], sf_kitchen=rel("mansion", 24, 0), sf_hall=door("mansion"), sf_workshop=rel("mansion", -24, 6),
              sf_gate=list(lot_of["mansion"]["front"]), hide_road_gate=[1150, -350], meadows_sign=[-792, -166], ridge_sign=[1072, -338],
              outfitters=door("outfitters"), market_ramp=buy("livestock"), butcher_door=buy("butcher"), diner_door=door("diner"), mill_door=buy("lumber"),
              post_board=door("post"), dealer_lot=list(lot_of["dealer"]["front"]), gym_ring=rel("gym", 0, 0))
    for k in SPOT_IDS:
        if k not in sp:
            findings.append(dict(what="the design names a spot the plan does not place", id=k))
    return sp


# ------------------------------------------------------------------ 5. checks (the same rules tools/map_audit.gd applies in the game)
def checks(nodes, edges, lots, g, findings):
    out = list(findings)
    for n in nodes:
        if n["type"] == "DEAD_END":
            out.append(dict(what="dead end without a turning place", x=n["x"], z=n["z"], road=edges[n["arms"][0]]["name"]))
        if n["deg"] >= 5:
            out.append(dict(what="junction with %d arms" % n["deg"], x=n["x"], z=n["z"]))
    # one connected network
    seen = {0}
    todo = [0]
    adj = {}
    for e in edges:
        adj.setdefault(e["a"], []).append(e["b"])
        adj.setdefault(e["b"], []).append(e["a"])
    start = edges[0]["a"]
    seen, todo = {start}, [start]
    while todo:
        for m in adj.get(todo.pop(), []):
            if m not in seen:
                seen.add(m)
                todo.append(m)
    for n in nodes:
        if n["id"] not in seen and n["arms"]:
            out.append(dict(what="road piece not connected to the network", x=n["x"], z=n["z"]))
    # junction shape: crossing angle, two junctions too close on one road
    for n in nodes:
        if n["deg"] < 3:
            continue
        dirs = []
        for a in n["arms"]:
            e = edges[a]
            pts = e["pts"] if e["a"] == n["id"] else e["pts"][::-1]
            q = pts[min(len(pts) - 1, 2)]
            dirs.append(math.atan2(q[1] - n["z"], q[0] - n["x"]))
        dirs.sort()
        for i in range(len(dirs)):
            d = (dirs[(i + 1) % len(dirs)] - dirs[i]) % (2 * math.pi)
            if d < math.radians(40):
                out.append(dict(what="junction arms only %d degrees apart" % round(math.degrees(d)), x=n["x"], z=n["z"]))
    for e in edges:
        if e["len"] < 14.0 and nodes[e["a"]]["deg"] >= 3 and nodes[e["b"]]["deg"] >= 3:
            out.append(dict(what="two junctions %.0f m apart" % e["len"], x=e["pts"][0][0], z=e["pts"][0][1], road=e["name"]))
        if e["max_grade"] > CLASSES[e["cls"]]["grade"] + 0.005:
            out.append(dict(what="road steeper than its class allows (%.1f %%)" % (e["max_grade"] * 100), road=e["name"], x=e["pts"][0][0], z=e["pts"][0][1]))
    for l in lots:
        on_shelf = any(fx <= l["bld"]["x"] <= fx + fw and fz <= l["bld"]["z"] <= fz + fd for _i, fx, fz, fw, fd, _b in FLATS)
        if l.get("level", True) and not on_shelf:   # a pad on a planned shelf (the castle's summit) is cut on purpose
            cut = base_h(l["bld"]["x"], l["bld"]["z"]) - l["y"]
            if abs(cut) > (MAX_CUT_PAD if l["kind"] == "pad" else MAX_CUT + 0.01):
                out.append(dict(what="a building pad would stand %s (%.1f m)" % ("in a pit" if cut > 0 else "on a tower", abs(cut)), id=l["id"], x=l["x"], z=l["z"]))
    # lots: again, independently of the grammar that made them
    for i, l in enumerate(lots):
        why = ""
        xs = [p[0] for p in l["corners"]]
        zs = [p[1] for p in l["corners"]]
        for (a, b, hw, name) in g.segs.get(min(xs), min(zs), max(xs), max(zs)):
            if l.get("head") and name == l["road"]:
                continue
            for p in rect_samples(l["corners"], 2.0):
                if dist(p, seg_closest(p, a, b)[0]) < hw - 0.05:
                    why = "lot on road " + name
        for o in g.lots.get(min(xs), min(zs), max(xs), max(zs)):
            if o is not l and sat_overlap(l["corners"], o["corners"]):
                why = "lot overlaps lot " + o["id"]
        fd = min(dist(tuple(l["front"]), seg_closest(tuple(l["front"]), a, b)[0]) - hw for (a, b, hw, name) in g.segs.get(l["front"][0] - 1, l["front"][1] - 1, l["front"][0] + 1, l["front"][1] + 1))
        if fd > (11.5 if l["kind"] == "pad" else 1.5):
            why = "lot front is not on a street (%.1f m)" % fd
        if why:
            out.append(dict(what=why, id=l["id"], x=l["x"], z=l["z"]))
    return out


# ------------------------------------------------------------------ 6. drive times
def drive_times(nodes, edges, lots, places):
    adj = {}
    for e in edges:
        t = e["len"] / CLASSES[e["cls"]]["cruise"] + 2.0
        adj.setdefault(e["a"], []).append((e["b"], t, e["len"]))
        adj.setdefault(e["b"], []).append((e["a"], t, e["len"]))

    def node_near(p):
        return min(nodes, key=lambda n: dist(p, (n["x"], n["z"])) if n["arms"] else 1e18)["id"]

    def run(a):
        best = {a: (0.0, 0.0)}
        pq = [(0.0, 0.0, a)]
        while pq:
            t, d, u = heapq.heappop(pq)
            if t > best[u][0] + 1e-9:
                continue
            for v, w, l in adj.get(u, []):
                if v not in best or t + w < best[v][0]:
                    best[v] = (t + w, d + l)
                    heapq.heappush(pq, (t + w, d + l, v))
        return best

    def spot(pid):
        pl = next((p for p in places if p["id"] == pid), None)
        if pl is None:   # the pad did not fit (a finding): any point, so the table can still be made
            near = next(p["near"] for p in PADS if p["id"] == pid)
            return tuple(near) if not isinstance(near, str) else (0.0, 0.0)
        l = next(l for l in lots if l["id"] == pl["lot"])
        return tuple(l["front"])

    stops = [("Ranch gate", tuple(RANCH["gate"])), ("Old Town plaza", (150, 0)), ("Downtown (The Lucky Reindeer)", spot("casino")), ("Sleighway Motors", spot("dealer")),
             ("Northwind Airfield", spot("terminal")), ("Lake rink", spot("rink")), ("Castle", spot("castle")), ("Raceway", spot("raceway")),
             ("Hollowbrook gate", (1000, -720)), ("Starfall House (hidden lane)", spot("mansion")), ("Bramble Livestock Market", spot("livestock")),
             ("Bear Woods campground", spot("campground")), ("Whitetail Meadows trailhead", spot("meadows_trailhead")), ("Timberline Lumber Mill", spot("lumber")),
             ("The Honest Cut", spot("butcher"))]
    rows = []
    res = {}
    for nm, p in stops:
        res[nm] = run(node_near(p))
    for nm, p in stops[1:]:
        t, d = res["Ranch gate"][node_near(p)]
        t2, d2 = res["Old Town plaza"][node_near(p)]
        rows.append(dict(to=nm, from_ranch_s=round(t), from_ranch_m=round(d), from_plaza_s=round(t2), from_plaza_m=round(d2)))
    return rows


# ------------------------------------------------------------------ town frame -> plan frame (see ORIGIN at the top)
def shift_plan(plan):
    ox, oz = ORIGIN

    def P(q):
        return [round(q[0] + ox, 2), round(q[1] + oz, 2)] + [v for v in list(q)[2:]]

    def RC(r):
        return [round(r[0] + ox, 2), round(r[1] + oz, 2), r[2], r[3]]

    plan["origin"] = [ox, oz]
    plan["frame"] = "plan frame = town frame + origin; the ranch gate is at (-168, 0), the home clearing at height 0"
    b = plan["bounds"]
    plan["bounds"] = [b[0] + ox, b[1] + oz, b[2] + ox, b[3] + oz]
    t = plan["terrain"]
    t["hills"] = [[h[0] + ox, h[1] + oz, h[2], h[3]] for h in t["hills"]]
    t["home"]["rect"] = RC(t["home"]["rect"])
    plan["proof_corner"] = RC(plan["proof_corner"])
    for n in plan["nodes"]:
        n["x"], n["z"] = round(n["x"] + ox, 2), round(n["z"] + oz, 2)
    for e in plan["edges"]:
        e["pts"] = [P(q) for q in e["pts"]]
    for st in plan["streets"]:
        st["pts"] = [P(q) for q in st["pts"]]
    for key in ("circles", "bridges", "places", "parking", "crossings"):
        for row in plan[key]:
            row["x"], row["z"] = round(row["x"] + ox, 2), round(row["z"] + oz, 2)
    w = plan["water"]
    w["lake"]["c"] = P(w["lake"]["c"])
    for rv in w["rivers"]:
        rv["pts"] = [P(q) for q in rv["pts"]]
        bb = rv["bbox"]
        rv["bbox"] = [bb[0] + ox, bb[1] + oz, bb[2] + ox, bb[3] + oz]
    plan["rail"] = {k: [P(q) for q in v] for k, v in plan["rail"].items()}
    plan["districts"] = [dict(d, poly=[P(q) for q in d["poly"]]) for d in plan["districts"]]
    plan["wild"] = [dict(d, poly=[P(q) for q in d["poly"]], signs=[P(q) for q in d.get("signs", [])]) for d in plan["wild"]]
    r = dict(plan["ranch"])
    r["plot"], r["home"], r["gate"], r["yard"] = RC(r["plot"]), RC(r["home"]), P(r["gate"]), P(r["yard"])
    r["zones"] = [dict(z, rect=RC(z["rect"])) for z in r["zones"]]
    r["spots"] = {k: P(v) for k, v in r["spots"].items()}
    plan["ranch"] = r
    plan["reserved"] = [[rs[0]] + RC(rs[1:]) for rs in plan["reserved"]]
    feats = []
    for f in plan["features"]:
        f = dict(f)
        if f.get("pts"):
            f["pts"] = [P(q) for q in f["pts"]]
        if f.get("rect"):
            f["rect"] = RC(f["rect"])
        if f.get("gate"):
            f["gate"] = P(f["gate"])
        feats.append(f)
    plan["features"] = feats
    plan["flats"] = [dict(f, rect=RC(f["rect"])) for f in plan["flats"]]
    plan["spots"] = {k: P(v) for k, v in plan["spots"].items()}
    for l in plan["lots"]:
        l["x"], l["z"] = round(l["x"] + ox, 2), round(l["z"] + oz, 2)
        l["corners"] = [P(q) for q in l["corners"]]
        for key in ("front", "door", "curb", "drive_end", "buy"):
            if key in l:
                l[key] = P(l[key])
        if "buy_bay" in l:
            l["buy_bay"] = P(l["buy_bay"])
        l["bld"] = dict(l["bld"], x=round(l["bld"]["x"] + ox, 2), z=round(l["bld"]["z"] + oz, 2))


# ------------------------------------------------------------------ main
def main():
    for rv in RIVERS:
        rv["poly"] = catmull([(float(x), float(z)) for x, z in rv["pts"]], False, 12.0)
    nodes, edges = build_network()
    junction_types(nodes, edges)
    grade_roads(nodes, edges)
    bridges = find_bridges(edges)
    lots, places, circles, findings, g = lots_and_places(nodes, edges)
    lake_y = water_levels()
    flat_rows = flats(edges, lots)
    bays = parking(nodes, edges, lots)
    zebras = crossings(nodes, edges)
    spot_rows = spots(lots, places, findings)
    probs = checks(nodes, edges, lots, g, findings)
    times = drive_times(nodes, edges, lots, places)
    town = next(t for t in times if t["to"] == "Old Town plaza")
    if not 1000 <= town["from_ranch_m"] <= 1600:
        probs.append(dict(what="the ranch gate must be 1.0 to 1.6 km by road from the Old Town plaza (design 7.1)", metres=town["from_ranch_m"]))
    r2 = lambda p: [round(p[0], 2), round(p[1], 2)]
    total_len = {}
    for e in edges:
        total_len[e["cls"]] = total_len.get(e["cls"], 0.0) + e["len"]
    jt = {}
    for n in nodes:
        if n["arms"]:
            jt[n["type"]] = jt.get(n["type"], 0) + 1
    plan = dict(
        version=6, name="Evergreen Valley", units="metres; x east, z south; y up", bounds=list(BOUNDS), rim=RIM,
        classes=CLASSES, lot_kinds={k: dict(front=v["front"], depth=v["depth"], setback=v["setback"], bld=list(v["bld"]), drive=v["drive"]) for k, v in LOTS.items()},
        circle_r=CIRCLE_R,
        terrain=dict(base="6 + 2.2*sin(tx*0.0061+1.3)*cos(tz*0.0053-0.4) + 1.4*sin(tx*0.013-tz*0.011) + hills + rim - datum, with tx = x - origin.x, tz = z - origin.y; then levelled to 0 on `home`",
                     hills=[list(h) for h in HILLS], datum=round(DATUM, 4), home=dict(rect=list(HOME), y=0.0, blend=HOME_BLEND),
                     rim_rise=48.0, road_shoulder=[2.0, 26.0], lot_blend=8.0),
        proof_corner=[-200.0, -235.0, 230.0, 180.0],
        nodes=[dict(id=n["id"], x=n["x"], z=n["z"], y=round(n["y"], 2), type=n["type"], deg=n["deg"], arms=n["arms"]) for n in nodes if n["arms"]],
        edges=[dict(id=e["id"], name=e["name"], cls=e["cls"], a=e["a"], b=e["b"], len=round(e["len"], 1), max_grade=round(e["max_grade"], 3),
                    district=R[e["road"]]["district"], pts=[[round(p[0], 2), round(p[1], 2), round(y, 2)] for p, y in zip(e["pts"], e["ys"])]) for e in edges],
        streets=[dict(name=r["name"], cls=r["cls"], closed=r["closed"], district=r["district"], note=r["note"], ends=r["ends"],
                      length=round(cum_len(r["poly"])[-1], 1), pts=[r2(q) for q in r["poly"]]) for r in R],
        circles=circles, bridges=bridges,
        water=dict(lake=dict(LAKE, y=round(lake_y, 2)), bank=0.8, bed=1.4,
                   rivers=[dict(name=rv["name"], w=rv["w"], pts=[[round(q[0], 2), round(q[1], 2), round(y, 2)] for q, y in zip(rv["poly"], rv["ys"])],
                                bbox=[min(q[0] for q in rv["poly"]), min(q[1] for q in rv["poly"]), max(q[0] for q in rv["poly"]), max(q[1] for q in rv["poly"])]) for rv in RIVERS]),
        flats=flat_rows, parking=bays, crossings=zebras, spots=spot_rows, roundabout_r=15.0,
        rail=dict(old_branch=RAIL, main_line=RAIL_OUT),
        districts=DISTRICTS, wild=WILD, ranch=RANCH, reserved=RESERVED,
        features=[dict(f, pts=([r2(q) for q in (catmull([(float(x), float(z)) for x, z in f["pts"]], True, 12.0) if f.get("closed") and f["kind"] == "track" else f["pts"])] if "pts" in f else None)) for f in FEATURES],
        lots=[{k: (v if k != "corners" else [r2(p) for p in v]) for k, v in l.items()} for l in lots],
        places=places, drive_times=times,
        stats=dict(road_m={k: round(v) for k, v in total_len.items()}, road_total_m=round(sum(total_len.values())), junctions=jt,
                   lots=len(lots), lots_by_kind={k: sum(1 for l in lots if l["kind"] == k) for k in list(LOTS) + ["pad"]}, places=len(places), bridges=len(bridges),
                   parking_bays=len(bays), crossings=len(zebras), spots=len(spot_rows), buying_doors=sum(1 for l in lots if "buy" in l)),
        findings=probs,
    )
    shift_plan(plan)
    os.makedirs(os.path.join(ROOT, "data"), exist_ok=True)
    with io.open(os.path.join(ROOT, "data", "map_plan.json"), "w", encoding="utf-8", newline="") as f:
        json.dump(plan, f, separators=(",", ":"))
    print("[mapplan] nodes %d edges %d streets %d lots %d places %d bridges %d" % (len(plan["nodes"]), len(edges), len(R), len(lots), len(places), len(bridges)))
    print("[mapplan] road metres by class:", plan["stats"]["road_m"], "total", plan["stats"]["road_total_m"])
    print("[mapplan] junction types:", jt)
    print("[mapplan] lots by kind:", plan["stats"]["lots_by_kind"])
    print("[mapplan] parking bays %d, zebra crossings %d, spots %d, buying doors %d, lake ice at %.1f" % (len(bays), len(zebras), len(spot_rows), plan["stats"]["buying_doors"], lake_y))
    for b in bridges:
        print("[mapplan] bridge:", b["road"], b["x"], b["z"], "span", b["span"])
    for t in times:
        print("[mapplan] drive: ranch -> %-24s %4d s %5d m | plaza -> %4d s %5d m" % (t["to"], t["from_ranch_s"], t["from_ranch_m"], t["from_plaza_s"], t["from_plaza_m"]))
    # the address book: every place with its new address and where it stood on the old map
    dn = {d["id"]: d["name"] for d in DISTRICTS}
    rows = ["# Address book of the new map (written by tools/map_plan_gen.py - do not edit by hand)", "",
            "| Place | New address | District | Where it comes from |", "|---|---|---|---|"]
    for pl in sorted(places, key=lambda p: (dn.get(p["district"], p["district"]), p["name"])):
        rows.append("| %s | %s | %s | %s |" % (pl["name"], pl.get("address", ""), dn.get(pl["district"], pl["district"]), pl["today"] + ((" - " + pl["note"]) if pl["note"] else "")))
    os.makedirs(os.path.join(ROOT, "docs", "full"), exist_ok=True)
    with io.open(os.path.join(ROOT, "docs", "full", "MAP_PLACES.md"), "w", encoding="utf-8", newline="") as f:
        f.write("\n".join(rows) + "\n")
    print("[mapplan] FINDINGS: %d" % len(probs))
    for p in probs[:60]:
        print("   ", p)
    return plan, lots


if __name__ == "__main__":
    plan, lots = main()
    if "--nodraw" not in sys.argv:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import map_plan_draw
        map_plan_draw.draw_all(plan)
