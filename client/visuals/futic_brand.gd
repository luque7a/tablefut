class_name FuticBrand
extends RefCounted

## Official FUTIC brand palette, cached UI Theme, and architectural styling helpers
## sourced directly from `Futic — sistema de logo-project/` (Cores, Regras, Aplicacoes).
## Zero drop shadows, crisp 1-2px Bronze/Gold borders, high-contrast flat fills.

const BRAND_NAME: String = "FUTIC"
const TAGLINE: String = "Cada jogada é uma decisão."

# Exact palette tokens (Cores.dc.html)
const NIGHT_TURF: Color = Color(0.055, 0.165, 0.133, 1.0)         # #0E2A22
const NIGHT_TURF_CARD: Color = Color(0.075, 0.208, 0.169, 1.0)    # #13352B
const NIGHT_TURF_HOVER: Color = Color(0.106, 0.286, 0.231, 1.0)   # #1B493B
const NIGHT_TURF_PRESSED: Color = Color(0.043, 0.125, 0.102, 1.0) # #0B201A

const CHALK: Color = Color(0.949, 0.937, 0.902, 1.0)              # #F2EFE6
const PARCHMENT: Color = Color(0.902, 0.882, 0.827, 1.0)          # #E6E1D3

const GOLD: Color = Color(0.788, 0.643, 0.361, 1.0)               # #C9A45C
const GOLD_HOVER: Color = Color(0.847, 0.722, 0.447, 1.0)         # #D8B872
const GOLD_PRESSED: Color = Color(0.686, 0.541, 0.278, 1.0)       # #AF8A47

const BRONZE: Color = Color(0.596, 0.455, 0.227, 1.0)             # #98743A
const FIELD: Color = Color(0.184, 0.420, 0.322, 1.0)              # #2F6B52
const FIELD_HOVER: Color = Color(0.227, 0.494, 0.384, 1.0)        # #3A7E62
const ALERT: Color = Color(0.647, 0.275, 0.184, 1.0)              # #A5462F
const ALERT_HOVER: Color = Color(0.729, 0.337, 0.235, 1.0)        # #BA563C

