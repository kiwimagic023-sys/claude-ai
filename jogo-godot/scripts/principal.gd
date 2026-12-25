extends Node2D
## Regras do jogo: cria o caminho de flores, conta pontos e controla a câmera.
##
## Quer mudar a dificuldade? Toque no nó "Principal" e mexa nos valores do Inspetor.

enum Fase { INICIO, JOGANDO, FIM }

const LARGURA := 720.0
const ARQUIVO := "user://lume.cfg"

@export_group("Dificuldade")
@export var giro_inicial := 2.4        ## Velocidade do giro no começo
@export var giro_maximo := 3.7         ## Velocidade do giro no nível máximo
@export var petalas_inicio := 7.5      ## Segundos até a flor murchar, no começo
@export var petalas_minimo := 3.4      ## Segundos até a flor murchar, no nível máximo
@export var flores_ate_maximo := 50.0  ## Flores até chegar à dificuldade máxima
@export var folga_pouso := 24.0        ## Quanto maior, mais fácil pousar
@export_group("Quando aparecem")
@export var flor_que_balanca := 8
@export var primeiro_cardo := 13
@export var flores_com_mira := 5

@export_group("Cenas")
@export var cena_flor: PackedScene

var fase := Fase.INICIO
var pontos := 0
var recorde := 0
var sequencia := 0
var mudo := false
var flores: Array[Flor] = []
var itens: Array[Item] = []
var maior_indice := 0

var _espera := 0.0
var _tremor := 0.0
var _petalas_antes := 0

@onready var mundo: Node2D = $Mundo
@onready var vagalume: Vagalume = $Vagalume
@onready var efeitos: Efeitos = $Efeitos
@onready var camera: Camera2D = $Camera
@onready var fundo: Node2D = $CamadaFundo/Fundo
@onready var tela: Control = $HUD/Tela
@onready var rotulo_pontos: Label = $HUD/Tela/Pontos
@onready var rotulo_sequencia: Label = $HUD/Tela/Sequencia
@onready var sombra: ColorRect = $HUD/Tela/Sombra
@onready var titulo: Label = $HUD/Tela/Titulo
@onready var mensagem: Label = $HUD/Tela/Mensagem
@onready var rotulo_recorde: Label = $HUD/Tela/Recorde
@onready var botao_som: Button = $HUD/Tela/Som
@onready var musica: AudioStreamPlayer = $Musica


func _ready() -> void:
	randomize()
	var cfg := ConfigFile.new()
	if cfg.load(ARQUIVO) == OK:
		recorde = cfg.get_value("jogo", "recorde", 0)
		mudo = cfg.get_value("jogo", "mudo", false)
	var som := musica.stream as AudioStreamWAV
	som.loop_mode = AudioStreamWAV.LOOP_FORWARD
	som.loop_end = int(som.get_length() * som.mix_rate)
	musica.play()
	botao_som.pressed.connect(_alternar_som)
	_aplicar_som()
	_respeitar_recorte_da_tela()
	reiniciar()


## Desce os textos em celulares com câmera/recorte no topo da tela.
func _respeitar_recorte_da_tela() -> void:
	if not OS.has_feature("mobile"):
		return
	var escala := get_viewport_rect().size.y / maxf(DisplayServer.window_get_size().y, 1.0)
	tela.offset_top = maxf(DisplayServer.get_display_safe_area().position.y, 0.0) * escala


func reiniciar() -> void:
	for n in mundo.get_children():
		n.queue_free()
	flores.clear()
	itens.clear()
	efeitos.limpar()
	fase = Fase.INICIO
	pontos = 0
	sequencia = 0
	maior_indice = 0

	_criar_flor()
	var primeira := flores[0]
	vagalume.estado = Vagalume.Estado.GIRANDO
	vagalume.position = primeira.position + Vector2(0.0, primeira.raio)
	vagalume.sentido = 1.0
	vagalume.limpar_rastro()
	vagalume.pousar(primeira)
	vagalume.giro_base = giro_inicial
	vagalume.mostrar_mira = true
	_petalas_antes = Flor.PETALAS
	camera.position = Vector2(LARGURA / 2.0, _alvo_camera())
	_criar_flor()  # as outras surgem no primeiro toque, para não cobrir o título

	titulo.text = "LUME"
	mensagem.text = "Toque para voar\nde flor em flor"
	rotulo_recorde.text = "Recorde: %d" % recorde if recorde > 0 else ""
	_atualizar_hud()


func _input(evento: InputEvent) -> void:
	if evento is InputEventScreenTouch and evento.pressed and evento.index == 0:
		if not botao_som.get_global_rect().has_point(evento.position):
			tocar_na_tela()
	elif evento is InputEventKey and evento.pressed and not evento.echo and evento.keycode == KEY_SPACE:
		tocar_na_tela()


