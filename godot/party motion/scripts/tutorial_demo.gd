# Looping "how to hold your phone" illustration for each tutorial screen.
# tilt: phone tips around and a slime rolls the same way.
# shake: phone pumps up and down while a slime runs along a track.
# balance: phone tips left/right and the slime follows a moving zone.
# freeze, peekaboo, hot, slalom, crank, beat, toss: see draw_extra().
@tool
extends Control

const Art := preload("res://party motion/scripts/sticker_art.gd")

@export_enum("tilt", "shake", "balance", "freeze", "peekaboo", "hot", "slalom", "crank", "beat", "toss") var mode := "tilt":
	set(value):
		mode = value
		queue_redraw()
@export var accent := Color("ff5c8a")
@export var slime := Color("6ee8ad")

var elapsed := 0.0


## Slalom only: a clipping window so gates slide in and out under the slope's edge.
var slope_window: Control


func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()
	sync_slope_window()


func slope_rect() -> Rect2:
	return Rect2(size.x * 0.08, size.y * 0.55, size.x * 0.84, size.y * 0.33)


func sync_slope_window() -> void:
	if mode != "slalom":
		if slope_window:
			slope_window.hide()
		return
	if slope_window == null:
		slope_window = Control.new()
		slope_window.clip_contents = true
		slope_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slope_window.draw.connect(draw_slope_window)
		add_child(slope_window, false, Node.INTERNAL_MODE_BACK)
	var inner := slope_rect().grow(-6)
	slope_window.position = inner.position
	slope_window.size = inner.size
	slope_window.show()
	slope_window.queue_redraw()


## Distance down the slope: speeds up over an 8 s loop, so the guide shows the
## game getting faster. Position stays continuous when the loop restarts.
func slope_distance() -> float:
	var loop := 8.0
	var t := fmod(elapsed, loop)
	return floorf(elapsed / loop) * (40.0 * loop + 3.75 * loop * loop) + 40.0 * t + 3.75 * t * t


func slope_x(distance: float, window_width: float) -> float:
	return window_width * 0.5 + sin(distance * TAU / 300.0) * window_width * 0.3


func draw_slope_window() -> void:
	var window := slope_window
	var width := window.size.x
	var feet_y := window.size.y - 12.0
	var travelled := slope_distance()
	var spacing := 70.0
	var first := floori((travelled - window.size.y) / spacing)
	for gate in range(first, ceili((travelled + feet_y + 20.0) / spacing) + 1):
		var at := gate * spacing
		var y := feet_y - (at - travelled)
		if y < -10.0 or y > window.size.y + 60.0:
			continue
		# Each gate sits exactly where the slime will be when it gets there.
		var gx := slope_x(at, width)
		for side: float in [-1.0, 1.0]:
			var pole := gx + side * 36.0
			window.draw_line(Vector2(pole, y), Vector2(pole, y - 26), Color("15101f"), 4.0, true)
			Art.polygon(window, PackedVector2Array([Vector2(pole, y - 28), Vector2(pole - side * 15, y - 22), Vector2(pole, y - 16)]), Color("ff5c8a") if posmod(gate, 2) == 0 else Color("4d7cff"), 1.5, Vector2(1, 2))
	var slime_at := Vector2(slope_x(travelled, width), feet_y)
	var points := PackedVector2Array()
	for index in range(40):
		var angle := TAU * index / 40.0
		var r := 18.0 * (1.0 + sin(angle * 3.0 + elapsed * 2.0) * 0.06)
		points.append(slime_at + Vector2(cos(angle) * r, sin(angle) * r * 0.9 - 18.0 * 0.9))
	window.draw_colored_polygon(points, slime)
	for side: float in [-1.0, 1.0]:
		window.draw_circle(slime_at + Vector2(side * 6.3, -18.9), 3.6, Color.WHITE)
		window.draw_circle(slime_at + Vector2(side * 6.3 + 1.0, -18.9), 2.0, Color("15101f"))


const EXTRA_MODES := ["freeze", "peekaboo", "hot", "slalom", "crank", "beat", "toss"]


