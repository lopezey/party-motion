# Lightweight celebration layer: particle bursts, confetti, rings, floating
# score text and big center banners. Everything is drawn in _draw, so there
# are no particle resources to configure and nothing to clean up.
extends Node2D

const MAX_PARTICLES := 700

var particles: Array[Dictionary] = []
var texts: Array = []
var rings: Array = []
var banner := {}
var display_font := SystemFont.new()
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	z_index = 50
	display_font.font_names = PackedStringArray(["Luckiest Guy", "Arial Black", "Arial"])
	display_font.font_weight = 900


func burst(at: Vector2, color: Color, count := 14, speed := 280.0) -> void:
	for index in range(count):
		var angle := rng.randf() * TAU
		add_particle({
			"pos": at, "vel": Vector2.from_angle(angle) * rng.randf_range(speed * 0.35, speed),
			"life": rng.randf_range(0.35, 0.7), "size": rng.randf_range(3.0, 7.0),
			"color": color.lerp(Color.WHITE, rng.randf() * 0.35), "gravity": 380.0, "kind": 0
		})


func sparkle(at: Vector2, color: Color, count := 2) -> void:
	for index in range(count):
		add_particle({
			"pos": at + Vector2(rng.randf_range(-18, 18), rng.randf_range(-12, 12)),
			"vel": Vector2(rng.randf_range(-30, 30), rng.randf_range(-120, -50)),
			"life": rng.randf_range(0.4, 0.8), "size": rng.randf_range(2.5, 5.0),
			"color": color.lerp(Color.WHITE, 0.4), "gravity": -40.0, "kind": 2
		})


func dust(at: Vector2, color: Color) -> void:
	add_particle({
		"pos": at + Vector2(rng.randf_range(-4, 4), rng.randf_range(-6, 6)),
		"vel": Vector2(rng.randf_range(-160, -60), rng.randf_range(-40, 10)),
		"life": rng.randf_range(0.25, 0.5), "size": rng.randf_range(3.0, 6.0),
		"color": Color(color, 0.7), "gravity": 60.0, "kind": 0
	})


func confetti(area: Rect2, count := 140, palette: Array = []) -> void:
	if palette.is_empty():
		palette = [Color("ff5c8a"), Color("ffd84d"), Color("6ee8ad"), Color("58d6ff"), Color("b29aee")]
	for index in range(count):
		add_particle({
			"pos": Vector2(rng.randf_range(area.position.x, area.end.x), area.position.y - rng.randf_range(0, 260)),
			"vel": Vector2(rng.randf_range(-70, 70), rng.randf_range(80, 220)),
			"life": rng.randf_range(2.4, 4.0), "size": rng.randf_range(6.0, 11.0),
			"color": palette[rng.randi() % palette.size()], "gravity": 60.0, "kind": 1,
			"rot": rng.randf() * TAU, "spin": rng.randf_range(-9, 9), "sway": rng.randf() * TAU
		})


func ring(at: Vector2, color: Color, radius := 70.0, width := 6.0) -> void:
	rings.append({"pos": at, "color": color, "radius": radius, "width": width, "age": 0.0, "life": 0.45})


func pop_text(at: Vector2, text: String, color: Color, font_size := 30) -> void:
	texts.append({"pos": at, "text": text, "color": color, "size": font_size, "age": 0.0, "life": 0.9})


## Large centered word ("GO!", "TIME!") that punches in and fades out.
func show_banner(text: String, color: Color, center: Vector2, life := 0.9, font_size := 150) -> void:
	banner = {"text": text, "color": color, "center": center, "age": 0.0, "life": life, "size": font_size}


func add_particle(particle: Dictionary) -> void:
	if particles.size() >= MAX_PARTICLES:
		particles.pop_front()
	particle["age"] = 0.0
	particles.append(particle)


func clear() -> void:
	particles.clear()
	texts.clear()
	rings.clear()
	banner = {}


func _process(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for particle in particles:
		particle["age"] += delta
		if particle["age"] >= particle["life"]:
			continue
		particle["vel"].y += particle["gravity"] * delta
		if particle["kind"] == 1:
			particle["rot"] += particle["spin"] * delta
			particle["sway"] += delta * 3.0
			particle["vel"].x += sin(particle["sway"]) * 40.0 * delta
		else:
			particle["vel"] *= exp(-2.2 * delta)
		particle["pos"] += particle["vel"] * delta
		alive.append(particle)
	particles = alive
	for item in texts:
		item["age"] += delta
	for item in rings:
		item["age"] += delta
	texts = texts.filter(func(item): return item["age"] < item["life"])
	rings = rings.filter(func(item): return item["age"] < item["life"])
	if not banner.is_empty():
		banner["age"] += delta
		if banner["age"] >= banner["life"]:
			banner = {}
	queue_redraw()


func _draw() -> void:
	for item in rings:
		var t: float = item["age"] / item["life"]
		var eased := 1.0 - pow(1.0 - t, 3.0)
		draw_arc(item["pos"], item["radius"] * (0.3 + 0.7 * eased), 0, TAU, 40, Color(item["color"], 1.0 - t), item["width"] * (1.0 - t * 0.6), true)
	for particle in particles:
		var fade := 1.0 - pow(particle["age"] / particle["life"], 2.0)
		var color: Color = particle["color"]
		color.a *= fade
		if particle["kind"] == 1:
			draw_set_transform(particle["pos"], particle["rot"], Vector2(1.0, absf(cos(particle["rot"] * 0.7)) * 0.8 + 0.2))
			draw_rect(Rect2(-particle["size"] * 0.5, -particle["size"] * 0.3, particle["size"], particle["size"] * 0.6), color)
			draw_set_transform(Vector2.ZERO)
		elif particle["kind"] == 2:
			var s: float = particle["size"] * fade
			draw_line(particle["pos"] - Vector2(s, 0), particle["pos"] + Vector2(s, 0), color, 2.0, true)
			draw_line(particle["pos"] - Vector2(0, s), particle["pos"] + Vector2(0, s), color, 2.0, true)
		else:
			draw_circle(particle["pos"], particle["size"] * (0.5 + 0.5 * fade), color)
	for item in texts:
		var t: float = item["age"] / item["life"]
		var rise := 1.0 - pow(1.0 - t, 2.0)
		var punch := 1.0 + 0.5 * maxf(0.0, 1.0 - t * 6.0)
		var font_size := int(item["size"] * punch)
		var width := display_font.get_string_size(item["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at: Vector2 = item["pos"] + Vector2(-width * 0.5, -rise * 56.0)
		var alpha := 1.0 - maxf(0.0, t - 0.6) / 0.4
		draw_string_outline(display_font, at, item["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0.04, 0.03, 0.1, alpha))
		draw_string(display_font, at, item["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(item["color"], alpha))
	if not banner.is_empty():
		var t: float = banner["age"] / banner["life"]
		var scale_in := 1.0 + 1.2 * pow(maxf(0.0, 1.0 - t * 5.0), 2.0)
		var alpha := 1.0 - maxf(0.0, t - 0.55) / 0.45
		var font_size := int(banner["size"] * scale_in)
		var text_size := display_font.get_string_size(banner["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var at: Vector2 = banner["center"] + Vector2(-text_size.x * 0.5, font_size * 0.36)
		draw_string_outline(display_font, at + Vector2(0, 8), banner["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 22, Color(0.02, 0.01, 0.06, alpha * 0.6))
		draw_string_outline(display_font, at, banner["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 16, Color(0.04, 0.03, 0.1, alpha))
		draw_string(display_font, at, banner["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(banner["color"], alpha))
