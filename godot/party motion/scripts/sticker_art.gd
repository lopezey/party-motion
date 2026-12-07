# Drawing helpers that paint in the game's sticker style (colored face, white
# border, black outline, soft drop shadow) for art drawn in code: minigame
# stages, picker tiles, the lobby lineup and tutorial demos. Same look as
# sticker_style.gd, but for circles, polygons, pills and text.
@tool
extends RefCounted

const StickerStyle := preload("res://party motion/scripts/sticker_style.gd")
const INK := Color("15101f")
const SHADOW := Color(0, 0, 0, 0.28)
const GOOD := Color("8cf28a")
const BAD := Color("ff5c8a")
const GOLD := Color("ffd84d")
const SOFT := Color("e6e1f5")

static var _font: SystemFont


static func font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Luckiest Guy", "Arial Black", "Arial"])
		_font.font_weight = 900
		_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return _font


## Rounded sticker rectangle (same as the StyleBox used on panels).
static func rect(canvas: CanvasItem, area: Rect2, fill: Color, radius := 18, border := 5, outline := 2, shadow := Vector2(4, 6)) -> void:
	var box: StyleBox = StickerStyle.new()
	box.fill = fill
	box.radius = radius
	box.border_width = border
	box.outline_width = outline
	box.shadow_offset = shadow
	canvas.draw_style_box(box, area)


static func circle(canvas: CanvasItem, center: Vector2, radius: float, fill: Color, border := 4.0, shine := true) -> void:
	var outer := radius + border + 2.5
	canvas.draw_circle(center + Vector2(3, 5), outer, SHADOW)
	canvas.draw_circle(center, outer, INK)
	if border > 0.0:
		canvas.draw_circle(center, radius + border, Color.WHITE)
	canvas.draw_circle(center, radius, fill)
	if shine and radius > 8.0:
		canvas.draw_set_transform(center + Vector2(-radius * 0.38, -radius * 0.42), -0.5, Vector2(1.0, 0.6))
		canvas.draw_circle(Vector2.ZERO, radius * 0.24, Color(1, 1, 1, 0.5))
		canvas.draw_set_transform(Vector2.ZERO)


## Any closed shape (hills, blankets, flags) with a white border and outline.
static func polygon(canvas: CanvasItem, points: PackedVector2Array, fill: Color, border := 5.0, shadow := Vector2(4, 6)) -> void:
	if points.size() < 3:
		return
	var shifted := PackedVector2Array()
	for point in points:
		shifted.append(point + shadow)
	canvas.draw_colored_polygon(shifted, SHADOW)
	var loop := points.duplicate()
	loop.append(points[0])
	loop.append(points[1])
	canvas.draw_polyline(loop, INK, (border + 2.5) * 2.0, true)
	if border > 0.0:
		canvas.draw_polyline(loop, Color.WHITE, border * 2.0, true)
	canvas.draw_colored_polygon(points, fill)


static func ellipse(center: Vector2, radius_x: float, radius_y: float, steps := 48) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(steps):
		var angle := TAU * index / steps
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return points


## Wobbly slime outline, like the avatars.
static func blob(center: Vector2, radius: float, time: float, wobble := 0.05) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(40):
		var angle := TAU * index / 40.0
		var r := radius * (1.0 + sin(angle * 3.0 + time * 2.0) * wobble)
		points.append(center + Vector2(cos(angle) * r, sin(angle) * r * 0.92))
	return points


static func star(center: Vector2, radius: float, spin := 0.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(10):
		var r := radius if index % 2 == 0 else radius * 0.45
		points.append(center + Vector2.from_angle(spin - PI * 0.5 + TAU * index / 10.0) * r)
	return points


static func text_width(value: String, size: int) -> float:
	return font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Outlined display text centered on `at` (the look of the game's headings).
static func text(canvas: CanvasItem, at: Vector2, value: String, size: int, color: Color, outline := 8) -> void:
	var origin := at + Vector2(-text_width(value, size) * 0.5, size * 0.36)
	if outline > 0:
		canvas.draw_string_outline(font(), origin + Vector2(2, 3), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, SHADOW)
		canvas.draw_string_outline(font(), origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, INK)
	canvas.draw_string(font(), origin, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Small sticker pill with dark text, like the READY / WAITING tags.
static func pill(canvas: CanvasItem, center: Vector2, value: String, size: int, fill: Color, ink := INK) -> Rect2:
	var height := size + 14.0
	var width := text_width(value, size) + 26.0
	var area := Rect2(center - Vector2(width, height) * 0.5, Vector2(width, height))
	rect(canvas, area, fill, int(height * 0.5), 3, 2, Vector2(3, 4))
	canvas.draw_string(font(), Vector2(area.position.x + 13.0, center.y + size * 0.36), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
	return area


## Player label stack used by every new minigame: name, then a status pill.
static func nameplate(canvas: CanvasItem, at: Vector2, name: String, status: String, status_fill: Color, size := 15) -> void:
	text(canvas, at, name, size + 2, Color.WHITE, 6)
	if not status.is_empty():
		pill(canvas, at + Vector2(0, size + 15), status, size - 3, status_fill)