func _draw() -> void:
	if mode in EXTRA_MODES:
		draw_extra()
		return
	var center := size * Vector2(0.5, 0.42)
	var stage := Rect2(Vector2(size.x * 0.08, size.y * 0.74), Vector2(size.x * 0.84, 16))
	var tilt := 0.0
	var offset := Vector2.ZERO
	var slime_x := 0.5
	match mode:
		"tilt":
			tilt = sin(elapsed * 1.6) * 0.38
			slime_x = 0.5 + sin(elapsed * 1.6 - 0.5) * 0.36
		"shake":
			offset.y = sin(elapsed * 22.0) * 16.0 * (0.6 + 0.4 * absf(sin(elapsed * 1.2)))
			slime_x = fmod(elapsed * 0.22, 1.0)
		"balance":
			tilt = sin(elapsed * 1.1) * 0.3
			slime_x = 0.5 + sin(elapsed * 1.1 - 0.3) * 0.32
	# Track / floor.
	draw_track(stage)
	if mode == "balance":
		var zone_center := 0.5 + sin(elapsed * 1.1 - 0.15) * 0.3
		var zone := Rect2(stage.position.x + stage.size.x * (zone_center - 0.12), stage.position.y - 14, stage.size.x * 0.24, stage.size.y + 28)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.43, 0.91, 0.68, 0.25)
		box.border_color = Color("6ee8ad")
		box.set_border_width_all(3)
		box.set_corner_radius_all(10)
		draw_style_box(box, zone)
	if mode == "shake":
		var finish_x := stage.end.x - 10
		for row in range(2):
			for column in range(2):
				draw_rect(Rect2(finish_x + column * 8, stage.position.y + row * 8, 8, 8), Color.WHITE if (row + column) % 2 == 0 else Color("15101f"))
	# Slime.
	var slime_pos := Vector2(stage.position.x + stage.size.x * clampf(slime_x, 0.04, 0.96), stage.position.y - 2)
	var bounce := absf(sin(elapsed * (14.0 if mode == "shake" else 3.0))) * (8.0 if mode == "shake" else 2.0)
	draw_blob(slime_pos - Vector2(0, bounce), 26.0, slime)
	# Phone.
	draw_set_transform(center + offset, tilt, Vector2.ONE)
	var phone := Rect2(Vector2(-46, -84), Vector2(92, 168))
	var body := StyleBoxFlat.new()
	body.bg_color = Color("1d1830")
	body.border_color = accent
	body.set_border_width_all(5)
	body.set_corner_radius_all(18)
	body.anti_aliasing = true
	draw_style_box(body, phone)
	draw_rect(Rect2(Vector2(-34, -66), Vector2(68, 124)), Color(accent, 0.18))
	draw_circle(Vector2(0, -8), 15.0, accent)
	draw_rect(Rect2(Vector2(-12, -78), Vector2(24, 4)), Color(1, 1, 1, 0.3))
	draw_set_transform(Vector2.ZERO)
	# Motion cue arrows.
	var cue := Color(1, 1, 1, 0.55 + 0.35 * sin(elapsed * 4.0))
	if mode == "shake":
		for side: float in [-1.0, 1.0]:
			var x := center.x + side * 82.0
			draw_line(Vector2(x, center.y - 40), Vector2(x, center.y + 40), cue, 4.0, true)
			draw_line(Vector2(x, center.y - 40), Vector2(x - 9, center.y - 28), cue, 4.0, true)
			draw_line(Vector2(x, center.y - 40), Vector2(x + 9, center.y - 28), cue, 4.0, true)
			draw_line(Vector2(x, center.y + 40), Vector2(x - 9, center.y + 28), cue, 4.0, true)
			draw_line(Vector2(x, center.y + 40), Vector2(x + 9, center.y + 28), cue, 4.0, true)
	else:
		draw_arc(center, 118.0, -PI * 0.5 - 0.55, -PI * 0.5 + 0.55, 24, cue, 4.0, true)
		for side: float in [-1.0, 1.0]:
			var tip := center + Vector2.from_angle(-PI * 0.5 + side * 0.55) * 118.0
			var back := Vector2.from_angle(-PI * 0.5 + side * 0.55 - side * 0.12)
			draw_line(tip, center + back * 104.0, cue, 4.0, true)
			draw_line(tip, center + back * 132.0, cue, 4.0, true)


func draw_track(stage: Rect2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.08)
	box.set_corner_radius_all(8)
	draw_style_box(box, stage)


