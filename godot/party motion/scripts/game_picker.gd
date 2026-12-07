# Lobby overlay for choosing tonight's games. Each game is a labeled, illustrated
# sticker tile (recognition over recall); picked tiles are bright and numbered
# in play order, the rest are dark with an ADD tag. Shuffle picks four new ones.
extends Control

signal closed

const Art := preload("res://party motion/scripts/sticker_art.gd")
const Face := preload("res://party motion/scripts/face.gd")
const INK := Color("15101f")
const OFF_FILL := Color("2e2547")
## Slime color on each tile, chosen to stand out against the game's color.
const SLIMES := {
	"munch": Color("ff7aa8"), "sprint": Color("b7ed72"), "balance": Color("ffd84d"),
	"freeze": Color("ff7aa8"), "peekaboo": Color("b7ed72"), "hot": Color("ffd84d"),
	"slalom": Color("ff7aa8"), "crank": Color("59d6ff"), "beat": Color("b29aee"),
	"toss": Color("ff7aa8"),
}

@onready var session: Node = get_node("/root/PartySession")
var tiles: Dictionary = {}
var grid := GridContainer.new()
var time := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.04, 0.14, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", sticker(Color("231b3d"), 28, 8))
	card.position = Vector2(64, 40)
	card.size = Vector2(1152, 640)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	var tag := label("ROOM LINEUP", 15, Color.WHITE, 0)
	tag.add_theme_stylebox_override("normal", sticker(Color("ff5c8a"), 14, 4, Vector2(12, 2)))
	tag.position = Vector2(card.position.x + 40, card.position.y - 14)
	tag.rotation = deg_to_rad(-2.5)
	add_child(tag)
	var title := label("PICK TONIGHT'S GAMES", 46, Color("ffd84d"), 12)
	title.position = Vector2(card.position.x, card.position.y + 26)
	title.size = Vector2(card.size.x, 60)
	add_child(title)
	var hint := label("Tap a game to add or remove it. Games play in the numbered order.", 17, Color.WHITE, 6)
	hint.position = Vector2(card.position.x, card.position.y + 90)
	hint.size = Vector2(card.size.x, 28)
	add_child(hint)
	grid.columns = 5
	grid.position = Vector2(card.position.x + 46, card.position.y + 140)
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 24)
	add_child(grid)
	for game in session.CATALOG:
		var tile := make_tile(game)
		grid.add_child(tile)
		tiles[game["id"]] = tile
	var shuffle := button("SHUFFLE 4", Color.WHITE)
	shuffle.position = Vector2(card.position.x + card.size.x * 0.5 - 300, card.position.y + 548)
	shuffle.pressed.connect(func(): session.shuffle_picks(); refresh())
	add_child(shuffle)
	var done := button("DONE", Color("b7ed72"))
	done.position = Vector2(card.position.x + card.size.x * 0.5 + 20, card.position.y + 548)
	done.pressed.connect(func(): hide(); closed.emit())
	add_child(done)
	session.changed.connect(refresh)
	refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	time += delta
	for tile in tiles.values():
		tile.get_node("Art").queue_redraw()


func make_tile(game: Dictionary) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(192, 178)
	tile.focus_mode = Control.FOCUS_NONE
	tile.set_meta("id", game["id"])
	tile.pressed.connect(func(): session.toggle_pick(game["id"]); refresh())
	tile.mouse_entered.connect(func(): tile.pivot_offset = tile.size * 0.5; tile.scale = Vector2.ONE * 1.04)
	tile.mouse_exited.connect(func(): tile.scale = Vector2.ONE)
	var art := Control.new()
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.draw.connect(draw_props.bind(art, game))
	tile.add_child(art)
	var face: Control = Face.new()
	face.name = "Face"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.color = SLIMES[game["id"]]
	face.face_variant = session.CATALOG.find(game) % 8
	face.position = Vector2(40, 28)
	face.size = Vector2(64, 56)
	tile.add_child(face)
	var labels := Control.new()
	labels.name = "Labels"
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.set_anchors_preset(Control.PRESET_FULL_RECT)
	labels.draw.connect(draw_labels.bind(labels, game))
	tile.add_child(labels)
	return tile


