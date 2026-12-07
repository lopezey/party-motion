# A die-cut sticker StyleBox: colored face, thick white border, thin black
# outline and a soft offset shadow. Use it anywhere a StyleBox goes (panels,
# buttons, labels). Rotate the Control itself to slap the sticker on at an angle.
@tool
extends StyleBox

@export var fill := Color("ffd84d"):
	set(value):
		fill = value
		emit_changed()
@export var border := Color.WHITE:
	set(value):
		border = value
		emit_changed()
@export var outline := Color("15101f"):
	set(value):
		outline = value
		emit_changed()
@export_range(0, 24) var border_width := 7:
	set(value):
		border_width = value
		emit_changed()
@export_range(0, 12) var outline_width := 3:
	set(value):
		outline_width = value
		emit_changed()
@export_range(0, 60) var radius := 18:
	set(value):
		radius = value
		emit_changed()
@export var shadow_offset := Vector2(5, 7):
	set(value):
		shadow_offset = value
		emit_changed()
@export var shadow_color := Color(0, 0, 0, 0.28):
	set(value):
		shadow_color = value
		emit_changed()
## Extra inner padding on top of the border, for content.
@export var padding := Vector2(14, 8):
	set(value):
		padding = value
		_update_margins()


func _init() -> void:
	_update_margins()


func _update_margins() -> void:
	content_margin_left = border_width + outline_width + padding.x
	content_margin_right = border_width + outline_width + padding.x
	content_margin_top = border_width + outline_width + padding.y
	content_margin_bottom = border_width + outline_width + padding.y
	emit_changed()


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	paint(to_canvas_item, Rect2(rect.position + shadow_offset, rect.size), shadow_color, radius)
	paint(to_canvas_item, rect, outline, radius)
	var inner := rect.grow(-outline_width)
	paint(to_canvas_item, inner, border, radius - outline_width)
	paint(to_canvas_item, inner.grow(-border_width), fill, radius - outline_width - border_width)


static func paint(canvas_item: RID, rect: Rect2, color: Color, corner: int) -> void:
	if color.a <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(maxi(corner, 0))
	box.anti_aliasing = true
	box.draw(canvas_item, rect)