func tocar_na_tela() -> void:
	if fase == Fase.FIM:
		if _espera <= 0.0:
			reiniciar()
		return
	if vagalume.estado != Vagalume.Estado.GIRANDO:
		return
	if fase == Fase.INICIO:
		fase = Fase.JOGANDO
		_completar_caminho()
		_atualizar_hud()
	vagalume.voar()
	efeitos.faiscas(vagalume.position, Color("ffe678"), 6, 160.0)
	$SomVoo.play()


func _process(delta: float) -> void:
	# Limita saltos grandes de tempo (travadinhas do celular).
	delta = minf(delta, 1.0 / 20.0)
	_espera = maxf(_espera - delta, 0.0)

	# Em voo, anda em passos curtos para nunca atravessar uma flor ou um cardo.
	var passos := 3 if vagalume.estado == Vagalume.Estado.VOANDO else 1
	for i in passos:
		vagalume.mover(delta / passos)
		if fase == Fase.JOGANDO:
			_verificar_contatos()
	if fase == Fase.JOGANDO and vagalume.estado == Vagalume.Estado.GIRANDO:
		_murchar(delta)

	if fase != Fase.FIM:
		camera.position.y = lerpf(camera.position.y, _alvo_camera(), 1.0 - exp(-5.0 * delta))
	_tremor = move_toward(_tremor, 0.0, delta * 40.0)
	camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _tremor
	fundo.subida = -camera.position.y
	if fase == Fase.JOGANDO:
		_completar_caminho()
		_limpar_antigos()


func _alvo_camera() -> float:
	return vagalume.flor.position.y - get_viewport_rect().size.y * 0.18


func _murchar(delta: float) -> void:
	var flor := vagalume.flor
	flor.tempo_restante = maxf(flor.tempo_restante - delta, 0.0)
	var agora := flor.petalas_restantes()
	if agora < _petalas_antes:
		var ang := TAU * agora / Flor.PETALAS - PI / 2.0
		efeitos.petala(flor.position + Vector2.from_angle(ang) * 32.0, flor.cor)
		if agora <= 3:
			$SomPetala.play()
	_petalas_antes = agora
	if not flor.viva():
		_perder("A flor murchou!")


func _verificar_contatos() -> void:
	if vagalume.estado != Vagalume.Estado.VOANDO:
		return
	var pos := vagalume.position

	# As bordas laterais rebatem.
	if (pos.x < 24.0 and vagalume.velocidade.x < 0.0) or (pos.x > LARGURA - 24.0 and vagalume.velocidade.x > 0.0):
		vagalume.velocidade.x *= -1.0
		efeitos.faiscas(pos, Color("bfeaf2"), 6, 180.0)

	for item in itens.duplicate():
		if pos.distance_to(item.position) > item.raio:
			continue
		if item.perigoso:
			efeitos.faiscas(pos, Color("e2476b"), 24, 420.0)
			_perder("Cuidado com o cardo!")
			return
		_pontuar(1)
		efeitos.faiscas(item.position, Color("ffd968"), 10)
		$SomPolen.pitch_scale = randf_range(0.95, 1.1)
		$SomPolen.play()
		itens.erase(item)
		item.queue_free()

	for flor in flores:
		if flor == vagalume.flor and vagalume.tempo_voo < 0.25:
			continue
		if flor.viva() and pos.distance_to(flor.position) <= flor.raio + folga_pouso:
			_pousar(flor)
			return

	var metade := get_viewport_rect().size.y / 2.0
	if absf(pos.y - camera.position.y) > metade + 50.0 or vagalume.tempo_voo > 2.5:
		_perder("Perdeu o caminho!")


func _pousar(flor: Flor) -> void:
	var rapido := vagalume.girado < TAU
	vagalume.pousar(flor)
	flor.pulsar()
	_petalas_antes = flor.petalas_restantes()
	if flor.indice <= maior_indice:
		return
	# Sair antes de completar uma volta mantém a sequência.
	sequencia = sequencia + 1 if rapido else 0
	maior_indice = flor.indice
	var ganho := 1 + mini(sequencia / 3, 4)
	_pontuar(ganho)
	efeitos.texto(flor.position + Vector2(0, -flor.raio - 24.0), "+%d" % ganho, flor.cor.lightened(0.45))
	efeitos.faiscas(vagalume.position, flor.cor, 14)
	# As notas sobem numa escala pentatônica conforme a sequência.
	var escala := [0, 2, 4, 7, 9, 12, 14, 16, 19]
	$SomPouso.pitch_scale = pow(2.0, escala[mini(sequencia, escala.size() - 1)] / 12.0)
	$SomPouso.play()
	vagalume.giro_base = lerpf(giro_inicial, giro_maximo, _nivel(flor.indice))
	vagalume.mostrar_mira = flor.indice < flores_com_mira
	_atualizar_hud()


