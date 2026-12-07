# Bobbing, glowing snack that pops into existence. Three looks, same value.
@tool
extends Area2D

const LOOKS := [Color("b7ed72"), Color("ff7aa8"), Color("ffd84d")]

@export_range(0, 2) var look := 0:
	set(value):
		look = value
		queue_redraw()
var elapsed := 0.0
var spawn := 1.0


func _ready() -> void:
	if not Engine.is_editor_hint():
		spawn = 0.0
		elapsed = randf() * TAU


func snack_color() -> Color:
	return LOOKS[look]


func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		elapsed += delta
		spawn = minf(1.0, spawn + delta * 3.2)
	queue_redraw()


func _draw() -> void:
	# Overshooting pop-in, then a gentle bob.
	var t := spawn
	var grow := 1.0 + 2.70158 * pow(t - 1.0, 3.0) + 1.70158 * pow(t - 1.0, 2.0)
	var bob := sin(elapsed * 2.6) * 3.0
	var color := snack_color()
	draw_set_transform(Vector2(0, 18), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 13.0 * grow * (1.0 - bob * 0.03), Color(0, 0, 0, 0.22))
	draw_set_transform(Vector2(0, bob), 0.0, Vector2.ONE * grow)
	for layer in range(4):
		draw_circle(Vector2.ZERO, 30.0 - layer * 5.0, Color(color, 0.05))
	match look:
		0:
			var points := PackedVector2Array()
			var pulse := 1.0 + sin(elapsed * 3.0) * 0.08
			for index in range(12):
				var radius := (17.0 if index % 2 == 0 else 9.0) * pulse
				points.append(Vector2.from_angle(TAU * index / 12.0 + elapsed * 0.8) * radius)
			draw_colored_polygon(points, color)
			draw_circle(Vector2(-3, -3), 3.0, Color("f4ffcb"))
		1:
			draw_circle(Vector2(0, 2), 13.0, color)
			draw_circle(Vector2(-4, -2), 3.4, Color(1, 1, 1, 0.55))
			draw_line(Vector2(0, -10), Vector2(3, -18), Color("6ccf5a"), 3.0, true)
			draw_circle(Vector2(6, -16), 4.0, Color("8be070"))
		2:
			draw_arc(Vector2.ZERO, 10.0, 0, TAU, 28, color, 9.0, true)
			draw_arc(Vector2.ZERO, 10.0, PI * 1.05, PI * 1.95, 14, Color("ff7aa8"), 5.0, true)
			draw_circle(Vector2(-7, -6), 1.6, Color.WHITE)
			draw_circle(Vector2(5, -9), 1.6, Color("58d6ff"))
	draw_set_transform(Vector2.ZERO)
