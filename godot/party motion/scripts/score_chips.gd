# Live leaderboard pills along the bottom of the play field. Entries are
# sorted by score; each chip slides to its new place and bumps when it scores.
extends Control

const StickerStyle := preload("res://party motion/scripts/sticker_style.gd")
const INK := Color("15101f")

var entries: Dictionary = {}
var display_font := SystemFont.new()
var body_font := SystemFont.new()
var sticker := StickerStyle.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	display_font.font_names = PackedStringArray(["Luckiest Guy", "Arial Black", "Arial"])
	display_font.font_weight = 900
	body_font.font_names = PackedStringArray(["Arial"])
	body_font.font_weight = 700
	sticker.radius = 22
	sticker.border_width = 4
	sticker.outline_width = 2
	sticker.shadow_offset = Vector2(3, 4)


## players: id -> {name, color, score, connected}
func update_entries(players: Dictionary, score_suffix := "") -> void:
	for id in entries.keys():
		if not players.has(id):
			entries.erase(id)
	var ids := players.keys()
	ids.sort_custom(func(a, b): return players[a]["score"] > players[b]["score"])
	var best := float(players[ids[0]]["score"]) if not ids.is_empty() else 0.0
	var leaders := 0
	for id in ids:
		leaders += int(is_equal_approx(float(players[id]["score"]), best))
	for rank in range(ids.size()):
		var id: String = ids[rank]
		var player: Dictionary = players[id]
		if not entries.has(id):
			entries[id] = {"slot": float(rank), "bump": 0.0, "score": player["score"]}
		var entry: Dictionary = entries[id]
		if player["score"] != entry["score"]:
			entry["bump"] = 1.0
		entry.merge({
			"rank": rank, "name": player["name"], "color": player["color"], "score": player["score"],
			"connected": player["connected"], "lead": best > 0 and leaders == 1 and rank == 0,
			"suffix": score_suffix
		}, true)
	queue_redraw()


func _process(delta: float) -> void:
	for entry in entries.values():
		entry["slot"] = lerpf(entry["slot"], float(entry.get("rank", 0)), 1.0 - exp(-10.0 * delta))
		entry["bump"] = move_toward(entry["bump"], 0.0, delta * 3.0)
	queue_redraw()


func _draw() -> void:
	var count := entries.size()
	if count == 0:
		return
	var gap := 10.0
	var width := minf(210.0, (size.x - gap * (count - 1)) / count)
	var height := size.y
	var total := width * count + gap * (count - 1)
	var left := (size.x - total) * 0.5
	for entry in entries.values():
		var x: float = left + entry["slot"] * (width + gap)
		var lift: float = entry["bump"] * 8.0
		var rect := Rect2(x, -lift, width, height)
		var alpha := 1.0 if entry["connected"] else 0.45
		var color: Color = entry["color"]
		# Pastel sticker in the player's color; it flashes gold when they score.
		sticker.fill = Color(color.lerp(Color.WHITE, 0.5).lerp(Color("ffd84d"), entry["bump"] * 0.8), alpha)
		sticker.border = Color(1, 1, 1, alpha)
		draw_style_box(sticker, rect)
		var dot := Vector2(x + height * 0.5 + 2, rect.get_center().y)
		draw_circle(dot, height * 0.27 + 2, Color(INK, alpha))
		draw_circle(dot, height * 0.27, Color(color, alpha))
		if entry["lead"]:
			draw_crown(dot, 7.0, INK)
		var score_text := "%d%s" % [entry["score"], entry["suffix"]]
		var score_width := display_font.get_string_size(score_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(display_font, Vector2(rect.end.x - 12 - score_width, rect.get_center().y + 7), score_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(INK, alpha))
		var name_left := dot.x + height * 0.4
		var name_width := maxf(10.0, rect.end.x - 18 - score_width - name_left)
		draw_string(body_font, Vector2(name_left, rect.get_center().y + 6), fit_text(body_font, entry["name"], 15, name_width), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(INK, alpha))


static func fit_text(font: Font, text: String, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var cut := text
	while cut.length() > 1 and font.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		cut = cut.left(cut.length() - 1)
	return cut + "…"


func draw_crown(center: Vector2, radius: float, color: Color) -> void:
	var w := radius
	var h := radius * 0.8
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-w, h * 0.6), center + Vector2(-w, -h * 0.5), center + Vector2(-w * 0.45, 0),
		center + Vector2(0, -h * 0.9), center + Vector2(w * 0.45, 0), center + Vector2(w, -h * 0.5),
		center + Vector2(w, h * 0.6)
	]), color)