func draw_blob(at: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(40):
		var angle := TAU * index / 40.0
		var r := radius * (1.0 + sin(angle * 3.0 + elapsed * 2.0) * 0.06)
		points.append(at + Vector2(cos(angle) * r, sin(angle) * r * 0.9 - radius * 0.9))
	draw_colored_polygon(points, color)
	var eye_y := at.y - radius * 1.05
	for side: float in [-1.0, 1.0]:
		draw_circle(Vector2(at.x + side * radius * 0.35, eye_y), radius * 0.2, Color.WHITE)
		draw_circle(Vector2(at.x + side * radius * 0.35 + 1.5, eye_y), radius * 0.11, Color("15101f"))
	draw_arc(Vector2(at.x, eye_y + radius * 0.2), radius * 0.28, 0.3, PI - 0.3, 12, Color("15101f"), 2.5, true)


## One phone outline. flip < 0 shows the back of the phone (screen facing down).
func draw_phone(at: Vector2, angle: float, flip := 1.0) -> void:
	draw_set_transform(at, angle, Vector2(maxf(absf(flip), 0.06), 1.0))
	var body := StyleBoxFlat.new()
	body.bg_color = Color("1d1830") if flip >= 0.0 else Color("3a3352")
	body.border_color = accent
	body.set_border_width_all(5)
	body.set_corner_radius_all(18)
	body.anti_aliasing = true
	draw_style_box(body, Rect2(Vector2(-46, -84), Vector2(92, 168)))
	if flip >= 0.0:
		draw_rect(Rect2(Vector2(-34, -66), Vector2(68, 124)), Color(accent, 0.18))
		draw_circle(Vector2(0, -8), 15.0, accent)
	else:
		draw_circle(Vector2(-22, -60), 9.0, Color("15101f"))
		draw_circle(Vector2(-22, -60), 5.0, Color("3a3352"))
	draw_set_transform(Vector2.ZERO)


## Sticker pill naming what the phone is doing right now (same as the ready tags).
func caption(at: Vector2, value: String, fill: Color) -> void:
	Art.pill(self, at, value, 16, fill)


func draw_extra() -> void:
	var center := size * Vector2(0.5, 0.40)
	var stage := Rect2(Vector2(size.x * 0.08, size.y * 0.80), Vector2(size.x * 0.84, 16))
	var floor_y := stage.position.y - 2
	var label_at := Vector2(size.x * 0.5, size.y * 0.95)
	match mode:
		"freeze":
			# 2 s of wiggling, then 1.2 s frozen solid.
			var t := fmod(elapsed, 3.2)
			var dancing := t < 2.0
			var wiggle := sin(elapsed * 18.0) * 0.28 if dancing else 0.0
			draw_track(stage)
			draw_blob(Vector2(center.x, floor_y) - Vector2(0, absf(wiggle) * 30.0), 26.0, slime if dancing else Color("cfe9ff"))
			draw_phone(center + Vector2(wiggle * 30.0, 0), wiggle)
			if not dancing:
				Art.polygon(self, Art.star(center + Vector2(70, -70), 20, elapsed), Color("eaf6ff"), 3.0, Vector2(2, 3))
			caption(label_at, "DANCE!" if dancing else "FREEZE!", Color("ffd84d") if dancing else Color("9fd8ff"))
		"peekaboo":
			# Screen up collects; the monster stirs, the phone flips face down to hide.
			var t := fmod(elapsed, 4.0)
			var flip := 1.0 if t < 1.6 else cos((t - 1.6) * PI / 0.5) if t < 2.1 else -1.0 if t < 3.5 else -cos((t - 3.5) * PI / 0.5)
			var awake := t >= 2.1 and t < 3.5
			var eye := Vector2(size.x * 0.84, size.y * 0.18)
			Art.polygon(self, Art.blob(eye, 30, elapsed), Color("3c2f6b"), 3.0, Vector2(2, 4))
			for side: float in [-1.0, 1.0]:
				if awake:
					draw_circle(eye + Vector2(side * 11, -2), 7.0, Color("ffd84d"))
					draw_circle(eye + Vector2(side * 11, -1), 3.0, Color("15101f"))
				else:
					draw_line(eye + Vector2(side * 11 - 6, -2), eye + Vector2(side * 11 + 6, -2), Color("ffd84d"), 3.0, true)
			if t >= 1.4 and t < 2.1:
				Art.pill(self, eye + Vector2(0, -46), "!", 18, Color("ff5c8a"))
			draw_phone(center, 0.0, flip)
			caption(label_at, "HIDE!" if flip < 0.0 else "COLLECT", Color("b29aee") if flip < 0.0 else Color("ffd84d"))
		"hot":
			# Bursts of hard shaking send the bomb across.
			var t := fmod(elapsed, 2.4)
			var shaking := t < 0.6
			var jolt := sin(elapsed * 40.0) * 16.0 if shaking else 0.0
			var left := Vector2(stage.position.x + 40, floor_y)
			var right := Vector2(stage.end.x - 40, floor_y)
			draw_blob(left, 24.0, slime)
			draw_blob(right, 24.0, Color("ffb84d"))
			var travel := clampf((t - 0.6) / 0.6, 0.0, 1.0)
			var bomb := left.lerp(right, travel) + Vector2(0, -70 - sin(travel * PI) * 90.0)
			draw_line(bomb + Vector2(8, -18), bomb + Vector2(16, -30), Color("15101f"), 3.0, true)
			Art.circle(self, bomb, 17, Color("e8443a"), 3.0)
			Art.polygon(self, Art.star(bomb + Vector2(17, -32), 7, elapsed * 5.0), Color("ffd84d"), 1.5, Vector2(1, 2))
			draw_phone(center + Vector2(jolt, 0), 0.0)
			caption(label_at, "SHAKE TO PASS!", Color("ff6b5c"))
		"slalom":
			# The phone sits up top; the slope below it shows the result (the
			# gates scroll inside slope_window, so they never pop in or out).
			var weave := sin(slope_distance() * TAU / 300.0)
			Art.rect(self, slope_rect(), Color("eaf4ff"), 18, 4, 2, Vector2(3, 5))
			draw_phone(Vector2(center.x, size.y * 0.27), weave * 0.32)
			caption(label_at, "STEER THROUGH GATES", Color("7fe3d0"))
		"crank":
			# The phone turns like a crank handle and the balloon swells.
			var grow := fmod(elapsed, 3.0) / 3.0
			var balloon := Vector2(size.x * 0.84, size.y * 0.32)
			var radius := 14.0 + grow * 34.0
			draw_line(balloon + Vector2(0, radius), balloon + Vector2(0, radius + 60), Color(1, 1, 1, 0.7), 2.0, true)
			Art.circle(self, balloon, radius, Color("ff5c8a"), 3.0)
			draw_phone(center, elapsed * 3.0)
			draw_arc(center, 112.0, elapsed * 3.0, elapsed * 3.0 + 1.6, 24, Color(1, 1, 1, 0.6), 4.0, true)
			caption(label_at, "TWIST TO PUMP", Color("ff8fc8"))
		"beat":
			# A quick pump on every beat; notes slide into the ring.
			var beat := 0.6
			var phase := fmod(elapsed, beat) / beat
			var pump := -18.0 * maxf(0.0, 1.0 - phase * 5.0)
			var ring := Vector2(stage.position.x + 50, floor_y - 20)
			for note in range(4):
				var nx := ring.x + (note - phase) * 90.0
				if nx >= ring.x - 4:
					Art.circle(self, Vector2(nx, ring.y), 10.0, Color("ffd84d"), 2.5, false)
			draw_arc(ring, 24.0, 0, TAU, 32, Color("15101f"), 9.0, true)
			draw_arc(ring, 24.0, 0, TAU, 32, Color.WHITE, 5.0, true)
			draw_phone(center + Vector2(0, pump), 0.0)
			caption(label_at, "SHAKE ON THE BEAT", Color("ffd84d"))
		"toss":
			# Tilt slides the aim marker onto the bullseye, a flick throws, and the
			# slime lands right on the marker. The phone sits above the arc.
			var t := fmod(elapsed, 3.4)
			var start := Vector2(stage.position.x + 26, floor_y)
			var target := Vector2(stage.end.x - 34, floor_y)
			var aim_t := clampf(t / 1.6, 0.0, 1.0)
			var eased := aim_t * aim_t * (3.0 - 2.0 * aim_t)
			var marker := Vector2(lerpf(start.x + 70.0, target.x, eased), floor_y)
			var tilt := lerpf(-0.35, 0.12, eased)
			if t >= 1.6 and t < 1.75:
				tilt = 0.12 + (t - 1.6) * 3.0
			var peak := size.y * 0.2
			Art.polygon(self, Art.ellipse(target, 30, 9), Color("ff5c8a"), 3.0, Vector2(2, 3))
			draw_colored_polygon(Art.ellipse(target, 14, 4), Color.WHITE)
			var arc := PackedVector2Array()
			for i in range(21):
				var f := i / 20.0
				arc.append(start.lerp(marker, f) - Vector2(0, sin(f * PI) * peak))
			if t < 1.75:
				for dot in range(2, 20, 2):
					draw_circle(arc[dot], 4.0, Color("15101f"))
					draw_circle(arc[dot], 2.8, Color.WHITE)
			draw_line(marker, marker + Vector2(0, -30), Color("15101f"), 3.0, true)
			Art.polygon(self, PackedVector2Array([marker + Vector2(0, -40), marker + Vector2(20, -33), marker + Vector2(0, -26)]), slime, 2.0, Vector2(1, 2))
			var flight := clampf((t - 1.75) / 0.8, 0.0, 1.0)
			var slime_at := arc[mini(20, floori(flight * 20.0))] if t >= 1.75 else start
			draw_blob(slime_at, 16.0, slime)
			draw_phone(Vector2(center.x, size.y * 0.25), tilt)
			var word := "TILT TO AIM" if t < 1.6 else "FLICK!" if t < 2.55 else "BULLSEYE!"
			caption(label_at, word, Color("8cf28a") if t >= 2.55 else Color("ffd84d") if t >= 1.6 else Color.WHITE)
