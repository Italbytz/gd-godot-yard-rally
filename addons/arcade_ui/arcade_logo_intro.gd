class_name ArcadeLogoIntro
extends CanvasLayer

## Partikel-Logo-Intro für die Yard-Serie (Drop-in-Ersatz für ArcadeSplashOverlay).
##
## Ablauf (~3,5 s, jederzeit per Taste/Pad/Klick/Touch überspringbar):
## Beginnt komplett schwarz (die Engine-Boot-Splash sollte daher ohne Bild
## konfiguriert sein: application/boot_splash/show_image=false, bg_color schwarz).
##   1. Tausende Funken fliegen spiralförmig herein und setzen das komplette
##      res://assets/splash.png als Punktbild zusammen (Farben aus den Pixeln).
##   2. Downbeat: Lichtblitz, das scharfe Splash-Bild übernimmt.
##   3. Das Logo zerfällt wieder in Funken, die über dem Menü verwehen, während
##      der Hintergrund ausblendet und das Menü freigibt.
## Musik: Die bereits laufende Menümusik wird über einen temporären Low-Pass auf
## dem Master-Bus "aufgezogen" (dumpf -> voll zum Downbeat). Kein eigenes Audio-Asset.
##
## Rein 2D (MultiMeshInstance2D + canvas_item-Shader) -> läuft identisch mit
## Forward+, Mobile und Compatibility (Web). Im Headless-Modus entfernt sich das
## Intro sofort, damit Tests nicht blockieren.
##
## Alle Parameter sind eine reine Funktion der Intro-Zeit (state_at), Überspringen
## springt daher einfach an den Beginn des Outros.

signal revealing  ## Outro beginnt: Menü wird sichtbar (z. B. für Karten-Animation)
signal finished  ## Intro ist vollständig entfernt

const SHADER_CODE := """
shader_type canvas_item;

uniform float u_gather = 0.0;
uniform float u_scatter = 0.0;
uniform float u_alpha = 1.0;
uniform vec4 u_img_rect = vec4(0.0, 0.0, 1280.0, 720.0);
uniform vec2 u_screen = vec2(1280.0, 720.0);
uniform float u_dot = 6.0;
uniform vec4 u_accent : source_color = vec4(1.0, 0.78, 0.2, 1.0);

varying vec4 v_col;
varying float v_fly;

float h1(float n) {
	return fract(sin(n * 91.345 + 0.123) * 47453.5453);
}

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float seed = c.z;
	vec2 target = u_img_rect.xy + c.xy * u_img_rect.zw;
	vec2 center = u_screen * 0.5;

	float ang = h1(seed) * 6.2831853;
	float rad = length(u_screen) * (0.62 + 0.45 * h1(seed + 1.7));
	vec2 start = center + vec2(cos(ang), sin(ang)) * rad;

	float delay = c.x * 0.35 + h1(seed + 3.1) * 0.25;
	float m = clamp(u_gather * 1.6 - delay, 0.0, 1.0);
	float e = 1.0 - pow(1.0 - m, 3.0);

	float spin = (1.0 - e) * 2.4 * (h1(seed + 5.0) > 0.5 ? 1.0 : -1.0);
	vec2 off = start - target;
	off = vec2(cos(spin) * off.x - sin(spin) * off.y, sin(spin) * off.x + cos(spin) * off.y);
	vec2 p = target + off * (1.0 - e);

	float s = u_scatter;
	float se = s * s;
	vec2 dir = normalize(target - center + vec2(h1(seed + 7.0) - 0.5, h1(seed + 9.0) - 0.5) * 120.0 + vec2(0.001));
	p += dir * se * (220.0 + 620.0 * h1(seed + 11.0)) + vec2(0.0, -140.0 * se);

	float size = u_dot * (0.75 + 0.6 * c.w) * (1.0 + 1.4 * (1.0 - e)) * (1.0 - 0.45 * s);
	VERTEX = VERTEX * size + p;
	v_col = COLOR;
	v_fly = 1.0 - e;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.35, d);
	vec3 hot = mix(u_accent.rgb, vec3(1.0), 0.35);
	vec3 col = mix(v_col.rgb, hot, clamp(v_fly * 0.8 + u_scatter * 0.35, 0.0, 1.0));
	COLOR = vec4(col, a * u_alpha * v_col.a);
}
"""

var image_path: String = "res://assets/splash.png"
var bg_color: Color = Color(0.0431373, 0.054902, 0.117647, 1.0)
var start_color: Color = Color(0.0, 0.0, 0.0, 1.0)  ## nahtloser Anschluss an eine schwarze Boot-Splash
var accent: Color = Color(1.0, 0.78, 0.2)
var particle_count: int = 9000
var music_reveal: bool = true
var music_bus: StringName = &"Master"
var run_in_headless: bool = false  ## nur für Tests

var t_impact: float = 1.75
var t_outro: float = 2.75
var t_end: float = 3.45

var intro_time: float = 0.0
var auto_advance: bool = true

