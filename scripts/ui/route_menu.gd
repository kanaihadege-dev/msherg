class_name RouteMenu
extends Control

## Full-screen route picker, ported from RouteSelectionMenu.cs.
## Arabic strings are stored as plain text: Godot's text server applies bidi/RTL
## shaping automatically, so no manual RLO/PDF (U+202B/U+202C) wrapping is needed.
## On wide screens the column occupies the right 46%; on narrow screens it stacks
## below the 3D preview (the preview camera/viewport is set up by the scene).

@export var desert_scene: String = "res://scenes/Drive_Main.tscn"
@export var city_scene: String = "res://scenes/CityDrive.tscn"

const SAND := Color(0.86, 0.62, 0.30, 1.0)
const TEAL := Color(0.28, 0.76, 0.79, 1.0)
const WHITE := Color(0.94, 0.96, 0.98, 1.0)
const MUTED := Color(0.66, 0.72, 0.78, 1.0)

var _column: VBoxContainer = null
var _city_button_label: Label = null
var _desert_button_label: Label = null
var _transitioning: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_menu()
	_resized()
	resized.connect(_resized)


func _build_background() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.025, 0.045, 0.072, 1.0)) # top
	gradient.set_color(1, Color(0.085, 0.120, 0.155, 1.0)) # bottom
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	var background := TextureRect.new()
	background.name = "Background"
	background.texture = texture
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# Quiet corner accents, like the original IMGUI version.
	var top_accent := ColorRect.new()
	top_accent.color = Color(0.30, 0.73, 0.77, 0.78)
	top_accent.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_accent.offset_bottom = 5.0
	top_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_accent)
	var bottom_accent := ColorRect.new()
	bottom_accent.color = Color(0.86, 0.62, 0.30, 0.50)
	bottom_accent.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_accent.offset_top = -4.0
	bottom_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_accent)


func _build_menu() -> void:
	_column = VBoxContainer.new()
	_column.name = "RouteColumn"
	_column.add_theme_constant_override("separation", 22)
	add_child(_column)

	_column.add_child(_make_label("DRIVE  /  MAURITANIA", 15, Color(0.58, 0.78, 0.80, 1.0), HORIZONTAL_ALIGNMENT_CENTER, false))
	_column.add_child(_make_label("اختر طريق رحلتك", 46, WHITE, HORIZONTAL_ALIGNMENT_CENTER, true))
	_column.add_child(_make_label("اختر العالم الذي تريد أن تقود فيه", 20, MUTED, HORIZONTAL_ALIGNMENT_CENTER, true))

	_desert_button_label = _add_card(
		"01     CURRENT ROUTE  /  DESERT", SAND,
		"الطريق البدوي", "NOMADIC  /  THE CURRENT WORLD",
		"تابع القيادة في الطريق الصحراوي والمشهد الحالي كما هو.",
		desert_scene
	)
	_city_button_label = _add_card(
		"02     NEW ROUTE  /  CITY", TEAL,
		"الأسلوب الحضري", "URBAN  /  A NEW CITY",
		"ابدأ على قدميك في الشارع الحضري، ثموجه إلى سيارتك.",
		city_scene
	)

	_column.add_child(_make_label("اختر الطريق وابدأ رحلتك داخل عالمه", 14, Color(0.60, 0.67, 0.73, 1.0), HORIZONTAL_ALIGNMENT_CENTER, true))


static func _make_label(text: String, size: int, color: Color, align: HorizontalAlignment, arabic: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if arabic:
		# Ask the text server to shape this label as Arabic (RTL + joining) when
		# the property exists; otherwise bidi detection still handles the text.
		if "language" in label:
			label.set("language", "ar")
	return label


func _add_card(
	eyebrow: String, accent: Color, arabic_title: String, english_title: String,
	description: String, destination: String
) -> Label:
	var card := Button.new()
	card.custom_minimum_size = Vector2(360.0, 210.0)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_NONE

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.085, 0.12, 0.96)
	normal.corner_radius_top_left = 28
	normal.corner_radius_top_right = 28
	normal.corner_radius_bottom_left = 28
	normal.corner_radius_bottom_right = 28
	normal.content_margin_left = 24.0
	normal.content_margin_right = 24.0
	normal.content_margin_top = 20.0
	normal.content_margin_bottom = 20.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.075, 0.115, 0.15, 0.99)
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)

	# Inner layout (ignores mouse so the whole card stays clickable).
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 2)
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(inner)

	var kicker := _make_label(eyebrow, 13, Color(accent.r, accent.g, accent.b, 0.95), HORIZONTAL_ALIGNMENT_LEFT, false)
	inner.add_child(kicker)
	inner.add_child(_make_label(arabic_title, 34, WHITE, HORIZONTAL_ALIGNMENT_CENTER, true))
	inner.add_child(_make_label(english_title, 13, Color(0.72, 0.77, 0.81, 1.0), HORIZONTAL_ALIGNMENT_CENTER, false))
	inner.add_child(_make_label(description, 17, MUTED, HORIZONTAL_ALIGNMENT_CENTER, true))

	var go_label := _make_label("ابدأ القيادة", 18, WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
	go_label.size_flags_vertical = Control.SIZE_SHRINK_END
	inner.add_child(go_label)

	# Small accent rail on the right edge, as in the original card.
	var rail := ColorRect.new()
	rail.color = Color(accent.r, accent.g, accent.b, 0.62)
	rail.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	rail.offset_left = -4.0
	rail.offset_top = 20.0
	rail.offset_bottom = -20.0
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(rail)

	card.pressed.connect(_begin_route.bind(destination, go_label))
	_column.add_child(card)
	return go_label


func _resized() -> void:
	if _column == null:
		return
	var stacked := size.x < 820.0
	_column.anchor_left = 0.0 if stacked else 0.54
	_column.anchor_right = 1.0
	_column.anchor_top = 0.0
	_column.anchor_bottom = 1.0
	_column.offset_left = 16.0
	_column.offset_right = -16.0
	_column.offset_top = size.y * 0.57 + 16.0 if stacked else 40.0
	_column.offset_bottom = -24.0


func _begin_route(destination: String, label: Label) -> void:
	if _transitioning:
		return
	_transitioning = true
	label.text = "جارٍ بدء الرحلة..."
	var error := get_tree().change_scene_to_file(destination)
	if error != OK:
		_transitioning = false
		label.text = "ابدأ القيادة"
		push_warning("RouteMenu: could not load %s (error %d)" % [destination, error])
