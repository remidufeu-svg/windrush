extends Button
## Flèche RETOUR à gauche du titre, la même que dans le SURF SHOP. sc = échelle de l'interface.
## Pas de class_name : const BackArrow := preload("res://scripts/ui/back_arrow.gd").

var sc := 1.0:
	set(v):
		sc = v
		custom_minimum_size = Vector2(84.0, 76.0) * v


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	tooltip_text = "RETOUR"
	sc = 1.0
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	for s in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		(s as Signal).connect(queue_redraw)


func _draw() -> void:
	var c := size * 0.5 + Vector2(2.0, 0.0) * sc
	var col := Color.WHITE if is_hovered() or has_focus() else Color(1, 1, 1, 0.78)
	var w := maxf(6.0, 11.0 * sc)
	draw_polyline(PackedVector2Array([c + Vector2(-2.0, -26.0) * sc, c + Vector2(-30.0, 0.0) * sc, c + Vector2(-2.0, 26.0) * sc]), col, w, true)
	draw_line(c + Vector2(-28.0, 0.0) * sc, c + Vector2(32.0, 0.0) * sc, col, w, true)