var _root: Control
var _bg: ColorRect
var _logo: TextureRect
var _flash: ColorRect
var _mmi: MultiMeshInstance2D
var _mat: ShaderMaterial
var _tex: Texture2D
var _lp: AudioEffectLowPassFilter
var _revealed: bool = false
var _closing: bool = false
var _img_size: Vector2 = Vector2(1280, 720)


func _init(splash_path: String = "res://assets/splash.png", hold_seconds: float = 1.0, fade_seconds: float = 0.35) -> void:
	name = "ArcadeLogoIntro"
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	image_path = splash_path
	t_outro = t_impact + maxf(0.3, hold_seconds)
	t_end = t_outro + maxf(0.5, fade_seconds * 2.0)


func _ready() -> void:
	if (DisplayServer.get_name() == "headless" and not run_in_headless) or not ResourceLoader.exists(image_path):
		call_deferred("_finish")
		return
	_tex = load(image_path) as Texture2D
	if _tex == null:
		call_deferred("_finish")
		return
	_build()
	if music_reveal and DisplayServer.get_name() != "headless":
		_attach_lowpass()
	apply(0.0)
	get_viewport().size_changed.connect(_layout)


# ------------------------------------------------------------------ timeline
## Reine Funktion der Intro-Zeit -> alle sichtbaren/hörbaren Parameter.
static func state_at(t: float, impact: float = 1.75, outro: float = 2.75, end: float = 3.45) -> Dictionary:
	var gather_start := 0.15
	var gather := clampf((t - gather_start) / (impact - gather_start), 0.0, 1.0)
	var logo := 0.0
	var parts := smoothstep(0.05, 0.6, t)  # aus komplettem Schwarz einblenden
	var scatter := 0.0
	var bg := 1.0
	var flash := 0.0
	if t >= impact:
		logo = clampf((t - impact) / 0.18, 0.0, 1.0)
		parts = 1.0 - clampf((t - impact) / 0.35, 0.0, 1.0)
		flash = 0.55 * exp(-(t - impact) * 9.0)
	if t >= outro:
		var o := clampf((t - outro) / maxf(end - outro, 0.01), 0.0, 1.0)
		gather = 1.0
		logo = 1.0 - clampf(o * 2.2, 0.0, 1.0)
		parts = pow(1.0 - o, 1.4)
		scatter = o
		bg = 1.0 - smoothstep(0.0, 0.85, o)
		flash = 0.0
	var k := pow(clampf(t / impact, 0.0, 1.0), 1.6)
	var cutoff := 260.0 * pow(20000.0 / 260.0, k)
	return {
		"gather": gather,
		"logo_alpha": logo,
		"particle_alpha": parts,
		"scatter": scatter,
		"bg_alpha": bg,
		"bg_tint": smoothstep(0.25, impact, t),
		"flash": flash,
		"cutoff_hz": cutoff,
		"zoom": 1.0 + 0.025 * clampf((t - impact) / maxf(outro - impact, 0.01), 0.0, 1.0),
		"done": t >= end,
	}


func apply(t: float) -> void:
	intro_time = t
	if _root == null:
		return
	var s := state_at(t, t_impact, t_outro, t_end)
	_mat.set_shader_parameter("u_gather", s["gather"])
	_mat.set_shader_parameter("u_scatter", s["scatter"])
	_mat.set_shader_parameter("u_alpha", s["particle_alpha"])
	_mmi.visible = float(s["particle_alpha"]) > 0.001
	_logo.modulate.a = s["logo_alpha"]
	_logo.scale = Vector2.ONE * float(s["zoom"])
	_bg.modulate.a = s["bg_alpha"]
	_bg.color = start_color.lerp(bg_color, float(s["bg_tint"]))
	_flash.modulate.a = s["flash"]
	if _lp:
		_lp.cutoff_hz = s["cutoff_hz"]
		if t >= t_impact + 0.12:
			_detach_lowpass()
	if t >= t_outro and not _revealed:
		_revealed = true
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		revealing.emit()
	if bool(s["done"]):
		_finish()


func _process(delta: float) -> void:
	if auto_advance and not _closing:
		apply(intro_time + delta)


func skip() -> void:
	if intro_time < t_outro:
		apply(t_outro)


func _input(event: InputEvent) -> void:
	if _closing or _revealed or _root == null:
		return
	if (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventJoypadButton and event.pressed) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed):
		get_viewport().set_input_as_handled()
		skip()


# ------------------------------------------------------------------ construction
func _build() -> void:
	_root = Control.new()
	_root.name = "IntroRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_bg = ColorRect.new()
	_bg.name = "Backdrop"
	_bg.color = start_color
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bg)

	_logo = TextureRect.new()
	_logo.name = "Logo"
	_logo.texture = _tex
	_logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_logo)

	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat.shader = sh
	_mat.set_shader_parameter("u_accent", accent)
	_mmi = MultiMeshInstance2D.new()
	_mmi.name = "Sparks"
	_mmi.material = _mat
	_mmi.multimesh = build_multimesh(_tex.get_image(), bg_color, particle_count)
	_root.add_child(_mmi)

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.color = Color(1.0, 0.97, 0.9)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flash.material = add_mat
	_root.add_child(_flash)
	_layout()