## Props behind the slime: one picture of the motion each game uses.
func draw_props(art: Control, game: Dictionary) -> void:
	var id: String = game["id"]
	var at := Vector2(132, 64)
	var bob := sin(time * 3.0) * 3.0
	match id:
		"munch":
			Art.circle(art, at + Vector2(4, bob), 13, Color("ff5c8a"), 3.0)
			Art.circle(art, at + Vector2(-8, 26), 8, Color("ffd84d"), 3.0)
		"sprint":
			for line in range(3):
				var y := at.y - 14 + line * 14
				art.draw_line(Vector2(at.x - 8, y), Vector2(at.x + 28, y), Color(1, 1, 1, 0.9), 5.0, true)
			for puff in range(3):
				Art.circle(art, at + Vector2(-2 + puff * 14, 34 - puff * 3), 5.0 + puff * 1.5, Color(1, 1, 1, 0.9), 0.0, false)
		"balance":
			Art.rect(art, Rect2(Vector2(28, 92), Vector2(136, 12)), Color(1, 1, 1, 0.75), 6, 2, 2, Vector2(2, 3))
			Art.rect(art, Rect2(Vector2(54 + sin(time * 1.4) * 20, 86), Vector2(56, 24)), Color("8cf28a"), 10, 3, 2, Vector2(2, 3))
		"freeze":
			Art.polygon(art, Art.star(at + Vector2(6, -6), 20, time * 0.6), Color("eaf6ff"), 3.0, Vector2(2, 4))
		"peekaboo":
			Art.polygon(art, Art.blob(at + Vector2(6, 4), 24, time), Color("3c2f6b"), 3.0, Vector2(2, 4))
			for side: float in [-1.0, 1.0]:
				art.draw_circle(at + Vector2(6 + side * 9, 0), 5.5, Color("ffd84d"))
				art.draw_circle(at + Vector2(6 + side * 9, 1), 2.5, INK)
		"hot":
			Art.circle(art, at + Vector2(4, 6 + bob), 20, Color("e8443a"), 3.0)
			art.draw_line(at + Vector2(14, -12), at + Vector2(26, -28), INK, 4.0, true)
			Art.polygon(art, Art.star(at + Vector2(28, -30), 8 + sin(time * 20.0), time * 4.0), Color("ffd84d"), 2.0, Vector2(1, 2))
		"slalom":
			for side: float in [-1.0, 1.0]:
				var x := at.x + side * 20
				art.draw_line(Vector2(x, at.y + 30), Vector2(x, at.y - 22), INK, 4.0, true)
				Art.polygon(art, PackedVector2Array([Vector2(x, at.y - 24), Vector2(x - side * 18, at.y - 16), Vector2(x, at.y - 8)]), Color("ff5c8a") if side < 0.0 else Color("4d7cff"), 2.0, Vector2(1, 2))
		"crank":
			var radius := 18.0 + sin(time * 2.0) * 3.0
			art.draw_line(at + Vector2(4, radius), at + Vector2(-2, 46), Color.WHITE, 2.0, true)
			Art.circle(art, at + Vector2(4, -4), radius, Color("ff5c8a"), 3.0)
		"beat":
			for note in range(3):
				var pulse := 1.0 + maxf(0.0, sin(time * 6.0 - note)) * 0.25
				Art.circle(art, at + Vector2(-14 + note * 18, 12 - note * 12), 8 * pulse, INK, 2.5, false)
		"toss":
			var arc := PackedVector2Array()
			# Keep the arc and target inside the tile's white border.
			for step in range(12):
				var t := step / 11.0
				arc.append(Vector2(84 + t * 62, 76 - sin(t * PI) * 28))
			art.draw_polyline(arc, Color(1, 1, 1, 0.9), 3.0, true)
			Art.polygon(art, Art.ellipse(Vector2(150, 78), 14, 6), Color("ff5c8a"), 2.0, Vector2(1, 2))


func draw_labels(layer: Control, game: Dictionary) -> void:
	var on: bool = session.picked.has(game["id"])
	var ink := INK if on else Color(1, 1, 1, 0.75)
	var width := layer.size.x
	draw_center(layer, Vector2(width * 0.5, 132), game["title"], 19 if Art.text_width(game["title"], 19) < width - 20 else 16, ink)
	draw_center(layer, Vector2(width * 0.5, 156), game["motion"], 12, Color(ink, 0.7 if on else 0.55))
	var order: int = session.picked.find(game["id"])
	if order >= 0:
		Art.circle(layer, Vector2(24, 24), 15, Art.GOLD, 0.0, false)
		draw_center(layer, Vector2(24, 25), str(order + 1), 18, INK)
	else:
		Art.pill(layer, Vector2(width - 40, 24), "+ ADD", 12, Color.WHITE)


func draw_center(layer: Control, at: Vector2, value: String, size: int, color: Color) -> void:
	layer.draw_string(Art.font(), Vector2(at.x - Art.text_width(value, size) * 0.5, at.y + size * 0.36), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func refresh() -> void:
	for id in tiles:
		var tile: Button = tiles[id]
		var on: bool = session.picked.has(id)
		var fill: Color = session.game_info(id)["accent"] if on else OFF_FILL
		for state in ["normal", "hover", "pressed"]:
			tile.add_theme_stylebox_override(state, sticker(fill.lightened(0.08) if state == "hover" else fill, 20, 6))
		tile.get_node("Face").modulate = Color.WHITE if on else Color(1, 1, 1, 0.55)
		tile.get_node("Face").sleepy = not on
		tile.get_node("Art").modulate = Color.WHITE if on else Color(1, 1, 1, 0.45)
		tile.get_node("Art").queue_redraw()
		tile.get_node("Labels").queue_redraw()


func sticker(fill: Color, radius: int, border: int, padding := Vector2(14, 8)) -> StyleBox:
	var box: StyleBox = Art.StickerStyle.new()
	box.fill = fill
	box.radius = radius
	box.border_width = border
	box.outline_width = 3
	box.shadow_offset = Vector2(5, 7)
	box.padding = padding
	return box


func label(value: String, font_size: int, color: Color, outline := 10) -> Label:
	var node := Label.new()
	node.text = value
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", Art.font())
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_outline_color", INK)
	node.add_theme_constant_override("outline_size", outline)
	if outline > 0:
		node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.3))
		node.add_theme_constant_override("shadow_offset_x", 3)
		node.add_theme_constant_override("shadow_offset_y", 4)
	return node


func button(value: String, fill: Color) -> Button:
	var node := Button.new()
	node.text = value
	node.size = Vector2(280, 60)
	node.focus_mode = Control.FOCUS_NONE
	node.add_theme_font_override("font", Art.font())
	node.add_theme_font_size_override("font_size", 26)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		node.add_theme_color_override(key, INK)
	for state in ["normal", "hover", "pressed"]:
		node.add_theme_stylebox_override(state, sticker(fill.lightened(0.1) if state == "hover" else fill, 18, 6))
	return node
