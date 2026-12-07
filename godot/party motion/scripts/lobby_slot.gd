# Draws one lobby slot as a sticker: a pastel card in the player's color with a
# white border and black outline. Open seats get a faint dashed outline. The
# lobby tilts each slot a little so the grid looks hand-placed.
@tool
extends VBoxContainer

const StickerStyle := preload("res://party motion/scripts/sticker_style.gd")

@export var accent := Color("b29aee"):
	set(value):
		accent = value
		queue_redraw()
@export var filled := false:
	set(value):
		filled = value
		queue_redraw()
@export var online := true:
	set(value):
		online = value
		queue_redraw()

var sticker := StickerStyle.new()


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	sticker.radius = 20
	sticker.border_width = 6
	sticker.shadow_offset = Vector2(4, 6)


func _draw() -> void:
	var rect := Rect2(Vector2(3, 3), size - Vector2(10, 12))
	if filled:
		sticker.fill = accent.lerp(Color.WHITE, 0.45) if online else Color("8d86a8")
		sticker.shadow_color = Color(0, 0, 0, 0.28 if online else 0.12)
		draw_style_box(sticker, rect)
		return
	# Dashed outline for an open seat.
	var dash := Color(1, 1, 1, 0.45)
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for side in range(4):
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % 4]
		var length := from.distance_to(to)
		var t := 12.0
		while t < length - 12.0:
			draw_line(from.lerp(to, t / length), from.lerp(to, minf(t + 8.0, length - 12.0) / length), dash, 3.0, true)
			t += 16.0
