class_name WorldTooltip
extends PanelContainer
## Widget de tooltip flotante reutilizable y desacoplado de la lógica del mundo.
## Recibe un diccionario de presentación genérico {key, title, subtitle, accent, lines, hint}.

var _style: StyleBoxFlat
var _title_lbl: Label
var _sub_lbl: Label
var _sep: ColorRect
var _body_lbl: Label
var _hint_lbl: Label
var _last_sig := ""
var _last_accent := Color(-1, -1, -1, -1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 20

	_style = GameTheme.panel_box(Color(0.055, 0.070, 0.088, 0.94), Color(0.32, 0.56, 0.62, 0.95), 6, 8, 1)
	add_theme_stylebox_override("panel", _style)
	custom_minimum_size = Vector2(180, 0)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.add_theme_font_size_override("font_size", 13)
	_title_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 0.99))
	vb.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_lbl.add_theme_font_size_override("font_size", 11)
	_sub_lbl.add_theme_color_override("font_color", Color(0.72, 0.84, 0.88))
	vb.add_child(_sub_lbl)

	_sep = ColorRect.new()
	_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sep.custom_minimum_size = Vector2(0, 1)
	_sep.color = Color(0.28, 0.42, 0.46, 0.7)
	vb.add_child(_sep)

	_body_lbl = Label.new()
	_body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.custom_minimum_size = Vector2(210, 0)
	_body_lbl.add_theme_font_size_override("font_size", 11)
	_body_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.92))
	vb.add_child(_body_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.custom_minimum_size = Vector2(210, 0)
	_hint_lbl.add_theme_font_size_override("font_size", 10)
	_hint_lbl.add_theme_color_override("font_color", Color(0.68, 0.90, 0.98))
	vb.add_child(_hint_lbl)


func hide_tooltip() -> void:
	if visible:
		visible = false


func show_data(data: Dictionary, screen_mp: Vector2, vp_size: Vector2) -> void:
	if data.is_empty():
		hide_tooltip()
		return
	var title := str(data.get("title", ""))
	if title == "":
		hide_tooltip()
		return
	var subtitle := str(data.get("subtitle", ""))
	var raw_lines: Array = data.get("lines", [])
	var body := "\n".join(raw_lines) if not raw_lines.is_empty() else ""
	var hint := str(data.get("hint", ""))
	var accent: Color = data.get("accent", Color(0.32, 0.56, 0.62))
	var sig := "%s|%s|%s|%s|%s|%s" % [str(data.get("key", "")), title, subtitle, body, hint, str(accent)]

	if sig != _last_sig:
		_last_sig = sig
		_title_lbl.text = title
		_sub_lbl.text = subtitle
		_sub_lbl.visible = subtitle != ""
		_body_lbl.text = body
		_body_lbl.visible = body != ""
		_sep.visible = body != "" or hint != ""
		_hint_lbl.text = hint
		_hint_lbl.visible = hint != ""
		if not accent.is_equal_approx(_last_accent):
			_last_accent = accent
			_style.border_color = Color(accent.r, accent.g, accent.b, 0.92)
			_sep.color = Color(accent.r, accent.g, accent.b, 0.45)
			_sub_lbl.add_theme_color_override("font_color", accent.lightened(0.28))
		reset_size()

	visible = true
	var tip_sz := size
	if tip_sz.x < 10.0:
		tip_sz = get_combined_minimum_size()
	var pos := screen_mp + Vector2(18.0, 18.0)
	if pos.x + tip_sz.x > vp_size.x - 8.0:
		pos.x = screen_mp.x - tip_sz.x - 14.0
	if pos.y + tip_sz.y > vp_size.y - 8.0:
		pos.y = screen_mp.y - tip_sz.y - 14.0
	pos.x = clampf(pos.x, 8.0, maxf(8.0, vp_size.x - tip_sz.x - 8.0))
	pos.y = clampf(pos.y, 8.0, maxf(8.0, vp_size.y - tip_sz.y - 8.0))
	position = pos
