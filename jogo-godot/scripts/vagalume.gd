class_name Vagalume
extends Node2D
## O personagem. Aqui fica o movimento dele: girar, voar e cair.

enum Estado { GIRANDO, VOANDO, CAINDO }

@export var velocidade_voo := 950.0
@export var tamanho_rastro := 22

var estado := Estado.GIRANDO
var flor: Flor
var velocidade := Vector2.ZERO
var angulo := PI / 2.0
var sentido := 1.0          # 1 = horário, -1 = anti-horário
var giro_base := 2.4        # radianos por segundo
var girado := 0.0           # quanto já girou nesta flor
var tempo_voo := 0.0
var mostrar_mira := false

var _raio_atual := 100.0
var _impulso := 0.0
var _tempo := 0.0
var _luz: Sprite2D
var _rastro: Array[Vector2] = []


func _ready() -> void:
	_luz = Sprite2D.new()
	_luz.texture = criar_brilho()
	_luz.show_behind_parent = true
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_luz.material = mat
	add_child(_luz)


static func criar_brilho() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.85, 0.4, 0.75), Color(1.0, 0.7, 0.25, 0.22), Color(1.0, 0.6, 0.2, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t


func pousar(nova_flor: Flor) -> void:
	var deslocamento := position - nova_flor.position
	# Mantém o embalo: gira para o lado em que já estava indo.
	if estado == Estado.VOANDO:
		sentido = 1.0 if deslocamento.cross(velocidade) >= 0.0 else -1.0
		_impulso = 1.0
	flor = nova_flor
	flor.ocupada = true
	angulo = deslocamento.angle()
	_raio_atual = deslocamento.length()
	girado = 0.0
	estado = Estado.GIRANDO


func direcao_saida() -> Vector2:
	return Vector2.from_angle(angulo + sentido * PI / 2.0)


func voar() -> void:
	velocidade = direcao_saida() * velocidade_voo
	flor.ocupada = false
	tempo_voo = 0.0
	estado = Estado.VOANDO


func cair() -> void:
	if flor:
		flor.ocupada = false
	velocidade = Vector2(0.0, -260.0)
	estado = Estado.CAINDO


func limpar_rastro() -> void:
	_rastro.clear()


func mover(delta: float) -> void:
	_tempo += delta
	match estado:
		Estado.GIRANDO:
			_impulso = move_toward(_impulso, 0.0, delta * 4.0)
			var passo := giro_base * (1.0 + _impulso * 1.2) * delta
			angulo += passo * sentido
			girado += passo
			_raio_atual = lerpf(_raio_atual, flor.raio, 1.0 - exp(-12.0 * delta))
			position = flor.position + Vector2.from_angle(angulo) * _raio_atual
			rotation = direcao_saida().angle() + PI / 2.0
		Estado.VOANDO:
			tempo_voo += delta
			position += velocidade * delta
			rotation = velocidade.angle() + PI / 2.0
		Estado.CAINDO:
			velocidade.y += 1500.0 * delta
			position += velocidade * delta
			rotation += delta * 7.0

	_rastro.push_front(position)
	if _rastro.size() > tamanho_rastro:
		_rastro.resize(tamanho_rastro)
	var alvo_luz := 0.12 if estado == Estado.CAINDO else 1.0
	_luz.modulate.a = lerpf(_luz.modulate.a, alvo_luz, 1.0 - exp(-6.0 * delta))
	_luz.scale = Vector2.ONE * (1.0 + sin(_tempo * 5.0) * 0.07)
	queue_redraw()


func _draw() -> void:
	# Rastro (guardado em posições do mundo, por isso o to_local).
	if estado != Estado.CAINDO:
		for i in range(_rastro.size() - 1, 0, -1):
			var f := 1.0 - float(i) / tamanho_rastro
			draw_line(to_local(_rastro[i]), to_local(_rastro[i - 1]), Color(1.0, 0.82, 0.35, f * 0.55), 3.0 + f * 11.0)

	if mostrar_mira and estado == Estado.GIRANDO:
		for i in range(1, 13):
			draw_circle(Vector2(0.0, -26.0 - i * 26.0), 4.0, Color(1.0, 0.95, 0.7, 0.75 * (1.0 - i / 13.0)))

	var bater := 0.55 + 0.45 * absf(sin(_tempo * 34.0))
	for lado in [-1.0, 1.0]:
		draw_set_transform_matrix(Transform2D(lado * 0.5, Vector2(1.5 * bater, 0.75), 0.0, Vector2(lado * 15.0, 0.0)))
		draw_circle(Vector2.ZERO, 13.0, Color(0.82, 0.95, 1.0, 0.6))
	var luz := Color("6d6350") if estado == Estado.CAINDO else Color("ffe678")
	draw_set_transform(Vector2(0.0, 9.0), 0.0, Vector2(0.8, 1.15))
	draw_circle(Vector2.ZERO, 14.0, luz)
	draw_set_transform(Vector2(0.0, -3.0), 0.0, Vector2(0.95, 0.85))
	draw_circle(Vector2.ZERO, 12.0, Color("6b4160"))
	draw_set_transform(Vector2.ZERO)
	draw_circle(Vector2(0.0, -14.0), 10.0, Color("53304b"))
	for lado in [-1.0, 1.0]:
		draw_line(Vector2(lado * 4.0, -22.0), Vector2(lado * 9.0, -32.0), Color("53304b"), 2.5)
		draw_circle(Vector2(lado * 9.0, -32.0), 3.0, Color("ffd257"))
		draw_circle(Vector2(lado * 4.5, -16.0), 3.8, Color.WHITE)
		draw_circle(Vector2(lado * 4.5, -17.0), 1.9, Color("1c1220"))
