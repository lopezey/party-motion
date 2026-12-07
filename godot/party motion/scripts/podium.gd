# Animated top-three podium. Blocks rise third, second, then first; the
# winners' avatars land on top and the first-place avatar wears the crown.
extends Control

signal revealed

const FaceScript := preload("res://party motion/scripts/face.gd")
const StickerStyle := preload("res://party motion/scripts/sticker_style.gd")
const ORDER := [1, 0, 2] # Draw columns as 2nd, 1st, 3rd.
const HEIGHTS := [0.50, 0.36, 0.26]
const MEDALS := [Color("ffd84d"), Color("cfd8e6"), Color("e59a5c")]

var entries: Array = []
var elapsed := 0.0
var announced := false
var faces: Array = []
var display_font := SystemFont.new()
var body_font := SystemFont.new()
var sticker := StickerStyle.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	display_font.font_names = PackedStringArray(["Luckiest Guy", "Arial Black", "Arial"])
	display_font.font_weight = 900
	body_font.font_names = PackedStringArray(["Arial"])
	body_font.font_weight = 700


## entries: up to three {name, color, value, place}. place is 1-based; ties share it.
func present(top: Array) -> void:
	entries = top.slice(0, 3)
	elapsed = 0.0
	announced = false
	for face in faces:
		face.queue_free()
	faces.clear()
	for index in range(entries.size()):
		var face = Control.new()
		face.set_script(FaceScript)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.size = Vector2(92, 84)
		face.color = entries[index]["color"]
		face.face_variant = index * 3 % 8
		face.crown = entries[index]["place"] == 1
		face.visible = false
		add_child(face)
		faces.append(face)
	queue_redraw()


func column_rect(slot: int, rise: float) -> Rect2:
	var width := minf(170.0, size.x / 3.4)
	var gap := 14.0
	var total := width * 3 + gap * 2
	var x := (size.x - total) * 0.5 + ORDER.find(slot) * (width + gap)
	var height: float = size.y * float(HEIGHTS[mini(slot, 2)]) * rise
	return Rect2(x, size.y - height, width, height)


func rise_for(slot: int) -> float:
	var start: float = [0.5, 0.25, 0.0][slot]
	var t := clampf((elapsed - start) / 0.45, 0.0, 1.0)
	return 1.0 + 2.70158 * pow(t - 1.0, 3.0) + 1.70158 * pow(t - 1.0, 2.0) if t > 0.0 else 0.0


func _process(delta: float) -> void:
	if entries.is_empty():
		return
	elapsed += delta
	for slot in range(entries.size()):
		var rise := rise_for(slot)
		var rect := column_rect(slot, maxf(rise, 0.001))
		var face = faces[slot]
		var land := clampf((elapsed - float([0.5, 0.25, 0.0][slot]) - 0.3) / 0.35, 0.0, 1.0)
		face.visible = land > 0.0
		var drop := (1.0 - land) * -140.0
		face.position = Vector2(rect.get_center().x - face.size.x * 0.5, rect.position.y - face.size.y + 6 + drop)
		if land >= 1.0 and not face.has_meta("landed"):
			face.set_meta("landed", true)
			face.squash(0.32)
		if land >= 1.0:
			face.hop = absf(sin(elapsed * (5.0 if entries[slot]["place"] == 1 else 2.5))) * (10.0 if entries[slot]["place"] == 1 else 3.0)
	if not announced and elapsed > 1.25:
		announced = true
		revealed.emit()
	queue_redraw()


func _draw() -> void:
	for slot in range(entries.size()):
		var entry: Dictionary = entries[slot]
		var rise := rise_for(slot)
		if rise <= 0.0:
			continue
		var rect := column_rect(slot, rise)
		var color: Color = entry["color"]
		# Each block is a sticker in the player's color; it runs off the bottom edge.
		sticker.fill = color
		sticker.radius = 20
		sticker.border_width = 8
		sticker.shadow_offset = Vector2(7, 0)
		draw_style_box(sticker, Rect2(rect.position, rect.size + Vector2(0, 40)))
		var place: int = entry["place"]
		var medal: Color = MEDALS[clampi(place - 1, 0, 2)]
		var label := str(place)
		var label_size := 56 if place == 1 else 44
		var width := display_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
		var top := rect.position.y + label_size + 6
		if rect.size.y > label_size + 10:
			draw_string_outline(display_font, Vector2(rect.get_center().x - width * 0.5, top), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, 12, Color("15101f"))
			draw_string(display_font, Vector2(rect.get_center().x - width * 0.5, top), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color.WHITE if place == 1 else medal.lightened(0.35))
		var value: String = entry["value"]
		var value_width := body_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		if rect.size.y > label_size + 40:
			draw_string(body_font, Vector2(rect.get_center().x - value_width * 0.5, top + 26), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("15101f"))
		# Name tag above the avatar once it lands.
		if faces[slot].visible:
			var label_name := fit(entry["name"], rect.size.x + 20)
			var name_width := body_font.get_string_size(label_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			var name_y: float = rect.position.y - faces[slot].size.y - 18 - (14 if place == 1 else 0)
			draw_string_outline(body_font, Vector2(rect.get_center().x - name_width * 0.5, name_y), label_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0.04, 0.03, 0.1, 0.9))
			draw_string(body_font, Vector2(rect.get_center().x - name_width * 0.5, name_y), label_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


func fit(text: String, width: float) -> String:
	if body_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x <= width:
		return text
	var cut := text
	while cut.length() > 1 and body_font.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x > width:
		cut = cut.left(cut.length() - 1)
	return cut + "…"


## The center of the winner's column, for aiming confetti.
func winner_point() -> Vector2:
	return global_position + column_rect(0, 1.0).get_center() if not entries.is_empty() else global_position + size * 0.5