static var _cached_theme: Theme = null


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var th: Theme = Theme.new()

	# Base PanelContainer (flat architectural, zero shadow)
	var panel_st: StyleBoxFlat = make_panel_style(NIGHT_TURF, BRONZE, 1, 3, 10, 8)
	th.set_stylebox("panel", "PanelContainer", panel_st)

	# Labels (Chalk on Night Turf)
	th.set_color("font_color", "Label", CHALK)
	th.set_color("font_shadow_color", "Label", Color(0.0, 0.0, 0.0, 0.0))

	# Buttons (Secondary dark-green + Bronze 1px border, compact padding to preserve HUD bounds)
	var btn_norm: StyleBoxFlat = make_panel_style(NIGHT_TURF_CARD, BRONZE, 1, 3, 8, 4)
	var btn_hover: StyleBoxFlat = make_panel_style(NIGHT_TURF_HOVER, GOLD, 1, 3, 8, 4)
	var btn_press: StyleBoxFlat = make_panel_style(NIGHT_TURF_PRESSED, GOLD, 1, 3, 8, 4)
	var btn_dis: StyleBoxFlat = make_panel_style(Color(NIGHT_TURF, 0.72), Color(BRONZE, 0.42), 1, 3, 8, 4)
	var btn_focus: StyleBoxEmpty = StyleBoxEmpty.new()

	for cls_name: String in ["Button", "OptionButton", "MenuButton"]:
		th.set_stylebox("normal", cls_name, btn_norm)
		th.set_stylebox("hover", cls_name, btn_hover)
		th.set_stylebox("pressed", cls_name, btn_press)
		th.set_stylebox("hover_pressed", cls_name, btn_press)
		th.set_stylebox("disabled", cls_name, btn_dis)
		th.set_stylebox("focus", cls_name, btn_focus)
		th.set_color("font_color", cls_name, CHALK)
		th.set_color("font_hover_color", cls_name, CHALK)
		th.set_color("font_pressed_color", cls_name, GOLD)
		th.set_color("font_focus_color", cls_name, CHALK)
		th.set_color("font_disabled_color", cls_name, Color(PARCHMENT, 0.45))

	# CheckBox
	th.set_color("font_color", "CheckBox", CHALK)
	th.set_color("font_hover_color", "CheckBox", GOLD)
	th.set_color("font_pressed_color", "CheckBox", GOLD)
	th.set_color("font_hover_pressed_color", "CheckBox", GOLD)
	th.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	th.set_stylebox("hover", "CheckBox", StyleBoxEmpty.new())
	th.set_stylebox("pressed", "CheckBox", StyleBoxEmpty.new())
	th.set_stylebox("hover_pressed", "CheckBox", StyleBoxEmpty.new())
	th.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())

	# LineEdit & SpinBox
	var le_norm: StyleBoxFlat = make_panel_style(NIGHT_TURF_PRESSED, BRONZE, 1, 2, 8, 4)
	var le_focus: StyleBoxFlat = make_panel_style(NIGHT_TURF_PRESSED, GOLD, 1, 2, 8, 4)
	th.set_stylebox("normal", "LineEdit", le_norm)
	th.set_stylebox("focus", "LineEdit", le_focus)
	th.set_stylebox("read_only", "LineEdit", btn_dis)
	th.set_color("font_color", "LineEdit", CHALK)
	th.set_color("font_placeholder_color", "LineEdit", Color(PARCHMENT, 0.48))
	th.set_color("caret_color", "LineEdit", GOLD)
	th.set_color("selection_color", "LineEdit", Color(GOLD, 0.35))

	# PopupMenu (OptionButton dropdowns)
	var pop_panel: StyleBoxFlat = make_panel_style(NIGHT_TURF, BRONZE, 1, 3, 4, 4)
	var pop_hover: StyleBoxFlat = make_panel_style(FIELD, GOLD, 1, 2, 6, 3)
	th.set_stylebox("panel", "PopupMenu", pop_panel)
	th.set_stylebox("hover", "PopupMenu", pop_hover)
	th.set_color("font_color", "PopupMenu", CHALK)
	th.set_color("font_hover_color", "PopupMenu", CHALK)

	# HSlider
	var sl_track: StyleBoxFlat = make_panel_style(NIGHT_TURF_PRESSED, BRONZE, 1, 2, 0, 3)
	var sl_fill: StyleBoxFlat = make_panel_style(GOLD, GOLD, 0, 2, 0, 3)
	var sl_fill_hl: StyleBoxFlat = make_panel_style(GOLD_HOVER, GOLD_HOVER, 0, 2, 0, 3)
	th.set_stylebox("slider", "HSlider", sl_track)
	th.set_stylebox("grabber_area", "HSlider", sl_fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", sl_fill_hl)

	# ProgressBar
	var pb_bg: StyleBoxFlat = make_panel_style(NIGHT_TURF_PRESSED, BRONZE, 1, 2, 0, 0)
	var pb_fg: StyleBoxFlat = make_panel_style(GOLD, GOLD, 0, 2, 0, 0)
	th.set_stylebox("background", "ProgressBar", pb_bg)
	th.set_stylebox("fill", "ProgressBar", pb_fg)
	th.set_color("font_color", "ProgressBar", CHALK)

	# HSeparator (thin Bronze architectural rule)
	var sep_st: StyleBoxLine = StyleBoxLine.new()
	sep_st.color = Color(BRONZE, 0.58)
	sep_st.thickness = 1
	th.set_stylebox("separator", "HSeparator", sep_st)

	# TabContainer / TabBar
	var tab_sel: StyleBoxFlat = make_panel_style(NIGHT_TURF_CARD, GOLD, 1, 2, 10, 4)
	var tab_unsel: StyleBoxFlat = make_panel_style(NIGHT_TURF, BRONZE, 1, 2, 10, 4)
	th.set_stylebox("tab_selected", "TabContainer", tab_sel)
	th.set_stylebox("tab_unselected", "TabContainer", tab_unsel)
	th.set_stylebox("panel", "TabContainer", panel_st)
	th.set_color("font_selected_color", "TabContainer", GOLD)
	th.set_color("font_unselected_color", "TabContainer", PARCHMENT)

	_cached_theme = th
	return _cached_theme


static func make_panel_style(
	bg: Color,
	border: Color,
	border_w: int = 1,
	radius: int = 3,
	pad_x: int = 14,
	pad_y: int = 12
) -> StyleBoxFlat:
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(border_w)
	st.set_corner_radius_all(radius)
	st.shadow_size = 0
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


static func apply_button_colors(
	btn: Button,
	bg: Color,
	border: Color,
	hover_bg: Color,
	pressed_bg: Color,
	text_col: Color,
	border_w: int = 1,
	radius: int = 2,
	pad_x: int = 10,
	pad_y: int = 4
) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", make_panel_style(bg, border, border_w, radius, pad_x, pad_y))
	btn.add_theme_stylebox_override("hover", make_panel_style(hover_bg, border.lightened(0.14), border_w, radius, pad_x, pad_y))
	btn.add_theme_stylebox_override("pressed", make_panel_style(pressed_bg, GOLD, border_w, radius, pad_x, pad_y))
	btn.add_theme_stylebox_override("hover_pressed", make_panel_style(pressed_bg, GOLD, border_w, radius, pad_x, pad_y))
	btn.add_theme_stylebox_override("disabled", make_panel_style(Color(bg, 0.48), Color(border, 0.40), border_w, radius, pad_x, pad_y))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(text_col, 0.45))


