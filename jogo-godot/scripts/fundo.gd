extends Node2D
## Céu noturno com paralaxe. A cor muda conforme o vaga-lume sobe.

const CEUS: Array = [
	[Color("0b1c33"), Color("1d5560")],
	[Color("1a1440"), Color("54407f")],
	[Color("2b1038"), Color("91426a")],
	[Color("0a2140"), Color("2f6fa0")],
]

var subida := 0.0           # pixels que a câmera já subiu

var _tempo := 0.0
var _estrelas: Array[Vector3] = []


func _ready() -> void:
	var sorteio := RandomNumberGenerator.new()
	sorteio.seed = 7
	for i in 70:
		_estrelas.append(Vector3(sorteio.randf(), sorteio.randf(), sorteio.randf()))


func _process(delta: float) -> void:
	_tempo += delta
	queue_redraw()


func _draw() -> void:
	var t := get_viewport_rect().size
	var fase := maxf(subida, 0.0) / 9000.0
	var a: Array = CEUS[int(fase) % CEUS.size()]
	var b: Array = CEUS[(int(fase) + 1) % CEUS.size()]
	var topo: Color = a[0].lerp(b[0], fposmod(fase, 1.0))
	var base: Color = a[1].lerp(b[1], fposmod(fase, 1.0))
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(t.x, 0), t, Vector2(0, t.y)]),
		PackedColorArray([topo, topo, base, base]))

	for e in _estrelas:
		var y := fposmod(e.y * t.y + subida * (0.04 + e.z * 0.05), t.y)
		var brilho := 0.35 + 0.35 * sin(_tempo * (1.0 + e.z * 2.0) + e.x * 40.0)
		draw_circle(Vector2(e.x * t.x, y), 1.2 + e.z * 2.0, Color(0.9, 0.97, 1.0, brilho))

	var lua := Vector2(t.x * 0.78, t.y * 0.2 + subida * 0.015)
	draw_circle(lua, 95.0, Color(1.0, 0.95, 0.8, 0.05))
	draw_circle(lua, 58.0, Color("f3e9c9"))
	draw_circle(lua + Vector2(-16, -12), 11.0, Color("ddd0ac"))
	draw_circle(lua + Vector2(18, 14), 15.0, Color("ddd0ac"))

	# Colinas e capim, que ficam para trás no começo da subida.
	_colina(t, t.y * 0.80 + subida * 0.18, 60.0, 0.006, base.darkened(0.35))
	_colina(t, t.y * 0.90 + subida * 0.35, 38.0, 0.011, base.darkened(0.6))

	_ramos(t, subida * 0.35, 0.75, topo.lerp(base, 0.35).darkened(0.15), 0.0)
	_ramos(t, subida * 0.65, 1.15, topo.darkened(0.45), 210.0)


func _colina(t: Vector2, y: float, altura: float, freq: float, cor: Color) -> void:
	if y - altura > t.y:
		return
	var pontos := PackedVector2Array()
	for i in 33:
		var x := t.x * i / 32.0
		pontos.append(Vector2(x, y + sin(x * freq + altura) * altura))
	pontos.append(Vector2(t.x, maxf(t.y, y) + altura + 60.0))
	pontos.append(Vector2(0.0, maxf(t.y, y) + altura + 60.0))
	draw_colored_polygon(pontos, cor)


## Ramos com folhas nas duas bordas, repetidos sem fim.
func _ramos(t: Vector2, rolagem: float, escala: float, cor: Color, atraso: float) -> void:
	var passo := 440.0
	var y := fposmod(rolagem + atraso, passo) - passo
	var n := int(floorf((rolagem + atraso) / passo))
	while y < t.y + passo:
		var esquerda := posmod(n, 2) == 0
		var x := 0.0 if esquerda else t.x
		var lado := 1.0 if esquerda else -1.0
		var balanco := sin(_tempo * 0.8 + n) * 0.05
		for i in 5:
			var ang := (-0.9 + i * 0.42 + balanco) * lado + (0.0 if esquerda else PI)
			draw_set_transform_matrix(Transform2D(ang, Vector2(2.6, 0.62) * escala, 0.0, Vector2(x, y)))
			draw_circle(Vector2(26.0, 0.0), 30.0, cor)
		draw_set_transform(Vector2.ZERO)
		y += passo
		n -= 1
