# Paints the race track behind each lane's progress bar: a soft lane stripe,
# quarter markers and a checkered finish line.
@tool
extends Control

const StickerStyle := preload("res://party motion/scripts/sticker_style.gd")

@export var lane_color := Color("ff5c8a"):
	set(value):
		lane_color = value
		queue_redraw()
@export var leading := false:
	set(value):
		leading = value
		queue_redraw()


func _draw() -> void:
	var bar := $Progress as Control
	if bar == null:
		return
	var box := StickerStyle.new()
	box.fill = Color(0.08, 0.06, 0.16, 0.82)
	box.border = Color("ffd84d") if leading else Color.WHITE
	box.border_width = 4
	box.outline_width = 2
	box.radius = 18
	box.shadow_offset = Vector2(4, 5)
	draw_style_box(box, Rect2(Vector2(-10, -6), size + Vector2(20, 12)))
	var left := bar.position.x
	var right := bar.position.x + bar.size.x
	for quarter in [0.25, 0.5, 0.75]:
		var x: float = lerpf(left, right, quarter)
		draw_line(Vector2(x, 6), Vector2(x, size.y - 6), Color(1, 1, 1, 0.08), 2.0)
	var cell := size.y / 6.0
	for row in range(6):
		for column in range(2):
			var dark := (row + column) % 2 == 0
			draw_rect(Rect2(right + 4 + column * cell, row * cell, cell, cell), Color(1, 1, 1, 0.85) if dark else Color(0.08, 0.06, 0.14, 0.9))
