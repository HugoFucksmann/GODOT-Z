class_name GameTheme
extends RefCounted
## Tema visual táctico oscuro unificado para menú principal, HUD y paneles modales.

static var _cached: Theme

static func build() -> Theme:
	if _cached != null:
		return _cached
	var th := Theme.new()
	th.default_font_size = 13

	# Paneles
	var p_normal := panel_box(Color(0.056, 0.072, 0.088, 0.94), Color(0.20, 0.28, 0.32, 0.95), 8, 10, 1)
	th.set_stylebox("panel", "PanelContainer", p_normal)

	# Botones
	var b_norm := btn_box(Color(0.105, 0.135, 0.162, 0.96), Color(0.23, 0.31, 0.36, 0.92), 6, 1, 10, 6)
	var b_hov := btn_box(Color(0.15, 0.205, 0.232, 0.98), Color(0.42, 0.74, 0.58, 1.0), 6, 1, 10, 6)
	var b_prs := btn_box(Color(0.17, 0.30, 0.23, 1.0), Color(0.48, 0.92, 0.64, 1.0), 6, 2, 10, 6)
	var b_dis := btn_box(Color(0.075, 0.09, 0.105, 0.72), Color(0.15, 0.19, 0.22, 0.55), 6, 1, 10, 6)
	var b_foc := btn_box(Color(0.14, 0.19, 0.21, 0.98), Color(0.55, 0.85, 0.65, 0.9), 6, 1, 10, 6)

	th.set_stylebox("normal", "Button", b_norm)
	th.set_stylebox("hover", "Button", b_hov)
	th.set_stylebox("pressed", "Button", b_prs)
	th.set_stylebox("disabled", "Button", b_dis)
	th.set_stylebox("focus", "Button", b_foc)

	th.set_color("font_color", "Button", Color(0.92, 0.95, 0.96))
	th.set_color("font_hover_color", "Button", Color(0.99, 1.0, 0.98))
	th.set_color("font_pressed_color", "Button", Color(0.75, 1.0, 0.82))
	th.set_color("font_disabled_color", "Button", Color(0.42, 0.47, 0.52))
	th.set_color("font_focus_color", "Button", Color(0.95, 0.98, 0.96))

	# Labels
	th.set_color("font_color", "Label", Color(0.90, 0.93, 0.94))

	# ProgressBar
	var pb_bg := panel_box(Color(0.045, 0.055, 0.07, 0.96), Color(0.17, 0.22, 0.26, 0.85), 3, 0, 1)
	var pb_fill := panel_box(Color(0.28, 0.78, 0.44, 1.0), Color(0.45, 0.95, 0.58, 0.9), 3, 0, 0)
	th.set_stylebox("background", "ProgressBar", pb_bg)
	th.set_stylebox("fill", "ProgressBar", pb_fill)

	# Scrollbars
	var sb_bg := panel_box(Color(0.05, 0.065, 0.08, 0.8), Color(0.15, 0.2, 0.23, 0.5), 4, 2, 1)
	var sb_grab := panel_box(Color(0.24, 0.32, 0.36, 0.95), Color(0.36, 0.48, 0.52, 0.9), 4, 0, 1)
	var sb_grab_hl := panel_box(Color(0.34, 0.48, 0.5, 1.0), Color(0.46, 0.72, 0.62, 1.0), 4, 0, 1)
	th.set_stylebox("scroll", "VScrollBar", sb_bg)
	th.set_stylebox("grabber", "VScrollBar", sb_grab)
	th.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hl)
	th.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_hl)
	th.set_stylebox("scroll", "HScrollBar", sb_bg)
	th.set_stylebox("grabber", "HScrollBar", sb_grab)
	th.set_stylebox("grabber_highlight", "HScrollBar", sb_grab_hl)
	th.set_stylebox("grabber_pressed", "HScrollBar", sb_grab_hl)

	# Sliders
	var sl_bg := panel_box(Color(0.09, 0.12, 0.14, 0.95), Color(0.22, 0.29, 0.32, 0.9), 3, 3, 1)
	var sl_area := panel_box(Color(0.32, 0.72, 0.5, 0.95), Color(0.4, 0.85, 0.6, 0.9), 3, 3, 0)
	th.set_stylebox("slider", "HSlider", sl_bg)
	th.set_stylebox("grabber_area", "HSlider", sl_area)
	th.set_stylebox("grabber_area_highlight", "HSlider", sl_area)

	_cached = th
	return th

static func panel_box(bg: Color, border: Color, radius: int = 6, pad: int = 8, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb

static func btn_box(bg: Color, border: Color, radius: int = 5, border_w: int = 1, pad_x: int = 10, pad_y: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	return sb

static func style_tab(btn: Button, active: bool) -> void:
	if active:
		btn.add_theme_stylebox_override("normal", btn_box(Color(0.16, 0.30, 0.24, 1.0), Color(0.46, 0.88, 0.62, 1.0), 6, 1, 12, 6))
		btn.add_theme_stylebox_override("hover", btn_box(Color(0.18, 0.34, 0.27, 1.0), Color(0.55, 0.96, 0.68, 1.0), 6, 1, 12, 6))
		btn.add_theme_color_override("font_color", Color(0.84, 1.0, 0.88))
	else:
		btn.add_theme_stylebox_override("normal", btn_box(Color(0.09, 0.115, 0.14, 0.95), Color(0.20, 0.26, 0.30, 0.85), 6, 1, 12, 6))
		btn.add_theme_stylebox_override("hover", btn_box(Color(0.13, 0.17, 0.20, 0.98), Color(0.35, 0.56, 0.52, 0.95), 6, 1, 12, 6))
		btn.add_theme_color_override("font_color", Color(0.76, 0.82, 0.86))

static func style_icon_btn(btn: Button, pad: int = 4) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.expand_icon = true
	btn.add_theme_stylebox_override("normal", btn_box(Color(0.10, 0.13, 0.16, 0.95), Color(0.22, 0.30, 0.35, 0.90), 6, 1, pad, pad))
	btn.add_theme_stylebox_override("hover", btn_box(Color(0.16, 0.22, 0.25, 0.98), Color(0.45, 0.78, 0.60, 1.0), 6, 1, pad, pad))
	btn.add_theme_stylebox_override("pressed", btn_box(Color(0.18, 0.32, 0.25, 1.0), Color(0.48, 0.94, 0.64, 1.0), 6, 2, pad, pad))
	btn.add_theme_stylebox_override("disabled", btn_box(Color(0.07, 0.085, 0.10, 0.65), Color(0.15, 0.18, 0.21, 0.5), 6, 1, pad, pad))

static func accent_button(btn: Button, bg: Color, border: Color) -> void:
	btn.add_theme_stylebox_override("normal", btn_box(bg, border, 6, 1, 12, 8))
	btn.add_theme_stylebox_override("hover", btn_box(bg.lightened(0.14), border.lightened(0.2), 6, 1, 12, 8))
	btn.add_theme_stylebox_override("pressed", btn_box(bg.lightened(0.22), Color(0.85, 1.0, 0.88), 6, 2, 12, 8))
