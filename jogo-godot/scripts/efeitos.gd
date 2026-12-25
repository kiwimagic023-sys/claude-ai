class_name Efeitos
extends Node2D
## Partículas simples: pétalas caindo, faíscas e textos de pontos.

@export var fonte: Font

var _particulas: Array[Dictionary] = []


func faiscas(pos: Vector2, cor: Color, quantas: int, forca := 260.0) -> void:
	for i in quantas:
		_particulas.append({
			"pos": pos, "vel": Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.0) * forca,
			"cor": cor, "vida": 0.6, "total": 0.6, "tam": randf_range(3.0, 7.0), "peso": 200.0, "texto": "",
		})


func petala(pos: Vector2, cor: Color) -> void:
	_particulas.append({
		"pos": pos, "vel": Vector2(randf_range(-50.0, 50.0), -40.0),
		"cor": cor, "vida": 1.5, "total": 1.5, "tam": 14.0, "peso": 210.0, "texto": "",
	})


func texto(pos: Vector2, mensagem: String, cor: Color) -> void:
	_particulas.append({
		"pos": pos, "vel": Vector2(0.0, -90.0),
		"cor": cor, "vida": 0.9, "total": 0.9, "tam": 40.0, "peso": 0.0, "texto": mensagem,
	})


func limpar() -> void:
	_particulas.clear()


func _process(delta: float) -> void:
	for p in _particulas:
		p.vida -= delta
		p.vel.y += p.peso * delta
		p.pos += p.vel * delta
	_particulas = _particulas.filter(func(p: Dictionary) -> bool: return p.vida > 0.0)
	queue_redraw()


func _draw() -> void:
	for p in _particulas:
		var cor := Color(p.cor, clampf(p.vida / p.total * 1.6, 0.0, 1.0))
		if p.texto != "":
			draw_string_outline(fonte, p.pos - Vector2(150, 0), p.texto, HORIZONTAL_ALIGNMENT_CENTER, 300, int(p.tam), 10, Color(0.03, 0.08, 0.14, cor.a))
			draw_string(fonte, p.pos - Vector2(150, 0), p.texto, HORIZONTAL_ALIGNMENT_CENTER, 300, int(p.tam), cor)
		elif p.tam >= 14.0:
			draw_set_transform_matrix(Transform2D(p.vida * 4.0, Vector2(1.3, 0.7), 0.0, p.pos))
			draw_circle(Vector2.ZERO, p.tam, cor)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_circle(p.pos, p.tam * p.vida / p.total, cor)