## Tastet das Splash-Bild ab: Position (0..1) + Farbe pro Funke. Pixel, die sich
## kaum vom Hintergrund unterscheiden, werden übersprungen.
## Liefert zusätzlich in meta "coverage" den Anteil verwendbarer Bildfläche.
static func build_multimesh(img: Image, background: Color, count: int, seed_value: int = 2026) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	if img == null or img.is_empty():
		mm.instance_count = 0
		return mm
	var work := img.duplicate() as Image
	if work.is_compressed():
		work.decompress()
	work.convert(Image.FORMAT_RGBA8)
	var aspect := float(work.get_width()) / maxf(1.0, float(work.get_height()))
	# 1. grobe Vorab-Abtastung -> Anteil "Logo-Fläche", damit das Raster fein genug
	#    für die gewünschte Partikelzahl gewählt werden kann
	var probe := work.duplicate() as Image
	probe.resize(64, maxi(8, int(64.0 / aspect)), Image.INTERPOLATE_BILINEAR)
	var hits := 0
	for y in range(probe.get_height()):
		for x in range(probe.get_width()):
			if _is_logo_pixel(probe.get_pixel(x, y), background):
				hits += 1
	var pre_cov := clampf(float(hits) / float(probe.get_width() * probe.get_height()), 0.02, 1.0)
	var gw := int(clampf(sqrt(float(count) * 1.4 / pre_cov * aspect), 16.0, 640.0))
	var gh := int(maxf(9.0, float(gw) / aspect))
	work.resize(gw, gh, Image.INTERPOLATE_BILINEAR)

	var cand: Array[Vector2i] = []
	for y in range(gh):
		for x in range(gw):
			if _is_logo_pixel(work.get_pixel(x, y), background):
				cand.append(Vector2i(x, y))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(cand.size() - 1, 0, -1):  # Fisher-Yates, deterministisch
		var j := rng.randi_range(0, i)
		var tmp := cand[i]
		cand[i] = cand[j]
		cand[j] = tmp
	var n := mini(count, cand.size())
	mm.instance_count = n
	# CPU-Kopie (der Dummy-Renderer im Headless-Modus speichert keine Instanzdaten)
	var targets := PackedVector2Array()
	var colors := PackedColorArray()
	for i in range(n):
		var px := cand[i]
		var c := work.get_pixel(px.x, px.y)
		var uv := Vector2((float(px.x) + rng.randf()) / float(gw), (float(px.y) + rng.randf()) / float(gh))
		mm.set_instance_transform_2d(i, Transform2D.IDENTITY)
		mm.set_instance_color(i, Color(c.r, c.g, c.b, 1.0))
		mm.set_instance_custom_data(i, Color(uv.x, uv.y, rng.randf(), rng.randf()))
		targets.append(uv)
		colors.append(Color(c.r, c.g, c.b, 1.0))
	mm.set_meta("coverage", float(cand.size()) / float(gw * gh))
	mm.set_meta("targets", targets)
	mm.set_meta("colors", colors)
	return mm


static func _is_logo_pixel(c: Color, background: Color) -> bool:
	var diff := absf(c.r - background.r) + absf(c.g - background.g) + absf(c.b - background.b)
	return c.a > 0.3 and diff > 0.12


func _layout() -> void:
	if _root == null or _mat == null:
		return
	var screen := get_viewport().get_visible_rect().size
	var tex_size := _tex.get_size()
	var sc := minf(screen.x / tex_size.x, screen.y / tex_size.y)
	var draw := tex_size * sc
	var origin := (screen - draw) * 0.5
	_mat.set_shader_parameter("u_screen", screen)
	_mat.set_shader_parameter("u_img_rect", Vector4(origin.x, origin.y, draw.x, draw.y))
	var coverage := float(_mmi.multimesh.get_meta("coverage", 1.0))
	var n := maxi(1, _mmi.multimesh.instance_count)
	_mat.set_shader_parameter("u_dot", sqrt(draw.x * draw.y * coverage / float(n)) * 1.45)
	_logo.pivot_offset = screen * 0.5


# ------------------------------------------------------------------ audio reveal
func _attach_lowpass() -> void:
	var bus := AudioServer.get_bus_index(music_bus)
	if bus < 0:
		return
	_lp = AudioEffectLowPassFilter.new()
	_lp.cutoff_hz = 260.0
	_lp.resonance = 0.7
	AudioServer.add_bus_effect(bus, _lp)


func _detach_lowpass() -> void:
	if _lp == null:
		return
	var bus := AudioServer.get_bus_index(music_bus)
	if bus >= 0:
		for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == _lp:
				AudioServer.remove_bus_effect(bus, i)
	_lp = null


func _finish() -> void:
	if _closing:
		return
	_closing = true
	_detach_lowpass()
	if not _revealed:
		_revealed = true
		revealing.emit()
	finished.emit()
	queue_free()


func _exit_tree() -> void:
	_detach_lowpass()
