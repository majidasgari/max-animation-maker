class_name StudioTheme
extends RefCounted
## Modern Dark Obsidian Studio Theme for Max Animation Maker (zero default grey controls).

const BG_CANVAS := Color("#0D1017")
const BG_PANEL := Color("#151A24")
const BG_CARD := Color("#1C2331")
const BG_CARD_ALT := Color("#171D29")
const BG_HOVER := Color("#252F42")
const BG_INPUT := Color("#10141D")
const BORDER_SUBTLE := Color("#2A3548")
const BORDER_BRIGHT := Color("#3D4E6B")

const TEXT_PRIMARY := Color("#ECF1F8")
const TEXT_SECONDARY := Color("#93A2BA")
const TEXT_MUTED := Color("#64748B")

const ACCENT := Color("#4F8CFF")
const ACCENT_HOVER := Color("#6BA0FF")
const ACCENT_PRESSED := Color("#3B73E0")
const GOLD := Color("#E5B567")
const SUCCESS := Color("#34D399")
const DANGER := Color("#F87171")

static var _cached_theme: Theme = null


static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()
	t.default_font_size = 13

	# Label
	t.set_color("font_color", "Label", TEXT_PRIMARY)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))

	# PanelContainer
	var panel_sb := make_box(BG_PANEL, BORDER_SUBTLE, 10, 1, 10, 10)
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Button
	var btn_normal := make_box(BG_CARD, BORDER_SUBTLE, 8, 1, 12, 7)
	var btn_hover := make_box(BG_HOVER, BORDER_BRIGHT, 8, 1, 12, 7)
	var btn_pressed := make_box(ACCENT_PRESSED, ACCENT, 8, 1, 12, 7)
	var btn_disabled := make_box(Color("#141821"), Color("#202736"), 8, 1, 12, 7)
	var btn_focus := make_box(BG_CARD, ACCENT, 8, 1, 12, 7)

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", btn_focus)
	t.set_color("font_color", "Button", TEXT_PRIMARY)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", TEXT_MUTED)
	t.set_color("font_focus_color", "Button", TEXT_PRIMARY)
	t.set_constant("h_separation", "Button", 6)

	# LineEdit & TextEdit
	var input_normal := make_box(BG_INPUT, BORDER_SUBTLE, 8, 1, 10, 7)
	var input_focus := make_box(BG_INPUT, ACCENT, 8, 1, 10, 7)
	for cls_name in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", cls_name, input_normal)
		t.set_stylebox("focus", cls_name, input_focus)
		t.set_stylebox("read_only", cls_name, input_normal)
		t.set_color("font_color", cls_name, TEXT_PRIMARY)
		t.set_color("font_placeholder_color", cls_name, TEXT_MUTED)
		t.set_color("caret_color", cls_name, ACCENT)
		t.set_color("selection_color", cls_name, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.3))

	# HSlider (sleek 4px track + anti-aliased circular grabber)
	var slider_bg := StyleBoxFlat.new()
	slider_bg.bg_color = Color("#263042")
	slider_bg.set_corner_radius_all(3)
	slider_bg.content_margin_top = 3
	slider_bg.content_margin_bottom = 3

	var slider_fill := StyleBoxFlat.new()
	slider_fill.bg_color = ACCENT
	slider_fill.set_corner_radius_all(3)
	slider_fill.content_margin_top = 3
	slider_fill.content_margin_bottom = 3

	var slider_fill_hl := StyleBoxFlat.new()
	slider_fill_hl.bg_color = ACCENT_HOVER
	slider_fill_hl.set_corner_radius_all(3)
	slider_fill_hl.content_margin_top = 3
	slider_fill_hl.content_margin_bottom = 3

	t.set_stylebox("slider", "HSlider", slider_bg)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill_hl)
	t.set_icon("grabber", "HSlider", _make_circle_icon(14, ACCENT, Color.WHITE, 2.0))
	t.set_icon("grabber_highlight", "HSlider", _make_circle_icon(16, ACCENT_HOVER, Color.WHITE, 2.2))
	t.set_icon("grabber_disabled", "HSlider", _make_circle_icon(12, TEXT_MUTED, BORDER_SUBTLE, 1.5))

	# HSeparator
	var sep := StyleBoxLine.new()
	sep.color = BORDER_SUBTLE
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)

	# Scrollbars
	var sb_track := StyleBoxFlat.new()
	sb_track.bg_color = Color(0.08, 0.1, 0.14, 0.5)
	sb_track.set_corner_radius_all(4)
	sb_track.content_margin_left = 4
	sb_track.content_margin_right = 4
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color("#34425B")
	sb_grab.set_corner_radius_all(4)
	var sb_grab_hl := StyleBoxFlat.new()
	sb_grab_hl.bg_color = Color("#4B5F82")
	sb_grab_hl.set_corner_radius_all(4)
	for sb_cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_cls, sb_track)
		t.set_stylebox("grabber", sb_cls, sb_grab)
		t.set_stylebox("grabber_highlight", sb_cls, sb_grab_hl)
		t.set_stylebox("grabber_pressed", sb_cls, sb_grab_hl)

	# PopupMenu & Window
	var popup_sb := make_box(BG_CARD, BORDER_BRIGHT, 10, 1, 6, 6)
	t.set_stylebox("panel", "PopupMenu", popup_sb)
	t.set_stylebox("hover", "PopupMenu", make_box(BG_HOVER, Color.TRANSPARENT, 6, 0, 8, 4))
	t.set_color("font_color", "PopupMenu", TEXT_PRIMARY)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	_cached_theme = t
	return t


