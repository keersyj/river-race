## Stylized 2D vector power-up icon control for the v0.4.0 2-Slot FIFO HUD (src/ui/).
## Draws crisp, unmistakable icons at any size (large Slot 1 primary & compact Slot 2 secondary)
## for all 6 power-ups: Anchor, Cannon, Humpback Whale, Shark Attack, Outboard Motor, Energy Drink.
class_name PowerUpIcon
extends Control

var item_id: int = VesselState.ITEM_NONE:
	set(v):
		if item_id != v:
			item_id = v
			queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func _draw() -> void:
	var s: float = minf(size.x, size.y)
	if s < 8.0:
		return
	var c: Vector2 = size * 0.5
	var r: float = s * 0.44
	var col: Color = VesselState.item_color(item_id)

	if item_id == VesselState.ITEM_NONE:
		draw_arc(c, r * 0.65, 0.0, TAU, 24, Color(0.55, 0.70, 0.80, 0.35), maxf(1.5, s * 0.05), true)
		return

	# Soft glowing circular backdrop
	draw_circle(c, r * 0.98, Color(col.r, col.g, col.b, 0.18))
	draw_arc(c, r * 0.96, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.55), maxf(1.4, s * 0.045), true)

	match item_id:
		VesselState.ITEM_ANCHOR:
			var lw: float = maxf(2.2, s * 0.085)
			var iron: Color = Color(1.0, 0.76, 0.36)
			draw_arc(c + Vector2(0.0, -r * 0.58), r * 0.18, 0.0, TAU, 16, iron, lw * 0.85, true)
			draw_line(c + Vector2(0.0, -r * 0.40), c + Vector2(0.0, r * 0.58), iron, lw, true)
			draw_line(c + Vector2(-r * 0.42, -r * 0.16), c + Vector2(r * 0.42, -r * 0.16), iron, lw * 0.9, true)
			draw_arc(c + Vector2(0.0, r * 0.10), r * 0.52, 0.18 * PI, 0.82 * PI, 18, iron, lw, true)
			# Fluke arrowheads
			for sx: float in [-1.0, 1.0]:
				var tip: Vector2 = c + Vector2(sx * r * 0.52, r * 0.24)
				draw_colored_polygon(PackedVector2Array([
					tip + Vector2(0.0, -r * 0.16),
					tip + Vector2(sx * r * 0.12, r * 0.12),
					tip + Vector2(-sx * r * 0.16, r * 0.06),
				]), iron)

		VesselState.ITEM_CANNON:
			# Naval iron cannon barrel + brass bands + wooden wheel + fiery cannonball
			var iron: Color = Color(0.24, 0.27, 0.34)
			var brass: Color = Color(1.0, 0.80, 0.26)
			var barrel: PackedVector2Array = PackedVector2Array([
				c + Vector2(-r * 0.62, r * 0.18),
				c + Vector2(r * 0.34, -r * 0.48),
				c + Vector2(r * 0.52, -r * 0.22),
				c + Vector2(-r * 0.42, r * 0.42),
			])
			draw_colored_polygon(barrel, iron)
			draw_polyline(barrel, brass, maxf(1.4, s * 0.045), true)
			draw_circle(c + Vector2(-r * 0.18, r * 0.36), r * 0.24, Color(0.62, 0.38, 0.16))
			draw_arc(c + Vector2(-r * 0.18, r * 0.36), r * 0.24, 0.0, TAU, 14, brass, maxf(1.4, s * 0.05), true)
			# Cannonball flying out with orange glow
			draw_circle(c + Vector2(r * 0.60, -r * 0.46), r * 0.22, Color(1.0, 0.56, 0.12, 0.75))
			draw_circle(c + Vector2(r * 0.60, -r * 0.46), r * 0.14, Color(0.18, 0.20, 0.25))

		VesselState.ITEM_HUMPBACK_WHALE:
			# Breaching Humpback Whale silhouette + broad notched tail fluke + water spout!
			var wcol: Color = Color(0.32, 0.78, 1.0)
			var body: PackedVector2Array = PackedVector2Array([
				c + Vector2(-r * 0.66, r * 0.16),
				c + Vector2(-r * 0.45, -r * 0.28),
				c + Vector2(r * 0.05, -r * 0.32),
				c + Vector2(r * 0.44, r * 0.04),
				c + Vector2(r * 0.18, r * 0.30),
				c + Vector2(-r * 0.38, r * 0.34),
			])
			draw_colored_polygon(body, wcol)
			# White belly stripe
			draw_line(c + Vector2(-r * 0.52, r * 0.22), c + Vector2(r * 0.12, r * 0.24), Color(0.95, 0.98, 1.0), maxf(2.0, s * 0.07), true)
			# Tail fluke
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(r * 0.38, r * 0.06),
				c + Vector2(r * 0.76, -r * 0.28),
				c + Vector2(r * 0.64, r * 0.06),
				c + Vector2(r * 0.76, r * 0.34),
			]), Color(0.55, 0.90, 1.0))
			# Twin spout jets
			var sw: float = maxf(1.5, s * 0.05)
			draw_line(c + Vector2(-r * 0.28, -r * 0.28), c + Vector2(-r * 0.44, -r * 0.68), Color(0.88, 0.98, 1.0), sw, true)
			draw_line(c + Vector2(-r * 0.22, -r * 0.28), c + Vector2(-r * 0.08, -r * 0.68), Color(0.88, 0.98, 1.0), sw, true)

		VesselState.ITEM_SHARK_ATTACK:
			# Iconic Great White dorsal fin slicing blue water waves + crimson danger accent!
			var fin: PackedVector2Array = PackedVector2Array([
				c + Vector2(-r * 0.48, r * 0.36),
				c + Vector2(-r * 0.12, -r * 0.58),
				c + Vector2(r * 0.44, -r * 0.64),
				c + Vector2(r * 0.28, -r * 0.05),
				c + Vector2(r * 0.52, r * 0.36),
			])
			draw_colored_polygon(fin, Color(0.85, 0.90, 0.96))
			draw_polyline(fin, Color(1.0, 0.24, 0.20), maxf(1.8, s * 0.065), true)
			# Red danger tip
			draw_circle(c + Vector2(r * 0.34, -r * 0.56), r * 0.12, Color(1.0, 0.22, 0.18))
			# Slicing water wave line
			draw_line(c + Vector2(-r * 0.68, r * 0.42), c + Vector2(r * 0.68, r * 0.42), Color(0.35, 0.88, 1.0), maxf(2.0, s * 0.075), true)

		VesselState.ITEM_OUTBOARD_MOTOR:
			# Outboard motor cowling + red racing stripe + shaft + spinning brass propeller!
			var cowl: Rect2 = Rect2(c + Vector2(-r * 0.56, -r * 0.58), Vector2(r * 0.82, r * 0.46))
			draw_rect(cowl, Color(0.22, 0.26, 0.34), true)
			draw_rect(Rect2(c + Vector2(-r * 0.56, -r * 0.40), Vector2(r * 0.82, r * 0.12)), Color(0.98, 0.22, 0.18), true)
			draw_rect(cowl, Color(0.30, 0.98, 0.56), false, maxf(1.4, s * 0.045))
			# Vertical shaft + lower unit
			draw_rect(Rect2(c + Vector2(-r * 0.24, -r * 0.12), Vector2(r * 0.22, r * 0.68)), Color(0.80, 0.86, 0.92), true)
			# Propeller blades
			draw_circle(c + Vector2(r * 0.18, r * 0.44), r * 0.16, Color(1.0, 0.82, 0.22))
			draw_line(c + Vector2(r * 0.18, r * 0.16), c + Vector2(r * 0.18, r * 0.72), Color(1.0, 0.82, 0.22), maxf(2.0, s * 0.07), true)
			# Speed lines
			var slw: float = maxf(1.4, s * 0.045)
			draw_line(c + Vector2(r * 0.36, -r * 0.38), c + Vector2(r * 0.74, -r * 0.38), Color(0.30, 1.0, 0.58), slw, true)
			draw_line(c + Vector2(r * 0.42, -r * 0.16), c + Vector2(r * 0.74, -r * 0.16), Color(0.30, 1.0, 0.58), slw, true)

		VesselState.ITEM_ENERGY_DRINK:
			# Crisp glowing neon-lime/cyan Energy Drink can with lightning bolt!
			var can: Rect2 = Rect2(c + Vector2(-r * 0.36, -r * 0.58), Vector2(r * 0.72, r * 1.16))
			draw_rect(can, Color(0.14, 0.32, 0.24), true)
			draw_rect(Rect2(c + Vector2(-r * 0.36, -r * 0.58), Vector2(r * 0.72, r * 0.16)), Color(0.85, 0.92, 0.96), true)
			draw_rect(can, Color(0.58, 1.0, 0.26), false, maxf(1.8, s * 0.06))
			# Bright lightning bolt across the can
			var bolt: PackedVector2Array = PackedVector2Array([
				c + Vector2(r * 0.08, -r * 0.34),
				c + Vector2(-r * 0.20, r * 0.06),
				c + Vector2(r * 0.02, r * 0.06),
				c + Vector2(-r * 0.08, r * 0.42),
				c + Vector2(r * 0.22, -r * 0.02),
				c + Vector2(r * 0.00, -r * 0.02),
			])
			draw_colored_polygon(bolt, Color(0.72, 1.0, 0.20))
