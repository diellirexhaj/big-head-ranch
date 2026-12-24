# Roads seat: how hard a car at its road class's cruise speed is thrown up/down by the plan's changes of slope,
# with the rounding plan_roads.gd gives them (bv = min(0.45 * shorter piece, 3.5, 0.1 / dg)).
# a = v^2 * dg / (2 * bv)   (a parabola over 2*bv metres)
import io, json, sys
d = json.load(io.open(sys.argv[1] if len(sys.argv) > 1 else "data/map_plan.json", encoding="utf-8"))
cls = d["classes"]
cap = float(sys.argv[2]) if len(sys.argv) > 2 else 3.5
rows = []
for e in d["edges"]:
    p = e["pts"]
    v = cls[e["cls"]]["cruise"]
    cum = [0.0]
    for i in range(1, len(p)):
        cum.append(cum[-1] + ((p[i][0] - p[i-1][0]) ** 2 + (p[i][1] - p[i-1][1]) ** 2) ** 0.5)
    for i in range(1, len(p) - 1):
        la = cum[i] - cum[i-1]; lb = cum[i+1] - cum[i]
        if la < 0.05 or lb < 0.05:
            continue
        dg = abs((p[i+1][2] - p[i][2]) / lb - (p[i][2] - p[i-1][2]) / la)
        if dg <= 0.0015:
            continue
        bv = min(min(la, lb) * 0.45, min(cap, 0.1 / dg))
        a = v * v * dg / (2 * bv)
        rows.append((a, e["name"], e["cls"], e["id"], round(p[i][0]), round(p[i][1]), round(dg, 4), round(bv, 2), round(min(la, lb), 1)))
rows.sort(reverse=True)
print("changes of slope: %d, over 3 m/s2: %d, over 2: %d" % (len(rows), sum(1 for r in rows if r[0] > 3), sum(1 for r in rows if r[0] > 2)))
for r in rows[:25]:
    print("%.2f m/s2  %s (%s, edge %d) at %d,%d  dg %.4f  round %.2f m  shorter piece %.1f m" % r)
