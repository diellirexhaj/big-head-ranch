"""Plan check, the Python twin of MapPlan.height_check() (road part): round every junction, on the carriageway, the
second difference of the road height over 25 cm must stay under 2 cm (a step or a crease). Fast (seconds).
Usage: python tools/map_smooth_check.py     (from the project folder)"""
import math

from map_height import d, near, road_height, P

steps, worst, where = 0, 0.0, None
for n in d["nodes"]:
    gx = -10.0
    while gx <= 10.0:
        gz = -10.0
        while gz <= 10.0:
            x, z = n["x"] + gx, n["z"] + gz

            def on(x, z):
                r = near(x, z)
                return r[0] >= 0 and r[1] <= P[r[0]][6] - 0.3
            if on(x, z):
                h0 = road_height(x, z)[0]
                for dx, dz in ((0.25, 0.0), (0.0, 0.25)):
                    if on(x + dx, z + dz) and on(x - dx, z - dz):
                        j = abs(road_height(x + dx, z + dz)[0] - 2.0 * h0 + road_height(x - dx, z - dz)[0])
                        if j > 0.02:
                            steps += 1
                        if j > worst:
                            worst, where = j, (round(x, 1), round(z, 1))
            gz += 1.25
        gx += 1.25
print("road steps round %d junctions: %d, worst second difference %.4f m at %s" % (len(d["nodes"]), steps, worst, where))
