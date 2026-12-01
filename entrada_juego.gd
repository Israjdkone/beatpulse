class_name EntradaJuego
extends Node

## Capa de entrada unificada: mouse, teclado y touch.
## Permite que varios jugadores compartan el mismo dispositivo (multijugador local)
## asignando a cada uno un conjunto de teclas y/o una zona de la pantalla.

signal toque_iniciado(id: int, pos: Vector2)
signal toque_movido(id: int, pos: Vector2)
signal toque_terminado(id: int)
signal tecla_pulsada(keycode: int)
signal boton_mouse_pulsado(button_index: int)

## Id reservado para el puntero del mouse (los dedos usan su index de touch).
const PUNTERO_MOUSE: int = -1
const MAX_DEDOS_ACTIVOS: int = 5

const TECLAS_J1: Array[int] = [KEY_Z, KEY_X]
const TECLAS_J2: Array[int] = [KEY_N, KEY_M]

static var instancia: EntradaJuego = null

## Jugadores activos. Cada entrada: {"id": int, "teclas": Array[int], "zona": Rect2}
## zona == Rect2() significa "sin restricción de zona".
var jugadores: Array = []

## Punteros activos: id -> {"pos": Vector2, "jugador": int, "presionado": bool}
var punteros: Dictionary = {}

var _contador_t: int = 0
var _dedo_cursor: int = -1
var _dedos_ignorados: Dictionary = {}
var _mouse_presionado: bool = false
var _mouse_pos: Vector2 = Vector2.ZERO
var diagnostico_ultimo_toque: String = "sin toque"
var _botones_mouse_presionados: Dictionary = {}
var _teclas_presionadas: Dictionary = {}
var bloqueada: bool = false
var usar_dedo_primario_como_cursor: bool = OS.has_feature("android")
var reproduciendo_replay: bool = false
var posicion_replay := Vector2.ZERO
var botones_replay := 0
var cursor_automatico_activo := false
var posicion_cursor_automatico := Vector2.ZERO

const META_EVENTO_VISUAL_REGISTRADO: StringName = &"beatpulse_visual_input_registered"
const META_EVENTO_REPLAY: StringName = &"beatpulse_replay_input"

func _enter_tree():
	instancia = self

func _ready():
	if usar_dedo_primario_como_cursor:
		_mouse_pos = get_viewport().get_visible_rect().size * 0.5

func _exit_tree():
	if instancia == self:
		instancia = null

func configurar_jugadores(lista: Array):
	jugadores = lista
	punteros.clear()
	_dedo_cursor = -1
	_dedos_ignorados.clear()
	_botones_mouse_presionados.clear()
	_mouse_presionado = false
	_teclas_presionadas.clear()

func establecer_bloqueada(valor: bool):
	bloqueada = valor
	if bloqueada:
		punteros.clear()
		_dedo_cursor = -1
		_dedos_ignorados.clear()
		_botones_mouse_presionados.clear()
		_mouse_presionado = false
		_teclas_presionadas.clear()

func limpiar():
	jugadores.clear()
	punteros.clear()
	_dedo_cursor = -1
	_dedos_ignorados.clear()
	_botones_mouse_presionados.clear()
	_teclas_presionadas.clear()
	_mouse_presionado = false

func jugador_de_punto(pos: Vector2) -> int:
	if jugadores.is_empty():
		return 0
	for j in jugadores:
		var zona: Rect2 = j["zona"]
		if zona.size == Vector2.ZERO or zona.has_point(pos):
			return int(j["id"])
	return -1

func teclas_de_jugador(id_jugador: int) -> Array:
	for j in jugadores:
		if int(j["id"]) == id_jugador:
			return j["teclas"]
	return []

