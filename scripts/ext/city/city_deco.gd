class_name CityDeco
extends RefCounted
## New Evergreen (city seat): the Christmas dressing of one house front. Every building mixes two of eight
## decoration kinds with one of eight bulb colour sets (fixed by the plan), so no two neighbours match.
## 0 roofline lights  1 green garland with bows  2 a candle in every window  3 lights round the windows
## 4 big wreath  5 icicle lights  6 strings of lights down the front  7 a gift ribbon with a bow

static func dress(d: Dictionary, _rng: RandomNumberGenerator, fx: Transform3D, fw: float, h: float, high_only: bool, trim: SurfaceTool, glow: SurfaceTool) -> void:
	var deco: Array = d["deco"]
	for k in 2:
		_one(int(deco[k]), d, fx, fw, h, high_only, trim, glow)


static func _one(kind: int, d: Dictionary, fx: Transform3D, fw: float, h: float, high_only: bool, trim: SurfaceTool, glow: SurfaceTool) -> void:
	var floors: int = d["floors"]
	var scheme: int = d["scheme"]
	var cols: Array = CityStreet.SCHEMES[scheme % CityStreet.SCHEMES.size()]
	var n: int = maxi(1, int((fw - 1.0) / 2.5))
	var step := fw / float(n)
	var x0 := -fw * 0.5
	var row_fl: int = floors - 1 if high_only else 1
	var y_row := CityPlan.G_H + float(row_fl - 1) * CityPlan.F_H + 1.85
	var gap_y := y_row - 1.6 if high_only else y_row + 1.6
	var lo := y_row - 1.6 if high_only else CityPlan.G_H + 0.35
	var mid_x := 0.0 if n % 2 == 0 or n == 1 else step * 0.5
	var green := CityBuild.lin("#1f6b3a")
	var red := CityBuild.lin("#c21f2b")
	match kind:
		0:
			for c in n:
				CityStreet.bulb_string(trim, fx * Vector3(x0 + step * float(c), h - 0.25, 0.55), fx * Vector3(x0 + step * float(c + 1), h - 0.25, 0.55), scheme, 0.4, 0.42)
		1:
			var gy := y_row - 1.35
			for c in n:
				var a := Vector3(x0 + step * float(c) + 0.1, gy, 0.2)
				var b := Vector3(x0 + step * float(c + 1) - 0.1, gy, 0.2)
				var prev := a
				for i in range(1, 7):
					var t := float(i) / 6.0
					var p := a.lerp(b, t) - Vector3(0, 0.42 * 4.0 * t * (1.0 - t), 0)
					Props.vc_beam(trim, fx * prev, fx * p, 0.2, green)
					if i < 6:
						CityStreet.bulb(fx * (p + Vector3(0, -0.02, 0.14)), cols[i % cols.size()], 0.9)
					prev = p
			for c in n + 1:
				var bx := clampf(x0 + step * float(c), x0 + 0.25, -x0 - 0.25)
				Props.vc_box(trim, Vector3(0.5, 0.3, 0.16), fx * CityBuild.T(bx, gy, 0.3), red)
				Props.vc_box(trim, Vector3(0.14, 0.5, 0.1), fx * CityBuild.T(bx - 0.12, gy - 0.3, 0.3), red)
				Props.vc_box(trim, Vector3(0.14, 0.5, 0.1), fx * CityBuild.T(bx + 0.12, gy - 0.3, 0.3), red)
		2:
			var flame := Color("#ffd27a")
			flame.a = 0.5
			for fl in range(3 if high_only else 1, floors):
				var y := CityPlan.G_H + float(fl - 1) * CityPlan.F_H + 1.85 - 0.96
				for c in n:
					var x := x0 + step * (float(c) + 0.5)
					Props.vc_box(trim, Vector3(0.07, 0.26, 0.07), fx * CityBuild.T(x, y + 0.13, 0.22), CityBuild.lin("#f1ead8"))
					Props.vc_box(glow, Vector3(0.11, 0.17, 0.11), fx * CityBuild.T(x, y + 0.34, 0.22), flame)
		3:
			for c in n:
				var x := x0 + step * (float(c) + 0.5)
				var hw := 0.82
				var hh := 1.1
				var corners: Array[Vector3] = [Vector3(x - hw, y_row - hh, 0.2), Vector3(x + hw, y_row - hh, 0.2), Vector3(x + hw, y_row + hh, 0.2), Vector3(x - hw, y_row + hh, 0.2)]
				var k := 0
				for e in 4:
					var a := corners[e]
					var b := corners[(e + 1) % 4]
					var m: int = int(a.distance_to(b) / 0.36)
					for i in m:
						CityStreet.bulb(fx * a.lerp(b, float(i) / float(m)), cols[k % cols.size()], 0.85)
						k += 1
		4:
			var wxf := fx * CityBuild.T(mid_x, gap_y, 0.24)
			CityStreet.wreath(trim, wxf, 1.05)
			for i in 14:
				var a := TAU * float(i) / 14.0
				CityStreet.bulb(wxf * Vector3(cos(a) * 1.05, sin(a) * 1.05, 0.26), cols[i % cols.size()], 1.1)
		5:
			var x := x0 + 0.3
			var i := 0
			while x < -x0 - 0.2:
				var drops: int = 1 + (i * 7 + int(d["seed"]) % 5) % 4
				for j in drops:
					CityStreet.bulb(fx * Vector3(x, h - 0.3 - 0.24 * float(j), 0.52), "#dff1ff" if (i + j) % 3 != 0 else "#ffffff", 0.75)
				x += 0.45
				i += 1
		6:
			var xs: Array[float] = [x0 + 0.22, -x0 - 0.22]
			if n % 2 == 0:
				xs.append(0.0)
			for x: float in xs:
				var y := h - 0.5
				var i := 0
				while y > lo:
					CityStreet.bulb(fx * Vector3(x, y, 0.14), cols[i % cols.size()], 0.95)
					y -= 0.5
					i += 1
		_:
			var wall := Color(String(d["wall"]))
			var rib := CityBuild.lin("#e0b040") if wall.r > wall.g * 1.35 else red
			Props.vc_box(trim, Vector3(0.45, h - lo, 0.06), fx * CityBuild.T(mid_x, (h + lo) * 0.5, 0.05), rib)
			Props.vc_box(trim, Vector3(fw - 0.1, 0.45, 0.06), fx * CityBuild.T(0, gap_y, 0.05), rib)
			for s: float in [-1.0, 1.0]:
				Props.vc_box(trim, Vector3(1.2, 0.55, 0.28), fx * Transform3D(Basis(Vector3(0, 0, 1), s * 0.5), Vector3(mid_x + s * 0.6, gap_y + 0.3, 0.22)), rib)
				Props.vc_box(trim, Vector3(0.32, 1.3, 0.12), fx * Transform3D(Basis(Vector3(0, 0, 1), s * 0.28), Vector3(mid_x + s * 0.32, gap_y - 0.75, 0.16)), rib)
			Props.vc_box(trim, Vector3(0.45, 0.45, 0.4), fx * CityBuild.T(mid_x, gap_y, 0.25), rib.darkened(0.15))
