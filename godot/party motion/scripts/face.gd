# Draws each player's wobbly slime avatar: outline, shine, eyes that look where
# it is going, blinks, a chomp mouth, squash-and-stretch and an optional crown.
@tool
extends Control

# Redraw when the player's color or the chosen shape changes.
@export var color := Color("344341"):
	set(value):
		color = value
		queue_redraw()
@export_range(0, 7) var face_variant := 0:
	set(value):
		face_variant = value
		queue_redraw()
@export var crown := false:
	set(value):
		crown = value
		queue_redraw()
@export var shadow := true
@export var sleepy := false:
	set(value):
		sleepy = value
		queue_redraw()

## -1..1 on each axis; pupils follow it.
var look := Vector2.ZERO
## Squash-and-stretch scale; eases back to (1, 1) on its own.
var stretch := Vector2.ONE
## 0..1 mouth opening; closes on its own.
var chomp := 0.0
var elapsed := 0.0
var hop := 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	elapsed += delta
	chomp = move_toward(chomp, 0.0, delta * 3.5)
	stretch = stretch.lerp(Vector2.ONE, 1.0 - exp(-9.0 * delta))
	queue_redraw()


func squash(amount := 0.3) -> void:
	stretch = Vector2(1.0 + amount, 1.0 - amount)


func pop(amount := 0.25) -> void:
	stretch = Vector2(1.0 - amount, 1.0 + amount)


func _draw() -> void:
	var ink := Color("15101f")
	var s := minf(size.x, size.y)
	var k := s / 60.0
	var center := size * 0.5
	var feet := center + Vector2(0, s * 0.40)
	var wobble := sin(elapsed * 1.7 + face_variant) * 0.025
	if shadow:
		draw_set_transform(feet + Vector2(0, 2 * k), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, s * 0.36 * stretch.x, Color(0, 0, 0, 0.28))
	# Squash around the feet so the avatar stays planted on the ground.
	draw_set_transform(feet + Vector2(0, -hop), 0.0, stretch)
	var points := PackedVector2Array()
	for index in range(72):
		var angle := TAU * index / 72.0
		var radius := 1.0 + sin(angle * (3 + face_variant % 3) + face_variant + elapsed * 0.6) * 0.09
		points.append(Vector2(cos(angle) * (0.40 + wobble), sin(angle) * (0.40 - wobble)) * s * radius + Vector2(0, -0.40 * s))
	var body := color
	if sleepy:
		body = color.darkened(0.35).lerp(Color("4a4f5c"), 0.5)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_colored_polygon(points, body)
	draw_polyline(outline, body.darkened(0.45), 2.6 * k, true)
	# Shine.
	draw_circle(Vector2(-12 * k, -s * 0.64), 4.8 * k, Color(1, 1, 1, 0.36))
	draw_circle(Vector2(-6 * k, -s * 0.70), 2.0 * k, Color(1, 1, 1, 0.3))
	var face_y := -s * 0.44
	# Cheeks.
	draw_circle(Vector2(-17 * k, face_y + 8 * k), 4.2 * k, Color(1.0, 0.45, 0.55, 0.32))
	draw_circle(Vector2(17 * k, face_y + 8 * k), 4.2 * k, Color(1.0, 0.45, 0.55, 0.32))
	# Eyes with blinking and look-at pupils.
	var blink_cycle := fmod(elapsed + face_variant * 0.73, 3.6)
	var blinking := blink_cycle < 0.11 or sleepy
	for side: float in [-1.0, 1.0]:
		var eye := Vector2(side * 10.5 * k, face_y - 4 * k)
		if blinking:
			draw_line(eye - Vector2(4.5 * k, 0), eye + Vector2(4.5 * k, 0), ink, 2.4 * k, true)
		else:
			draw_circle(eye, 6.2 * k, Color.WHITE)
			var pupil := eye + look.limit_length(1.0) * 2.6 * k
			draw_circle(pupil, 3.5 * k, ink)
			draw_circle(pupil + Vector2(-1.1, -1.2) * k, 1.1 * k, Color.WHITE)
	# Mouth: open "O" while chomping, otherwise a smile.
	var mouth := Vector2(0, face_y + 7 * k)
	if chomp > 0.05:
		draw_set_transform(feet + Vector2(0, -hop) + mouth * stretch, 0.0, Vector2(stretch.x, stretch.y * (0.4 + chomp)))
		draw_circle(Vector2.ZERO, 6.5 * k, ink)
		draw_circle(Vector2(0, 2.5 * k), 3.2 * k, Color("ff6f8e"))
		draw_set_transform(feet + Vector2(0, -hop), 0.0, stretch)
	elif sleepy:
		draw_line(mouth + Vector2(-4 * k, 1 * k), mouth + Vector2(4 * k, 1 * k), ink, 2.2 * k, true)
	else:
		draw_arc(mouth + Vector2(0, -3 * k), 7 * k, 0.25, PI - 0.25, 16, ink, 2.6 * k, true)
	if crown:
		var top := Vector2(0, -s * 0.86 - 4 * k)
		var bob := sin(elapsed * 4.0) * 1.5 * k
		var w := 13.0 * k
		var h := 11.0 * k
		var crown_points := PackedVector2Array([
			top + Vector2(-w, h + bob), top + Vector2(-w, bob), top + Vector2(-w * 0.5, h * 0.5 + bob),
			top + Vector2(0, -h * 0.25 + bob), top + Vector2(w * 0.5, h * 0.5 + bob), top + Vector2(w, bob),
			top + Vector2(w, h + bob)
		])
		draw_colored_polygon(crown_points, Color("ffd84d"))
		var crown_outline := crown_points.duplicate()
		crown_outline.append(crown_points[0])
		draw_polyline(crown_outline, Color("b8860b"), 1.6 * k, true)
		draw_circle(top + Vector2(0, h * 0.62 + bob), 2.2 * k, Color("ff5c8a"))
	draw_set_transform(Vector2.ZERO)