func _input(event):
	if reproduciendo_replay and not event.has_meta(META_EVENTO_REPLAY):
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton:
			return
		if (
			event is InputEventMouseMotion
			and usar_dedo_primario_como_cursor
			and _dedo_cursor != -1
			and punteros.has(_dedo_cursor)
		):
			return
	registrar_evento_visual(event)
	if event is InputEventScreenTouch:
		diagnostico_ultimo_toque = (
			"touch %d %s pos=%s block=%s cursor=%d active=%d"
			% [
				event.index,
				"down" if event.pressed else "up",
				event.position,
				bloqueada,
				_dedo_cursor,
				punteros.size()
			]
		)
	if bloqueada:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _dedos_ignorados.has(event.index) or punteros.has(event.index):
				return
			if _cantidad_dedos_activos() >= MAX_DEDOS_ACTIVOS:
				_dedos_ignorados[event.index] = true
				return
			var jid := jugador_de_punto(event.position)
			if usar_dedo_primario_como_cursor and _dedo_cursor != -1:
				var jugador_cursor := jugador_de_puntero(_dedo_cursor)
				if jugador_cursor >= 0:
					jid = jugador_cursor
			if jid < 0:
				return
			_contador_t += 1
			punteros[event.index] = {
				"pos": event.position,
				"jugador": jid,
				"presionado": true,
				"t": _contador_t,
				"orden": _contador_t
			}
			if usar_dedo_primario_como_cursor and _dedo_cursor == -1:
				_dedo_cursor = event.index
				_mouse_pos = event.position
			diagnostico_ultimo_toque = (
				"registered %d cursor=%d pos=%s active=%d"
				% [event.index, _dedo_cursor, punteros[event.index]["pos"], punteros.size()]
			)
			toque_iniciado.emit(event.index, event.position)
		else:
			if _dedos_ignorados.erase(event.index):
				return
			if event.index == _dedo_cursor and punteros.has(event.index):
				_mouse_pos = punteros[event.index]["pos"]
			if punteros.has(event.index):
				punteros.erase(event.index)
			if event.index == _dedo_cursor:
				_dedo_cursor = _siguiente_dedo_cursor()
				if _dedo_cursor != -1:
					_mouse_pos = punteros[_dedo_cursor]["pos"]
			toque_terminado.emit(event.index)
	elif event is InputEventScreenDrag:
		if _dedos_ignorados.has(event.index):
			return
		if punteros.has(event.index):
			_contador_t += 1
			punteros[event.index]["pos"] = event.position
			punteros[event.index]["t"] = _contador_t
			if event.index == _dedo_cursor:
				_mouse_pos = event.position
			toque_movido.emit(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var habia_puntero_mouse = punteros.has(PUNTERO_MOUSE)
		if event.pressed:
			_botones_mouse_presionados[event.button_index] = true
		else:
			_botones_mouse_presionados.erase(event.button_index)
		_mouse_presionado = not _botones_mouse_presionados.is_empty()
		_mouse_pos = event.position
		if event.pressed:
			var jid = jugador_de_punto(event.position)
			if jid < 0:
				return
			_contador_t += 1
			punteros[PUNTERO_MOUSE] = {"pos": event.position, "jugador": jid, "presionado": true, "t": _contador_t}
			if not habia_puntero_mouse:
				toque_iniciado.emit(PUNTERO_MOUSE, event.position)
		elif not _mouse_presionado:
			punteros.erase(PUNTERO_MOUSE)
			toque_terminado.emit(PUNTERO_MOUSE)
		elif punteros.has(PUNTERO_MOUSE):
			_contador_t += 1
			punteros[PUNTERO_MOUSE]["pos"] = event.position
			punteros[PUNTERO_MOUSE]["t"] = _contador_t
	elif event is InputEventMouseMotion:
		_mouse_pos = event.position
		if punteros.has(PUNTERO_MOUSE):
			_contador_t += 1
			punteros[PUNTERO_MOUSE]["pos"] = event.position
			punteros[PUNTERO_MOUSE]["t"] = _contador_t
			toque_movido.emit(PUNTERO_MOUSE, event.position)
	elif event is InputEventKey:
		if event.echo:
			return
		var tecla_fisica := codigo_tecla_evento(event)
		if event.pressed:
			if tecla_fisica != KEY_NONE:
				_teclas_presionadas[tecla_fisica] = true
			if event.keycode != KEY_NONE:
				_teclas_presionadas[event.keycode] = true
		else:
			_teclas_presionadas.erase(tecla_fisica)
			_teclas_presionadas.erase(event.keycode)

func registrar_evento_visual(event: InputEvent):
	if event is InputEventKey:
		if not event.pressed:
			if event.has_meta(META_EVENTO_VISUAL_REGISTRADO):
				event.remove_meta(META_EVENTO_VISUAL_REGISTRADO)
			return
		if event.echo or event.has_meta(META_EVENTO_VISUAL_REGISTRADO):
			return
		var tecla_fisica := codigo_tecla_evento(event)
		if tecla_fisica != KEY_NONE:
			event.set_meta(META_EVENTO_VISUAL_REGISTRADO, true)
			tecla_pulsada.emit(tecla_fisica)
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if not event.pressed:
			if event.has_meta(META_EVENTO_VISUAL_REGISTRADO):
				event.remove_meta(META_EVENTO_VISUAL_REGISTRADO)
			return
		if event.has_meta(META_EVENTO_VISUAL_REGISTRADO):
			return
		event.set_meta(META_EVENTO_VISUAL_REGISTRADO, true)
		boton_mouse_pulsado.emit(event.button_index)

## Devuelve true si el jugador está presionando en algún lado.
func presionando(id_jugador: int) -> bool:
	if bloqueada:
		return false
	if reproduciendo_replay:
		return id_jugador == 0 and botones_replay != 0
	for p in punteros.values():
		if int(p["jugador"]) == id_jugador and bool(p["presionado"]):
			return true
	for k in teclas_de_jugador(id_jugador):
		if tecla_presionada(int(k)):
			return true
	return false

## Posición del puntero del jugador. Si no hay puntero activo, devuelve el mouse.
func posicion(id_jugador: int) -> Vector2:
	if reproduciendo_replay and id_jugador == 0:
		return posicion_replay
	if cursor_automatico_activo and id_jugador == 0:
		return posicion_cursor_automatico
	for p in punteros.values():
		if int(p["jugador"]) == id_jugador:
			return p["pos"]
	if id_jugador == 0:
		return _mouse_pos
	return Vector2(-99999.0, -99999.0)

## Posición de un puntero concreto (por índice de dedo / -1 para mouse).
func posicion_puntero(indice: int) -> Vector2:
	if punteros.has(indice):
		return punteros[indice]["pos"]
	return Vector2(-99999.0, -99999.0)

func jugador_de_puntero(indice: int) -> int:
	if punteros.has(indice):
		return int(punteros[indice]["jugador"])
	return -1

func puntero_activo(indice: int) -> bool:
	return punteros.has(indice)

func es_dedo_cursor(indice: int) -> bool:
	return usar_dedo_primario_como_cursor and _dedo_cursor != -1 and indice == _dedo_cursor and punteros.has(indice)

func indice_dedo_cursor() -> int:
	return _dedo_cursor if es_dedo_cursor(_dedo_cursor) else -1

func posicion_dedo_cursor() -> Vector2:
	if es_dedo_cursor(_dedo_cursor):
		return punteros[_dedo_cursor]["pos"]
	return Vector2(-99999.0, -99999.0)

func _siguiente_dedo_cursor() -> int:
	var siguiente := -1
	var orden_minimo := 2147483647
	for indice in punteros:
		if indice == PUNTERO_MOUSE:
			continue
		var orden := int(punteros[indice].get("orden", 0))
		if orden < orden_minimo:
			orden_minimo = orden
			siguiente = int(indice)
	return siguiente

## True si el evento corresponde a una tecla de algún jugador.
func es_tecla_de_juego(keycode: int) -> bool:
	for j in jugadores:
		if keycode in j["teclas"]:
			return true
	return false

func jugador_de_tecla(keycode: int) -> int:
	for j in jugadores:
		if keycode in j["teclas"]:
			return int(j["id"])
	return -1

## --- Utilidades para el cursor ---

## Posición del puntero más reciente (dedo o mouse). Útil para dibujar el cursor.
func posicion_ultimo_puntero() -> Vector2:
	if reproduciendo_replay:
		return posicion_replay
	if cursor_automatico_activo:
		return posicion_cursor_automatico
	if es_dedo_cursor(_dedo_cursor):
		return punteros[_dedo_cursor]["pos"]
	var mejor := Vector2(-99999.0, -99999.0)
	var mejor_t := -1
	for k in punteros.keys():
		var p = punteros[k]
		var t = int(p.get("t", 0))
		if t >= mejor_t:
			mejor_t = t
			mejor = p["pos"]
	if mejor_t < 0:
		return _mouse_pos
	return mejor

## True si hay al menos un dedo/mouse presionado.
func hay_presion() -> bool:
	if reproduciendo_replay:
		return not bloqueada and botones_replay != 0
	return not bloqueada and (not punteros.is_empty() or _mouse_presionado or not _teclas_presionadas.is_empty())

static func codigo_tecla_evento(event: InputEventKey) -> int:
	if event.physical_keycode != KEY_NONE:
		return event.physical_keycode
	return event.keycode

func jugador_de_evento_tecla(event: InputEventKey) -> int:
	var fisica := codigo_tecla_evento(event)
	var candidatos: Array[int] = [fisica]
	if event.keycode != KEY_NONE and event.keycode != fisica:
		candidatos.append(event.keycode)
	for j in jugadores:
		for tecla in j["teclas"]:
			if int(tecla) in candidatos or _mismo_nombre_tecla(int(tecla), fisica):
				return int(j["id"])
	return -1

func tecla_presionada(keycode: int) -> bool:
	if bloqueada:
		return false
	if _teclas_presionadas.has(keycode):
		return true
	for pulsada in _teclas_presionadas:
		if _mismo_nombre_tecla(int(pulsada), keycode):
			return true
	return false

static func _mismo_nombre_tecla(a: int, b: int) -> bool:
	if a == KEY_NONE or b == KEY_NONE:
		return false
	var nombre_a := OS.get_keycode_string(a)
	return nombre_a != "" and nombre_a == OS.get_keycode_string(b)

func boton_mouse_presionado(button_index: int) -> bool:
	return not bloqueada and _botones_mouse_presionados.has(button_index)

## Cantidad de punteros activos.
func cantidad_punteros() -> int:
	return punteros.size()


func _cantidad_dedos_activos() -> int:
	var total := 0
	for indice in punteros:
		if int(indice) != PUNTERO_MOUSE:
			total += 1
	return total