func _pontuar(valor: int) -> void:
	pontos += valor
	_atualizar_hud()


func _perder(motivo: String) -> void:
	fase = Fase.FIM
	_espera = 0.7
	_tremor = 16.0
	vagalume.cair()
	$SomFim.play()
	titulo.text = str(pontos)
	if pontos > recorde:
		recorde = pontos
		_salvar()
		rotulo_recorde.text = "Novo recorde!"
	else:
		rotulo_recorde.text = "Recorde: %d" % recorde
	mensagem.text = motivo + "\nToque para tentar de novo"
	_atualizar_hud()


func _nivel(indice: int) -> float:
	return clampf(indice / flores_ate_maximo, 0.0, 1.0)


# --- Caminho ---------------------------------------------------------------

func _completar_caminho() -> void:
	var topo := camera.position.y - get_viewport_rect().size.y
	while flores.back().position.y > topo:
		_criar_flor()


func _criar_flor() -> void:
	var indice := 0
	var pos := Vector2(LARGURA / 2.0, 0.0)
	var amplitude := 0.0
	if not flores.is_empty():
		var anterior: Flor = flores.back()
		indice = anterior.indice + 1
		var lado := 1.0 if randf() < 0.5 else -1.0
		var x := anterior.position.x + lado * randf_range(70.0, 250.0)
		if x < 180.0 or x > LARGURA - 180.0:
			x = anterior.position.x - (x - anterior.position.x)
		pos = Vector2(clampf(x, 180.0, LARGURA - 180.0), anterior.position.y - randf_range(370.0, 440.0))
		if indice >= flor_que_balanca and randf() < 0.4:
			amplitude = randf_range(30.0, 65.0)
	var nivel := _nivel(indice)
	var flor: Flor = cena_flor.instantiate()
	flor.preparar(indice, pos, lerpf(112.0, 84.0, nivel) + randf_range(-8.0, 8.0),
		lerpf(petalas_inicio, petalas_minimo, nivel), amplitude)
	mundo.add_child(flor)
	_surgir(flor)
	if indice > 0:
		_criar_itens(flores.back().position, pos, indice)
	flores.append(flor)


func _criar_itens(de: Vector2, ate: Vector2, indice: int) -> void:
	if indice >= primeiro_cardo and indice % 3 == 0:
		# O cardo fica ao lado do caminho, no lado com mais espaço.
		var perp := (ate - de).normalized().orthogonal()
		var meio := (de + ate) / 2.0
		if absf((meio + perp).x - LARGURA / 2.0) > absf((meio - perp).x - LARGURA / 2.0):
			perp = -perp
		_criar_item(meio + perp * 125.0, true)
	elif randf() < 0.6:
		for i in 3:
			_criar_item(de.lerp(ate, 0.42 + i * 0.09), false)


func _criar_item(pos: Vector2, perigoso: bool) -> void:
	var item := Item.new()
	item.position = pos
	item.perigoso = perigoso
	item.raio = 44.0 if perigoso else 48.0
	mundo.add_child(item)
	_surgir(item)
	itens.append(item)


func _surgir(no: Node2D) -> void:
	no.modulate.a = 0.0
	no.create_tween().tween_property(no, "modulate:a", 1.0, 0.35)


func _limpar_antigos() -> void:
	var limite := camera.position.y + get_viewport_rect().size.y
	while flores[0].position.y > limite and flores[0] != vagalume.flor:
		flores.pop_front().queue_free()
	while not itens.is_empty() and itens[0].position.y > limite:
		itens.pop_front().queue_free()


# --- Tela e som ------------------------------------------------------------

func _atualizar_hud() -> void:
	var jogando := fase == Fase.JOGANDO
	rotulo_pontos.visible = jogando
	rotulo_pontos.text = str(pontos)
	var mult := 1 + mini(sequencia / 3, 4)
	rotulo_sequencia.visible = jogando and mult > 1
	rotulo_sequencia.text = "Sequência  x%d" % mult
	titulo.visible = not jogando
	sombra.visible = fase == Fase.FIM
	mensagem.visible = not jogando
	rotulo_recorde.visible = not jogando


func _alternar_som() -> void:
	mudo = not mudo
	_aplicar_som()
	_salvar()


func _aplicar_som() -> void:
	AudioServer.set_bus_mute(0, mudo)
	botao_som.text = "Som: não" if mudo else "Som: sim"


func _salvar() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("jogo", "recorde", recorde)
	cfg.set_value("jogo", "mudo", mudo)
	cfg.save(ARQUIVO)
