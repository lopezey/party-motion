# Full-screen fluid backdrop shared by the lobby and every minigame. The look
# lives in shaders/fluid.gdshader; this node feeds it the screen's palette and
# can dim it during gameplay so the players stay readable.
@tool
extends Control

const FLUID := preload("res://party motion/shaders/fluid.gdshader")

@export var tint_a := Color("127a8a"):
	set(value):
		tint_a = value
		push_uniforms()
@export var tint_b := Color("23b5a6"):
	set(value):
		tint_b = value
		push_uniforms()
@export var tint_c := Color("8a6cf0"):
	set(value):
		tint_c = value
		push_uniforms()
@export var tint_d := Color("ff5c8a"):
	set(value):
		tint_d = value
		push_uniforms()
@export_range(0.0, 0.3) var speed := 0.05:
	set(value):
		speed = value
		push_uniforms()
@export_range(0.0, 1.0) var dim := 0.0:
	set(value):
		dim = value
		push_uniforms()

var fluid: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fluid = ShaderMaterial.new()
	fluid.shader = FLUID
	fluid.set_shader_parameter("seed", randf() * 8.0 if not Engine.is_editor_hint() else 3.0)
	material = fluid
	resized.connect(push_uniforms)
	push_uniforms()


func push_uniforms() -> void:
	if fluid == null:
		return
	fluid.set_shader_parameter("color_a", tint_a)
	fluid.set_shader_parameter("color_b", tint_b)
	fluid.set_shader_parameter("color_c", tint_c)
	fluid.set_shader_parameter("color_d", tint_d)
	fluid.set_shader_parameter("speed", speed)
	fluid.set_shader_parameter("dim", dim)
	fluid.set_shader_parameter("aspect_ratio", size.x / maxf(size.y, 1.0))
	queue_redraw()


## Ease the fluid darker (gameplay) or back to full color (menus).
func fade_dim(target: float, seconds := 0.6) -> void:
	if not is_inside_tree() or is_equal_approx(dim, target):
		dim = target
		return
	create_tween().tween_property(self, "dim", target, seconds).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
