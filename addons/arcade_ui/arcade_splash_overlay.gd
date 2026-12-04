class_name ArcadeSplashOverlay
extends CanvasLayer

## Nahtloses Boot-Splash-Fade-Out-Overlay für Arcade-Spiele.
## Zeigt res://assets/splash.png beim Szenenstart ruhig für ~1,0 s an,
## lässt sich per Taste/Button/Klick sofort überspringen und blendet weich aus.
## Im Headless-Modus wird das Overlay sofort entfernt, damit Tests nicht blockieren.

var _image_path: String = "res://assets/splash.png"
var _bg_color: Color = Color(0.0431373, 0.054902, 0.117647, 1.0)
var _hold_s: float = 1.0
var _fade_s: float = 0.35

var _root: Control
var _elapsed: float = 0.0
var _fading: bool = false


func _init(image_path: String = "res://assets/splash.png", hold_seconds: float = 1.0, fade_seconds: float = 0.35) -> void:
	name = "ArcadeSplashOverlay"
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_image_path = image_path
	_hold_s = maxf(0.0, hold_seconds)
	_fade_s = maxf(0.05, fade_seconds)


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or not ResourceLoader.exists(_image_path):
		queue_free()
		return

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = _bg_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)

	var tex := load(_image_path) as Texture2D
	if tex == null:
		queue_free()
		return

	var rect := TextureRect.new()
	rect.texture = tex
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_root.add_child(rect)


func _process(delta: float) -> void:
	if _fading or _root == null:
		return
	_elapsed += delta
	if _elapsed >= _hold_s:
		_start_fade()


func _input(event: InputEvent) -> void:
	if _fading or _root == null:
		return
	if (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventJoypadButton and event.pressed) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed):
		get_viewport().set_input_as_handled()
		_start_fade()


func _start_fade() -> void:
	if _fading:
		return
	_fading = true
	if _root:
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tw := create_tween()
		tw.tween_property(_root, "modulate:a", 0.0, _fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(queue_free)
	else:
		queue_free()