static func make_box(
	bg: Color,
	border: Color,
	radius: int = 8,
	border_w: int = 1,
	pad_x: int = 10,
	pad_y: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func make_card_style(pad_x: int = 12, pad_y: int = 10) -> StyleBoxFlat:
	return make_box(BG_CARD, BORDER_SUBTLE, 10, 1, pad_x, pad_y)


static func make_header_style() -> StyleBoxFlat:
	var sb := make_box(BG_PANEL, BORDER_SUBTLE, 0, 0, 14, 8)
	sb.border_width_bottom = 1
	return sb


static func make_floating_dock_style() -> StyleBoxFlat:
	return make_box(Color(0.08, 0.10, 0.15, 0.88), BORDER_BRIGHT, 12, 1, 14, 10)


static func make_pill_button_style(active: bool) -> StyleBoxFlat:
	if active:
		return make_box(ACCENT, ACCENT_HOVER, 16, 1, 12, 6)
	return make_box(BG_CARD, BORDER_SUBTLE, 16, 1, 12, 6)


static func make_primary_button_style() -> StyleBoxFlat:
	return make_box(ACCENT, ACCENT_HOVER, 8, 1, 14, 8)


static func make_badge_style(color: Color) -> StyleBoxFlat:
	var bg := Color(color.r, color.g, color.b, 0.16)
	var border := Color(color.r, color.g, color.b, 0.45)
	return make_box(bg, border, 12, 1, 8, 3)


static func make_chat_bubble_style(is_user: bool) -> StyleBoxFlat:
	if is_user:
		return make_box(Color("#1F355D"), Color("#3B64B0"), 12, 1, 12, 9)
	return make_box(BG_CARD, BORDER_SUBTLE, 12, 1, 12, 9)


static func apply_pill_state(btn: Button, active: bool) -> void:
	var sb_n := make_pill_button_style(active)
	var sb_h := make_box(ACCENT_HOVER if active else BG_HOVER, BORDER_BRIGHT, 16, 1, 12, 6)
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", make_pill_button_style(true))
	btn.add_theme_color_override("font_color", Color.WHITE if active else TEXT_SECONDARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)


static func _make_circle_icon(size: int, fill: Color, ring: Color, ring_width: float) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size - 1, size - 1) * 0.5
	var radius := float(size) * 0.5 - 0.5
	var inner_r := radius - ring_width
	for y in range(size):
		for x in range(size):
			var d := Vector2(x, y).distance_to(center)
			if d <= inner_r:
				img.set_pixel(x, y, fill)
			elif d <= radius:
				var alpha := clampf(radius - d + 0.5, 0.0, 1.0)
				img.set_pixel(x, y, Color(ring.r, ring.g, ring.b, alpha))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)
