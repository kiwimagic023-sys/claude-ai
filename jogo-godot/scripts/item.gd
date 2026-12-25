class_name Item
extends Node2D
## Pólen (vale ponto) ou cardo (derruba o vaga-lume).

var perigoso := false
var raio := 40.0            # distância de contato

var _tempo := randf() * TAU


func _process(delta: float) -> void:
	_tempo += delta
	if perigoso:
		rotation += delta * 0.9
	queue_redraw()


func _draw() -> void:
	if not perigoso:
		var p := 1.0 + sin(_tempo * 4.0) * 0.15
		draw_circle(Vector2.ZERO, 20.0 * p, Color(1.0, 0.85, 0.35, 0.16))
		draw_circle(Vector2.ZERO, 9.0, Color("ffd968"))
		draw_circle(Vector2(-2.5, -2.5), 3.5, Color("fff6cf"))
		return
	for i in 12:
		var d := Vector2.from_angle(TAU * i / 12.0)
		var n := d.orthogonal() * 6.0
		draw_colored_polygon(PackedVector2Array([d * 36.0, d * 18.0 + n, d * 18.0 - n]), Color("e2476b"))
	draw_circle(Vector2.ZERO, 23.0, Color("7d1f45"))
	draw_circle(Vector2.ZERO, 17.0, Color("a62e58"))