static func apply_primary_cta(btn: Button, pad_x: int = 14, pad_y: int = 6) -> void:
	apply_button_colors(btn, GOLD, GOLD, GOLD_HOVER, GOLD_PRESSED, NIGHT_TURF, 1, 2, pad_x, pad_y)


static func apply_field_button(btn: Button, pad_x: int = 10, pad_y: int = 4) -> void:
	apply_button_colors(btn, FIELD, GOLD, FIELD_HOVER, NIGHT_TURF_PRESSED, CHALK, 1, 2, pad_x, pad_y)


static func apply_alert_button(btn: Button, pad_x: int = 10, pad_y: int = 4) -> void:
	apply_button_colors(btn, ALERT, BRONZE, ALERT_HOVER, ALERT.darkened(0.15), CHALK, 1, 2, pad_x, pad_y)


static func apply_secondary_button(btn: Button, pad_x: int = 10, pad_y: int = 4) -> void:
	apply_button_colors(btn, NIGHT_TURF_CARD, BRONZE, NIGHT_TURF_HOVER, NIGHT_TURF_PRESSED, CHALK, 1, 2, pad_x, pad_y)


static func create_scarf_bar(height_each: float = 4.0) -> VBoxContainer:
	## Signature FUTIC scarf double stripe (Gold + Chalk) from Aplicacoes.dc.html
	var bar: VBoxContainer = VBoxContainer.new()
	bar.name = "FuticScarfBar"
	bar.add_theme_constant_override("separation", 0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var gold_strip: ColorRect = ColorRect.new()
	gold_strip.color = GOLD
	gold_strip.custom_minimum_size = Vector2(0.0, height_each)
	gold_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(gold_strip)

	var chalk_strip: ColorRect = ColorRect.new()
	chalk_strip.color = CHALK
	chalk_strip.custom_minimum_size = Vector2(0.0, height_each)
	chalk_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(chalk_strip)

	return bar


static func load_brand_icon(res_path: String, target_size: int = 48) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded: Resource = ResourceLoader.load(res_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	if FileAccess.file_exists(res_path):
		var svg_text: String = FileAccess.get_file_as_string(res_path)
		if not svg_text.is_empty():
			var img: Image = Image.new()
			var err: Error = img.load_svg_from_string(svg_text, float(target_size) / 48.0)
			if err == OK and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null
