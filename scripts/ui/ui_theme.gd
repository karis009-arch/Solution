class_name UITheme
extends RefCounted
## Central tactical sci-fi horror Theme & StyleBox builder for SECTOR-07.
## Eliminates default Godot controls in favor of sharp industrial CRT-OS styling.

const COL_BG_DARK := Color(0.03, 0.045, 0.058, 0.92)
const COL_BG_PANEL := Color(0.045, 0.065, 0.082, 0.90)
const COL_CYAN := Color(0.38, 0.95, 0.82)
const COL_AMBER := Color(0.96, 0.72, 0.24)
const COL_CRIMSON := Color(0.95, 0.24, 0.30)
const COL_BORDER := Color(0.18, 0.38, 0.40, 0.85)


static func build_theme() -> Theme:
	var theme := Theme.new()

	# Panels
	var panel_sb := make_box(COL_BG_PANEL, COL_BORDER, 1, 2, 0)
	theme.set_stylebox("panel", "Panel", panel_sb)

	# Default tactical buttons (sharp left accent bar)
	theme.set_stylebox("normal", "Button", make_button_box(Color(0.05, 0.08, 0.10, 0.92), Color(0.22, 0.55, 0.52), 4))
	theme.set_stylebox("hover", "Button", make_button_box(Color(0.08, 0.16, 0.19, 0.96), COL_CYAN, 6))
	theme.set_stylebox("pressed", "Button", make_button_box(Color(0.14, 0.28, 0.28, 0.98), Color.WHITE, 6))
	theme.set_stylebox("disabled", "Button", make_button_box(Color(0.04, 0.05, 0.06, 0.70), Color(0.16, 0.20, 0.24), 2))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())

	theme.set_color("font_color", "Button", Color(0.86, 0.96, 0.94))
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", COL_CYAN)
	theme.set_color("font_disabled_color", "Button", Color(0.40, 0.48, 0.50))

	# Sliders
	var slider_bg := make_box(Color(0.03, 0.05, 0.07), Color(0.16, 0.34, 0.36), 1, 1, 0)
	slider_bg.content_margin_top = 4
	slider_bg.content_margin_bottom = 4
	theme.set_stylebox("slider", "HSlider", slider_bg)
	theme.set_stylebox("grabber_area", "HSlider", make_box(Color(0.22, 0.65, 0.58), COL_CYAN, 0, 0, 0))
	theme.set_stylebox("grabber_area_highlight", "HSlider", make_box(COL_CYAN, Color.WHITE, 0, 0, 0))

	return theme


static func make_box(bg: Color, border: Color, border_w: int = 1, left_accent_w: int = 1, radius: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = left_accent_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb


static func make_button_box(bg: Color, accent: Color, left_w: int = 4) -> StyleBoxFlat:
	var sb := make_box(bg, accent, 1, left_w, 0)
	sb.border_color = accent
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func style_accent_button(btn: Button, accent: Color, fill: Color = Color(0.06, 0.10, 0.12, 0.94)) -> void:
	# Prevent clicked HUD buttons from stealing SPACE / A / D keyboard input!
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", make_button_box(fill, accent, 5))
	btn.add_theme_stylebox_override("hover", make_button_box(fill.lightened(0.12), accent.lightened(0.2), 7))
	btn.add_theme_stylebox_override("pressed", make_button_box(accent * 0.35, Color.WHITE, 7))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


static func toggle_fullscreen() -> bool:
	var next_full := not is_fullscreen()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if next_full else DisplayServer.WINDOW_MODE_WINDOWED)
	return next_full
