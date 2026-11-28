class_name GameTheme
extends RefCounted
## Tema visual táctico oscuro unificado para menú principal, HUD y paneles modales.

static var _cached: Theme

static func build() -> Theme:
	if _cached != null:
		return _cached
	var th := Theme.new()
	th.default_font_size = 14

	# Paneles
	var p_normal := panel_box(Color(0.065, 0.082, 0.098, 0.92), Color(0.21, 0.28, 0.31, 0.95), 6, 10, 1)
	th.set_stylebox("panel", "PanelContainer", p_normal)

	# Botones
	var b_norm := btn_box(Color(0.115, 0.145, 0.172, 0.96), Color(0.24, 0.32, 0.36, 0.95), 5, 1, 10, 6)
	var b_hov := btn_box(Color(0.16, 0.215, 0.235, 0.98), Color(0.42, 0.72, 0.56, 1.0), 5, 1, 10, 6)
	var b_prs := btn_box(Color(0.18, 0.31, 0.24, 1.0), Color(0.45, 0.92, 0.62, 1.0), 5, 2, 10, 6)
	var b_dis := btn_box(Color(0.08, 0.095, 0.11, 0.75), Color(0.16, 0.19, 0.21, 0.6), 5, 1, 10, 6)
	var b_foc := btn_box(Color(0.14, 0.19, 0.21, 0.98), Color(0.55, 0.85, 0.65, 0.9), 5, 1, 10, 6)

	th.set_stylebox("normal", "Button", b_norm)
	th.set_stylebox("hover", "Button", b_hov)
	th.set_stylebox("pressed", "Button", b_prs)
	th.set_stylebox("disabled", "Button", b_dis)
	th.set_stylebox("focus", "Button", b_foc)

	th.set_color("font_color", "Button", Color(0.91, 0.94, 0.95))
	th.set_color("font_hover_color", "Button", Color(0.98, 1.0, 0.97))
	th.set_color("font_pressed_color", "Button", Color(0.75, 1.0, 0.82))
	th.set_color("font_disabled_color", "Button", Color(0.44, 0.49, 0.52))
	th.set_color("font_focus_color", "Button", Color(0.95, 0.98, 0.96))

	# Labels
	th.set_color("font_color", "Label", Color(0.89, 0.92, 0.93))

	# ProgressBar
	var pb_bg := panel_box(Color(0.05, 0.06, 0.075, 0.95), Color(0.18, 0.23, 0.26, 0.9), 3, 0, 1)
	var pb_fill := panel_box(Color(0.28, 0.78, 0.44, 1.0), Color(0.45, 0.95, 0.58, 0.9), 3, 0, 0)
	th.set_stylebox("background", "ProgressBar", pb_bg)
	th.set_stylebox("fill", "ProgressBar", pb_fill)

	# Scrollbars
	var sb_bg := panel_box(Color(0.06, 0.075, 0.09, 0.8), Color(0.15, 0.2, 0.23, 0.5), 4, 2, 1)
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

static func accent_button(btn: Button, bg: Color, border: Color) -> void:
	btn.add_theme_stylebox_override("normal", btn_box(bg, border, 5, 1, 12, 8))
	btn.add_theme_stylebox_override("hover", btn_box(bg.lightened(0.14), border.lightened(0.2), 5, 1, 12, 8))
	btn.add_theme_stylebox_override("pressed", btn_box(bg.lightened(0.22), Color(0.85, 1.0, 0.88), 5, 2, 12, 8))
