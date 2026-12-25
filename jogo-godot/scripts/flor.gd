class_name Flor
extends Node2D
## Uma flor. O vaga-lume gira em volta dela enquanto ainda há pétalas.

const PETALAS := 8
const CORES: Array[Color] = [
	Color("ff7a9c"), Color("ffa45c"), Color("b48cff"), Color("5fd6c8"), Color("ff8ad8"),
]

var indice := 0
var raio := 100.0           # raio da órbita
var duracao := 7.0          # segundos até cair a última pétala
var tempo_restante := 7.0
var amplitude := 0.0        # quanto a flor balança para os lados
var ocupada := false
var cor := CORES[0]

var _base_x := 0.0
var _tempo := 0.0
var _pulso := 0.0


func preparar(novo_indice: int, pos: Vector2, novo_raio: float, nova_duracao: float, nova_amplitude: float) -> void:
	indice = novo_indice
	position = pos
	_base_x = pos.x
	raio = novo_raio
	duracao = nova_duracao
	tempo_restante = nova_duracao
	amplitude = nova_amplitude
	cor = CORES[indice % CORES.size()]
	_tempo = randf() * TAU


func viva() -> bool:
	return tempo_restante > 0.0


func petalas_restantes() -> int:
	return ceili(tempo_restante / duracao * PETALAS)


func pulsar() -> void:
	_pulso = 1.0


func _process(delta: float) -> void:
	_tempo += delta
	_pulso = move_toward(_pulso, 0.0, delta * 3.0)
	if amplitude > 0.0:
		position.x = _base_x + sin(_tempo * 1.1) * amplitude
	queue_redraw()


func _draw() -> void:
	# Anel pontilhado da órbita.
	var brilho := 0.75 if ocupada else 0.35
	for i in 28:
		var a := TAU * i / 28.0 + _tempo * 0.15
		draw_circle(Vector2.from_angle(a) * raio, 2.6, Color(cor.lightened(0.35), brilho))
	if _pulso > 0.0:
		draw_arc(Vector2.ZERO, raio + (1.0 - _pulso) * 60.0, 0.0, TAU, 48, Color(cor.lightened(0.4), _pulso), 5.0, true)

	var escala := 1.0 + _pulso * 0.22 + sin(_tempo * 2.0) * 0.02
	var giro := sin(_tempo * 0.7) * 0.12
	var quantas := tempo_restante / duracao * PETALAS
	for i in PETALAS:
		var cheia := clampf(quantas - i, 0.0, 1.0)
		if cheia <= 0.0:
			continue
		# A pétala que está para cair murcha antes de sumir.
		var tam := (0.45 + 0.55 * cheia) * escala
		var ang := TAU * i / PETALAS - PI / 2.0 + giro
		draw_set_transform_matrix(Transform2D(ang, Vector2(1.3, 0.8) * tam, 0.0, Vector2.from_angle(ang) * 31.0 * escala))
		draw_circle(Vector2.ZERO, 17.0, cor.darkened(0.25))
		draw_circle(Vector2(1.0, -1.0), 14.5, cor)
		draw_circle(Vector2(5.0, -2.0), 7.0, cor.lightened(0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * escala)
	draw_circle(Vector2.ZERO, 18.0, Color("8a5320"))
	draw_circle(Vector2(0, -1.5), 16.0, Color("ffd257") if viva() else Color("8f8468"))
	for i in 6:
		draw_circle(Vector2.from_angle(TAU * i / 6.0 + giro) * 8.5, 2.0, Color("c98a2b"))
	draw_set_transform(Vector2.ZERO)
