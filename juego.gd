extends Node2D

var escena_nota = preload("res://nota.tscn")
const NotaScript = preload("res://nota.gd")
const RankingMgr = preload("res://ranking_manager.gd")
const VideoMgr = preload("res://video_manager.gd")
const EntradaMgr = preload("res://entrada_juego.gd")
const NetMgr = preload("res://net_manager.gd")
const PerfilMgr = preload("res://perfil_manager.gd")
const GraficoTiming = preload("res://grafico_timing.gd")
const BibliotecaPersonal = preload("res://biblioteca_personal.gd")
const ReplayMgr = preload("res://replay_beatpulse.gd")
const META_EVENTO_GRABADO_REPLAY: StringName = &"beatpulse_replay_recorded"
const TIEMPO_MINIMO_SKIP_INTRO: float = 1.0
const ESPERA_RESULTADOS_TRAS_ULTIMA_NOTA: float = 2.5
const FRACCION_AUDIO_CERCANA_AL_FINAL: float = 0.06
const UMBRAL_MAXIMO_AUDIO_CERCANO_AL_FINAL: float = 10.0
const INTERVALO_ACTUALIZACION_FPS_UI: float = 0.25
const INTERVALO_ACTUALIZACION_HUD_ENTRADA_USEC: int = 16667
const ALTURA_BARRA_SELECTOR_PC: float = 85.0
const DESPLAZAMIENTO_ACCIONES_SELECTOR_PC: float = 5.0
const DURACION_MINIMA_BREAK_SELECTION: float = 5.0
const DURACION_EVENTO_BREAK_SELECTION: float = 1.6
const DURACION_FADE_EVENTO_BREAK_SELECTION: float = 0.4
const DURACION_TRANSICION_DERROTA: float = 1.8
const VELOCIDAD_AUDIO_DERROTA: float = 0.4
const TEXTURA_SELECTION_PASS_DEFAULT: Texture2D = preload("res://assets/judgements/selection-pass.svg")
const TEXTURA_SELECTION_FAIL_DEFAULT: Texture2D = preload("res://assets/judgements/selection-fail.svg")
const TEXTURA_INDICADOR_GEKI = preload("res://assets/judgements/geki.png")
const TEXTURA_INDICADOR_KATU = preload("res://assets/judgements/katu.png")
const AndroidVideoPlayerScript = preload("res://android_video_player.gd")
const FollowPointsScript = preload("res://follow_points.gd")
const SHADER_FLASHLIGHT = preload("res://shaders/flashlight.gdshader")
const MOD_MULTIPLICADORES := {"EZ": 0.5, "HR": 1.06, "NF": 0.5, "SD": 1.0, "DT": 1.12, "HT": 0.3, "FL": 1.12, "PF": 1.0, "NC": 1.12, "RX": 1.0, "AP": 1.0, "SO": 0.9}
const MOD_NOMBRES := {"EZ": "Easy", "HR": "Hard Rock", "NF": "No Fail", "SD": "Sudden Death", "DT": "Double Time", "HT": "Half Time", "FL": "Flashlight", "PF": "Perfect", "NC": "Nightcore", "RX": "Relax (sin ranking)", "AP": "Autopilot (sin ranking)", "SO": "Spun Out"}
const MOD_INCOMPATIBLES := [
	["EZ", "HR"], ["NF", "SD"], ["NF", "PF"], ["SD", "PF"],
	["DT", "HT"], ["DT", "NC"], ["HT", "NC"],
	["RX", "AP"], ["RX", "SD"], ["RX", "PF"], ["AP", "SD"], ["AP", "PF"], ["AP", "SO"]
]
const MOD_ICONOS := {
	"EZ": "selection-mod-easy", "HR": "selection-mod-hardrock",
	"NF": "selection-mod-nofail", "SD": "selection-mod-suddendeath",
	"DT": "selection-mod-doubletime", "HT": "selection-mod-halftime",
	"HD": "selection-mod-hidden", "FL": "selection-mod-flashlight",
	"PF": "selection-mod-perfect", "NC": "selection-mod-nightcore",
	"RX": "selection-mod-relax", "AP": "selection-mod-relax2", "SO": "selection-mod-spunout"
}

@export_global_file("*.osz") var archivo_osz: String = ""

var notas_pendientes = []
var indice_nota_pendiente: int = 0
var escala_campo: float = 1.0
var margen_campo: Vector2 = Vector2.ZERO
var radio_escalado: float = 36.0
var tiempo_preempt: float = 1.0
var lead_in_mapa: float = 2.0
var tiempo_primer_objeto: float = 0.0
var rect_campo: Rect2 = Rect2()
var contenedor_notas: Node2D
var fondo_sprite: Sprite2D
var fondo_video_negro: ColorRect
var video_manager: VideoMgr
var video_player: VideoStreamPlayer
var video_player_nativo: VideoStreamPlayer
var video_player_android: Variant
var _plugin_android_archivos: Variant
var video_activo: bool = false
var video_ruta_zip_actual: String = ""
var video_archivo_actual: String = ""
var _aspecto_video_nativo_pendiente: bool = false
var _tiempo_reintento_aspecto_video: float = 0.0
var _tipo_importacion_android: String = ""
var _acceso_publico_almacenamiento_anterior: bool = false
var lbl_estado_almacenamiento: Label
var video_es_nativo: bool = false
var video_es_android: bool = false
var video_pendiente: Dictionary = {}
var video_fallido: Dictionary = {}
var _juego_esperando_video := false
var _video_espera_audio := false
var follow_points: FollowPointsScript
var lbl_estado_video: Label

var combo_actual: int = 0
var max_combo: int = 0
var puntuacion: int = 0
var conteo_300: int = 0
var conteo_100: int = 0
var conteo_50: int = 0
var conteo_miss: int = 0
var conteo_geki: int = 0
var conteo_katu_300: int = 0
var conteo_katu_100: int = 0
var resultados_por_combo_set: Dictionary = {}
var errores_timing := PackedFloat32Array()
var grafico_timing: GraficoTiming
var lbl_timing_resultados: Label
var btn_calibrar_timing: Button
var slider_offset_global: HSlider
var mods_activos: Dictionary = {}
var botones_mods: Dictionary = {}
var capa_flashlight: ColorRect
var tiempos_nightcore: Array[Dictionary] = []
var ultimo_pulso_nightcore := Vector2i(-1, -1)
var reproductores_nightcore: Dictionary = {}
var sonidos_nightcore_respaldo: Dictionary = {}
var autopilot_objetivo_id: int = 0
var autopilot_inicio := Vector2.ZERO
var autopilot_posicion := Vector2.ZERO
var autopilot_tiempo_inicio := 0.0
var autopilot_duracion := 0.0
var multiplicador_dificultad: float = 3.0
var overall_difficulty: float = 5.0
var hp_drain_rate: float = 5.0
var vida_actual: float = 100.0
var _reanimacion_online_usada: bool = false
var vida_hud_mostrada: float = 100.0
const SUAVIZADO_VIDA_HUD: float = 8.0
var periodos_descanso: Array[Vector2] = []
var periodos_sin_drenaje: Array[Vector2] = []
var drenaje_hp_por_segundo: float = 0.0
var derrota_pendiente: bool = false
var partida_perdida: bool = false
var tiempo_fin_ultima_nota: float = 0.0
var tiempo_fin_audio_mapa: float = 0.0
var tiempo_fin_mapa: float = 0.0
var esperar_fin_medios_natural: bool = false
var continuar_media_en_resultados: bool = false
var tiempo_jugado_seg: float = 0.0
var _tiempo_entrada_ultimo_frame: float = 0.0
var _tiempo_entrada_ultimo_usec: int = 0
var partida_terminada: bool = false
var total_objetos_mapa: int = 0
var objetos_resueltos: int = 0
var jugando: bool = false
var musica_iniciada: bool = false
var tiempo_espera: float = 0.0
var pausa_activa: bool = false
var pausa_por_foco: bool = false
var audio_reproduciendose_antes_pausa: bool = false
var video_reproduciendose_antes_pausa: bool = false
var offset_mapa_actual_ms: float = 0.0
var grabacion_replay: ReplayMgr
var botones_grabacion_replay := 0
var replay_rompio_combo := false
var replay_actual: Dictionary = {}
var replay_pendiente: Dictionary = {}
var indice_fotograma_replay := 0
var botones_anteriores_replay := 0
var procesando_fotograma_replay := false
var tiempo_fotograma_replay := 0.0
var mods_antes_replay: Array = []
var dialogo_replays: AcceptDialog
var lista_replays: VBoxContainer
var lbl_estado_replays: Label
var btn_mas_replays: Button
var dialogo_importar_replay: FileDialog
var dialogo_exportar_replay: FileDialog
var tema_dialogos: Theme
var replay_exportacion := PackedByteArray()
var replay_historial_clave := ""
var replay_historial_jugador := ""
var replay_siguiente := 0

var biblioteca_mapas = []
var biblioteca_personal := BibliotecaPersonal.new()
var cache_ids_biblioteca: Dictionary = {}
var filtro_colecciones: OptionButton
var filtro_ar: OptionButton
var btn_mapa_aleatorio: Button
var btn_favorito: Button
var btn_coleccion_mapa: Button
var btn_eliminar_coleccion: Button
var dialogo_coleccion: ConfirmationDialog
var campo_nombre_coleccion: LineEdit
var dialogo_borrar_coleccion: ConfirmationDialog
var coleccion_pendiente_borrado := ""
var indice_mapa_sel: int = -1
var indice_dif_sel: int = 0
var ruta_audio_preview: String = ""
var tiempo_preview_seg: float = 0.0
var retomar_preview: bool = false

var pool_hitsounds: Array[AudioStreamPlayer] = []
var idx_hitsound: int = 0
var hitsound_sintetico: AudioStreamWAV
var sonido_miss_sintetico: AudioStreamWAV
var reproductor_miss: AudioStreamPlayer
var sonido_derrota_sintetico: AudioStreamWAV
var sonido_menu_sintetico: AudioStreamWAV
var sonido_menu_atras_sintetico: AudioStreamWAV
var reproductor_sonido_menu: AudioStreamPlayer
var reproductor_derrota: AudioStreamPlayer
var volumen_musica_base_db: float = 0.0

var skin_manager: SkinManager
var cursor_osu: CursorOsu
var ranking_manager: RankingMgr
var perfil_manager: Node

var capa_ui: CanvasLayer
var hud_juego: Control
var lbl_hud_score: Label
var lbl_hud_acc: Label
var lbl_hud_tiempo: Label
var lbl_hud_combo: Label
var contenedor_evento_descanso: Control
var img_evento_descanso: TextureRect
var panel_evento_descanso: PanelContainer
var lbl_estado_evento_descanso: Label
var marcas_evento_descanso: Array[Label] = []
var tipo_evento_descanso: String = ""
var indice_proximo_evento_descanso: int = 0
var inicio_evento_descanso_actual: float = -1.0
var fin_evento_descanso_actual: float = -1.0
var ultimo_tiempo_evento_descanso: float = -1.0
var barra_vida: TextureProgressBar
var pista_barra_vida: Panel
var fondo_barra_vida: TextureRect
var marcador_barra_vida: TextureRect
var textura_solida_hud: ImageTexture
var offset_relleno_vida: Vector2 = Vector2(5.0, 16.0)
var ancho_relleno_vida: float = 300.0
var lbl_hud_tecla_1: Label
var lbl_hud_tecla_2: Label
var lbl_hud_mouse_izq: Label
var lbl_hud_mouse_der: Label
var pulsaciones_tecla_1: int = 0
var pulsaciones_tecla_2: int = 0
var pulsaciones_mouse_izq: int = 0
var pulsaciones_mouse_der: int = 0
var indicador_tecla_1_hasta_ms: int = 0
var indicador_tecla_2_hasta_ms: int = 0
var indicador_mouse_izq_hasta_ms: int = 0
var indicador_mouse_der_hasta_ms: int = 0

var panel_menu_principal: Control
var panel_opciones: Control
var temporizador_guardado_opciones: Timer
var guardado_opciones_pendiente: bool = false
var panel_pausa: Control
var fondo_pausa_skin: TextureRect
var fondo_pausa_respaldo: ColorRect
var panel_visual_pausa: PanelContainer
var estilo_panel_pausa_respaldo: StyleBoxFlat
var titulo_pausa: Label
var contenido_pausa: VBoxContainer
var skin_pausa_activa: bool = false
var lbl_mapa_pausa: Label
var btn_pausa_reanudar: Button
var btn_pausa_reintentar: Button
var btn_pausa_salir: Button
var panel_resultados: Control
var panel_derrota: Control
var fondo_derrota_skin: TextureRect
var fondo_derrota: ColorRect
var imagen_derrota_skin: TextureRect
var lbl_derrota: Label
var panel_ranking: Control
var panel_selector: Control
var btn_volver: Button
var btn_saltar_intro: Button
var lbl_fps: Label
var _tiempo_actualizacion_fps_ui: float = 0.0
var _proxima_actualizacion_hud_entrada_usec: int = 0
var lbl_preparate: Label
var lbl_titulo_sel: Label
var lbl_info_sel: Label
var fondo_menu_skin: TextureRect
var fondo_opciones_skin: TextureRect
var fondo_multijugador_skin: TextureRect
var panel_opciones_completo: PanelContainer
var panel_logo_beatpulse: PanelContainer
var panel_cabecera_selector: PanelContainer
var panel_record_selector: PanelContainer
var panel_lateral_selector: PanelContainer
var panel_lista_selector: PanelContainer
var panel_mods_selector: Control
var fondo_selector_skin: TextureRect
var ilustracion_selector_skin: TextureRect
var recorte_ilustracion_selector: Control
var btn_abrir_mods: Button
var avatar_perfil_selector: TextureRect
var lbl_perfil_selector: Label
var iconos_mods_selector: HBoxContainer
var lbl_resumen_mods: Label
var botones_menu_principal: Array[Button] = []
var botones_selector_estaticos: Array[Button] = []
var color_acento_selector: Color = Color(0.28, 0.65, 0.9)
var color_texto_activo_selector: Color = Color(0.92, 0.96, 1.0)
var color_texto_inactivo_selector: Color = Color(0.72, 0.79, 0.9)
var lbl_rango_personal_sel: Label
var lbl_score_personal_sel: Label
var lbl_precision_personal_sel: Label
var lbl_ranking_global_sel: Label
var avatares_ranking_mapa: VBoxContainer
var lbl_puesto_propio_selector: Label
var panel_acciones_selector: PanelContainer
var _etiquetas_ranking_global: Dictionary = {}
var lbl_conteo_mapas_sel: Label
var lbl_offset_mapa_sel: Label
var controles_offset_mapa: Control
var botones_offset_mapa: Array[Button] = []
var campo_busqueda_mapa: LineEdit
var lbl_skin_menu: Label
var lbl_logo_titulo: Label
var lbl_cancion_menu: Label
var btn_cancion_anterior_menu: Button
var btn_cancion_play_menu: Button
var btn_cancion_siguiente_menu: Button
var preview_menu_pausado: bool = false
var btn_tecla_juego_1: Button
var btn_tecla_juego_2: Button
var lbl_estado_teclas: Label
var indice_tecla_captura: int = -1
var boton_jugar: Button
var btn_mod_hidden: Button
var mod_hidden_activo: bool = false
var lista_canciones_vbox: VBoxContainer
var dialogo_archivo: FileDialog
var dialogo_skin: FileDialog
var ventana_osu: Control
var selector_skin: OptionButton
var selector_resolucion: OptionButton
var selector_fps: OptionButton
var selector_vsync: OptionButton

var lbl_res_titulo: Label
var lbl_res_rango: Label
var lbl_res_score: Label
var lbl_res_acc: Label
var lbl_res_combo: Label
var lbl_res_tiempo: Label
var lbl_res_conteos: Label
var lbl_res_subtitulo: Label
var lbl_res_envio_global: Label
var _clave_envio_resultado: String = ""
var lbl_res_etiqueta: Label
var img_res_titulo_skin: TextureRect
var img_res_rango: TextureRect
var img_res_accuracy_skin: TextureRect
var img_res_combo_skin: TextureRect
var lbl_res_accuracy_titulo: Label
var lbl_res_combo_titulo: Label
var panel_visual_resultados: PanelContainer
var barra_res_precision: ProgressBar
var img_res_hits: Array[TextureRect] = []
var lbl_res_hit_values: Array[Label] = []
var lbl_res_hit_percentages: Array[Label] = []
var lista_res_ranking: VBoxContainer
var seccion_resultados_online: VBoxContainer
var lbl_resultados_online_estado: Label
var lista_resultados_online: VBoxContainer
var fondo_resultados_skin: TextureRect
var fondo_resultados_sombra: ColorRect
var centro_resultados: CenterContainer
var acciones_fallo_skin: Control
var parche_continue_fallo: ColorRect
var btn_fallo_skin_reintentar: Button
var btn_fallo_skin_volver: Button
var btn_res_reintentar: Button
var btn_res_ranking: Button
var btn_res_volver: Button
var seccion_ranking_resultados: VBoxContainer

var lbl_rank_stats: Label
var lista_rank_vbox: VBoxContainer
var lista_ranking_servidor: VBoxContainer
var lbl_estado_ranking_servidor: Label
var btn_rank_modo_mapa: Button
var btn_rank_modo_todos: Button
var rank_ver_todos: bool = false

# --- Multijugador local / LAN ---
var entrada: Node
var red: Node
var panel_multijugador: Control
var lbl_mj_estado: Label
var lbl_mj_direccion: Label
var campo_mj_ip: LineEdit
var campo_mj_nombre_sala: LineEdit
var lista_mj_jugadores: VBoxContainer
var lista_mj_salones_publicas: VBoxContainer
var lista_usuarios_online_mj: VBoxContainer
var lbl_estado_usuarios_online_mj: Label
var lbl_mj_salones_estado: Label
var btn_mj_host: Button
var btn_mj_unir: Button
var btn_mj_salir: Button
var btn_mj_iniciar: Button
var historial_chat_mj: TextEdit
var campo_chat_mj: LineEdit
var btn_enviar_chat_mj: Button
var lbl_error_chat_mj: Label
var mensajes_chat_mj: Array[String] = []
var lbl_hud_mj: Label
var panel_hud_mj: PanelContainer
var lista_hud_mj: VBoxContainer
var lbl_hud_mj_titulo: Label
var lbl_mj_perfil: Label
var lbl_mj_mapa: Label
var btn_mj_volver_selector: Button
var panel_perfiles: Control
var lbl_cuenta_online: Label
var lbl_estado_cuenta: Label
var campo_cuenta_nombre: LineEdit
var campo_cuenta_clave: LineEdit
var campo_cuenta_recordar: CheckBox
var lista_perfiles_vbox: VBoxContainer
var lbl_perfil_menu: Label
var avatar_perfil_menu: TextureRect
var dialogo_foto: FileDialog
var _perfil_para_foto: String = ""
var modo_local: bool = false
var jugadores_locales: int = 1
var _mj_ultimo_envio: float = 0.0
var _mj_ultimo_score: int = -1
var _mj_ultimo_combo: int = -1
var _mj_ultima_acc: float = -1.0
var _mj_tiempo_inicio_ms: int = 0
var _mj_mapa_ya_cargado: bool = false
var _mj_esperando_inicio: bool = false
var _mj_mapa_pendiente: Dictionary = {}
var _mj_ultimo_refresco_hud: float = 0.0
var _seleccionando_mapa_mj: bool = false
var _perfiles_desde_multijugador: bool = false
var _mj_error_mapa: String = ""
var error_carga_mapa: String = ""

var colores_combo = [
	Color(0.20, 0.65, 1.00),
	Color(1.00, 0.35, 0.55),
	Color(0.30, 0.85, 0.45),
	Color(0.95, 0.65, 0.15)
]

func _ready():
	biblioteca_personal.cargar()
	_acceso_publico_almacenamiento_anterior = BeatpulseStorage.tiene_acceso_publico()
	for ruta_directorio in BeatpulseStorage.directorios_mapas():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ruta_directorio))
	forzar_horizontal()
	
	skin_manager = SkinManager.new()
	add_child(skin_manager)
	skin_manager.skin_cambiada.connect(aplicar_configuracion_visual)
	skin_manager.config_cambiada.connect(aplicar_configuracion_visual)
	NotaScript.asegurar_texturas_suaves()
	
	ranking_manager = RankingMgr.new()
	add_child(ranking_manager)
	
	perfil_manager = PerfilMgr.new()
	add_child(perfil_manager)
	perfil_manager.perfil_cambiado.connect(_on_perfil_cambiado)
	perfil_manager.perfiles_actualizados.connect(_refrescar_panel_perfiles)
	
	video_manager = VideoMgr.new()
	add_child(video_manager)
	video_manager.conversion_terminada.connect(_on_video_convertido)
	
	entrada = EntradaMgr.new()
	entrada.usar_dedo_primario_como_cursor = es_movil()
	add_child(entrada)
	entrada.tecla_pulsada.connect(_registrar_pulsacion_tecla)
	entrada.boton_mouse_pulsado.connect(_registrar_pulsacion_mouse)
	configurar_jugadores_locales(1)
	
	red = NetMgr.new()
	add_child(red)
	red.jugadores_cambiados.connect(_refrescar_panel_multijugador)
	red.estado_cambiado.connect(_refrescar_panel_multijugador)
	red.mensaje_sala.connect(_recibir_chat_mj)
	red.cuenta_cambiada.connect(_on_cuenta_cambiada)
	red.replay_respuesta.connect(_on_replay_respuesta)
	red.error_replay.connect(_mostrar_error_replay)
	red.salas_publicas_cambiadas.connect(_actualizar_lista_salones_publicas)
	red.ranking_global_recibido.connect(_on_ranking_global_recibido)
	red.ranking_global_actualizado.connect(_on_ranking_global_actualizado)
	red.error_ranking_global.connect(_on_error_ranking_global)
	red.ranking_general_recibido.connect(_on_ranking_general_recibido)
	red.error_ranking_general.connect(_on_error_ranking_general)
	red.presencia_cambiada.connect(_on_presencia_cambiada)
	red.error_presencia.connect(_on_error_presencia)
	red.puntajes_actualizados.connect(_refrescar_hud_multijugador)
	red.partida_preparar.connect(_on_red_partida_preparar)
	red.partida_iniciada.connect(_on_red_partida_iniciada)
	red.partida_cancelada.connect(_on_red_partida_cancelada)
	red.partida_terminada.connect(_on_red_partida_terminada)
	
	fondo_sprite = Sprite2D.new()
	fondo_sprite.z_index = -10
	fondo_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(fondo_sprite)

	fondo_video_negro = ColorRect.new()
	fondo_video_negro.color = Color.BLACK
	fondo_video_negro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_video_negro.z_index = -9
	fondo_video_negro.visible = false
	add_child(fondo_video_negro)
	
	video_player = video_manager.crear_reproductor()
	add_child(video_player)
	video_player_nativo = video_manager.crear_reproductor_nativo()
	add_child(video_player_nativo)
	if OS.has_feature("android"):
		video_player_android = AndroidVideoPlayerScript.new()
		video_player_android.video_error.connect(_on_android_video_error)
		add_child(video_player_android)
		_configurar_selector_archivos_android()
	
	follow_points = FollowPointsScript.new()
	follow_points.z_index = -1
	add_child(follow_points)
	contenedor_notas = Node2D.new()
	add_child(contenedor_notas)
	$Label.visible = false
	
	get_tree().root.size_changed.connect(calcular_area_4_3)
	crear_hitsound_sintetico()
	_crear_sonidos_nightcore()
	crear_sonidos_menu_sinteticos()
	crear_sonido_derrota_sintetico()
	calcular_area_4_3()
	tema_dialogos = Theme.new()
	get_tree().node_added.connect(_registrar_tema_dialogo)
	crear_interfaz_osu()
	lbl_estado_usuarios_online_mj.text = "Conectando al servidor..."
	red.iniciar_presencia(perfil_manager.id_activo)
	
	cursor_osu = CursorOsu.new()
	add_child(cursor_osu)
	
	aplicar_configuracion_visual()
	
	if archivo_osz != "":
		importar_paquetes_osz(PackedStringArray([ProjectSettings.globalize_path(archivo_osz)]))
		mostrar_selector_canciones()
	else:
		escanear_biblioteca()

func es_movil() -> bool:
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()

func forzar_horizontal():
	if not OS.has_feature("mobile"):
		return
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)

func configurar_jugadores_locales(_cantidad: int = 1):
	modo_local = false
	jugadores_locales = 1
	if entrada != null:
		var teclas_j1: Array[int] = [EntradaMgr.TECLAS_J1[0], EntradaMgr.TECLAS_J1[1]]
		if skin_manager != null:
			teclas_j1 = [skin_manager.tecla_juego_1, skin_manager.tecla_juego_2]
		entrada.configurar_jugadores([{"id": 0, "teclas": teclas_j1, "zona": Rect2()}])
	if panel_hud_mj != null:
		panel_hud_mj.visible = false

func crear_hitsound_sintetico():
	var freq_muestreo = 44100
	var muestras = int(freq_muestreo * 0.045)
	var datos = PackedByteArray()
	datos.resize(muestras * 2)
	for i in range(muestras):
		var t = float(i) / float(freq_muestreo)
		var env = exp(-t * 95.0)
		var onda = sin(TAU * (180.0 + 520.0 * exp(-t * 140.0)) * t) * env
		var valor = int(clamp(onda, -1.0, 1.0) * 24000.0)
		datos.encode_s16(i * 2, valor)
		
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = freq_muestreo
	wav.data = datos
	hitsound_sintetico = wav
	
	for i in range(4):
		var p = AudioStreamPlayer.new()
		p.stream = hitsound_sintetico
		p.volume_db = -4.0
		add_child(p)
		pool_hitsounds.append(p)
	sonido_miss_sintetico = _crear_tono_menu_sintetico(220.0)
	reproductor_miss = AudioStreamPlayer.new()
	reproductor_miss.name = "AudioMiss"
	add_child(reproductor_miss)

func crear_sonidos_menu_sinteticos():
	sonido_menu_sintetico = _crear_tono_menu_sintetico(880.0)
	sonido_menu_atras_sintetico = _crear_tono_menu_sintetico(560.0)
	reproductor_sonido_menu = AudioStreamPlayer.new()
	reproductor_sonido_menu.name = "AudioMenu"
	reproductor_sonido_menu.stream = sonido_menu_sintetico
	add_child(reproductor_sonido_menu)

func _crear_tono_menu_sintetico(frecuencia: float) -> AudioStreamWAV:
	var frecuencia_muestreo := 44100
	var muestras := int(frecuencia_muestreo * 0.045)
	var datos := PackedByteArray()
	datos.resize(muestras * 2)
	for i in range(muestras):
		var tiempo := float(i) / float(frecuencia_muestreo)
		var envolvente := exp(-tiempo * 78.0)
		var onda := sin(TAU * frecuencia * tiempo) * envolvente
		datos.encode_s16(i * 2, int(onda * 7200.0))
	var sonido := AudioStreamWAV.new()
	sonido.format = AudioStreamWAV.FORMAT_16_BITS
	sonido.mix_rate = frecuencia_muestreo
	sonido.data = datos
	return sonido

func crear_sonido_derrota_sintetico():
	var frecuencia_muestreo = 44100
	var duracion = 0.9
	var muestras = int(frecuencia_muestreo * duracion)
	var datos = PackedByteArray()
	datos.resize(muestras * 2)
	for i in range(muestras):
		var t = float(i) / float(frecuencia_muestreo)
		var progreso = t / duracion
		var frecuencia = 520.0 - 390.0 * progreso
		var fase = TAU * (520.0 * t - 390.0 * t * t / (2.0 * duracion))
		var envolvente = pow(1.0 - progreso, 1.4) * exp(-t * 1.8)
		var onda = sin(fase) * envolvente
		var valor = int(clamp(onda, -1.0, 1.0) * 22000.0)
		datos.encode_s16(i * 2, valor)

	sonido_derrota_sintetico = AudioStreamWAV.new()
	sonido_derrota_sintetico.format = AudioStreamWAV.FORMAT_16_BITS
	sonido_derrota_sintetico.mix_rate = frecuencia_muestreo
	sonido_derrota_sintetico.data = datos
	reproductor_derrota = AudioStreamPlayer.new()
	reproductor_derrota.name = "AudioDerrota"
	reproductor_derrota.stream = sonido_derrota_sintetico
	add_child(reproductor_derrota)

func aplicar_configuracion_visual():
	if skin_manager == null:
		return
	if OS.has_feature("android") and Engine.has_singleton("BeatpulseVideo"):
		var plugin_android = Engine.get_singleton("BeatpulseVideo")
		if plugin_android.has_method("requestHighestDisplayRefreshRate"):
			plugin_android.requestHighestDisplayRefreshRate()
	_aplicar_skin_barra_vida()
	_mostrar_evento_descanso(tipo_evento_descanso)
	_aplicar_skin_panel_pausa()
	_aplicar_skin_animacion_derrota()
	_aplicar_skin_panel_resultados(partida_perdida)
	_aplicar_skin_selector()
	_aplicar_opacidad_fondo()
	if lbl_fps != null:
		lbl_fps.visible = skin_manager.mostrar_fps
	colores_combo = skin_manager.colores_combo.duplicate()
	
	var stream_hs: AudioStream = skin_manager.hitsound_normal if skin_manager.hitsound_normal != null else hitsound_sintetico
	for p in pool_hitsounds:
		p.stream = stream_hs
	if reproductor_miss != null:
		reproductor_miss.stream = skin_manager.sonido_combo_roto if skin_manager.sonido_combo_roto != null else sonido_miss_sintetico
	if reproductor_sonido_menu != null:
		reproductor_sonido_menu.stream = (
			skin_manager.menu_hit
			if skin_manager.menu_hit != null
			else sonido_menu_sintetico
		)
	if reproductor_derrota != null:
		reproductor_derrota.stream = skin_manager.failsound if skin_manager.failsound != null else sonido_derrota_sintetico
	_actualizar_volumen_efectos()
	_actualizar_volumen_musica()
	
	if lbl_skin_menu != null:
		lbl_skin_menu.text = "Skin activa: %s" % skin_manager.skin_activa
	queue_redraw()

func _aplicar_opacidad_fondo():
	if skin_manager == null:
		return
	var brillo = clampf(1.0 - skin_manager.opacidad_fondo, 0.0, 1.0)
	var color = Color(brillo, brillo, brillo, 1.0)
	if fondo_sprite != null:
		fondo_sprite.modulate = color
	if video_player != null:
		video_player.modulate = color
	if video_player_nativo != null:
		video_player_nativo.modulate = color
	if video_player_android != null:
		video_player_android.modulate = color

func _actualizar_volumen_musica():
	if skin_manager == null:
		return
	volumen_musica_base_db = (
		-80.0
		if skin_manager.volumen_musica <= 0.01
		else linear_to_db(skin_manager.volumen_musica)
	)
	$AudioStreamPlayer.volume_db = volumen_musica_base_db

func _actualizar_volumen_efectos():
	if skin_manager == null:
		return
	var volumen_db = (
		-80.0
		if skin_manager.volumen_efectos <= 0.01
		else linear_to_db(skin_manager.volumen_efectos)
	)
	for reproductor in pool_hitsounds:
		reproductor.volume_db = volumen_db
	if reproductor_miss != null:
		reproductor_miss.volume_db = volumen_db
	if reproductor_sonido_menu != null:
		reproductor_sonido_menu.volume_db = volumen_db
	if reproductor_derrota != null:
		reproductor_derrota.volume_db = volumen_db

func _reproducir_sonido_menu(es_atras: bool = false, categoria: String = "menu") -> void:
	if reproductor_sonido_menu == null or skin_manager == null:
		return
	var sonido_skin: AudioStream
	if es_atras:
		sonido_skin = skin_manager.menu_back
	else:
		match categoria:
			"mapa":
				sonido_skin = skin_manager.menu_expand
			"dificultad":
				sonido_skin = skin_manager.menu_difficulty
			"confirmar":
				sonido_skin = skin_manager.menu_confirm
			_:
				sonido_skin = skin_manager.menu_hit
	if sonido_skin == null:
		sonido_skin = (
			skin_manager.menu_hit
			if not es_atras
			else null
		)
	if sonido_skin == null:
		sonido_skin = sonido_menu_atras_sintetico if es_atras else sonido_menu_sintetico
	if sonido_skin == null:
		return
	reproductor_sonido_menu.stream = sonido_skin
	reproductor_sonido_menu.stop()
	reproductor_sonido_menu.play()

func _sonido_opcion_menu_seleccionada(_indice: int) -> void:
	_reproducir_sonido_menu(false, "confirmar")

func _conectar_sonidos_interfaz():
	for panel in [panel_selector, panel_opciones, panel_multijugador]:
		if panel == null:
			continue
		for nodo in panel.find_children("*", "Button", true, false):
			if not nodo is OptionButton:
				_conectar_sonido_boton(nodo as Button)
		for nodo in panel.find_children("*", "OptionButton", true, false):
			var opcion := nodo as OptionButton
			opcion.item_selected.connect(_sonido_opcion_menu_seleccionada)

func _conectar_sonido_boton(boton: Button) -> void:
	if boton == null:
		return
	var es_atras := (
		boton.name in [
			"CerrarOpciones",
			"VolverMenuSelector",
			"VolverSalaMultijugador",
			"BtnVolverMenuMJ"
		]
		or boton.text.contains("Volver")
		or boton.text.begins_with("←")
	)
	var categoria := "menu"
	if boton.name.begins_with("CancionMapa_"):
		categoria = "mapa"
	elif boton.name.begins_with("Dificultad_"):
		categoria = "dificultad"
	boton.pressed.connect(_reproducir_sonido_menu.bind(es_atras, categoria))

func _aplicar_skin_selector():
	if skin_manager == null:
		return

	color_acento_selector = skin_manager.color_menu_glow
	if color_acento_selector.get_luminance() < 0.18:
		color_acento_selector = color_acento_selector.lightened(0.28)
	_actualizar_tema_dialogos()
	color_texto_activo_selector = _color_texto_selector_legible(
		skin_manager.color_song_select_active_text,
		Color(0.94, 0.97, 1.0)
	)
	color_texto_inactivo_selector = _color_texto_selector_legible(
		skin_manager.color_song_select_inactive_text,
		Color(0.76, 0.82, 0.92)
	)
	_aplicar_skin_menu()
	_aplicar_skin_opciones()

	var borde_acento = Color(
		color_acento_selector.r,
		color_acento_selector.g,
		color_acento_selector.b,
		0.72
	)
	if fondo_selector_skin != null:
		fondo_selector_skin.texture = _obtener_textura_skin("menu-background")
		_actualizar_fondo_selector()
	if ilustracion_selector_skin != null:
		var datos_modo := _obtener_datos_textura_skin("selection-mode")
		var textura_modo := datos_modo.get("tex") as Texture2D
		var escala_hd := 0.5 if datos_modo.get("hd", false) else 1.0
		var tamano_modo := Vector2(textura_modo.get_size()) * escala_hd if textura_modo != null else Vector2.ZERO
		ilustracion_selector_skin.texture = textura_modo
		ilustracion_selector_skin.visible = not es_movil() and tamano_modo.x > 300.0 and tamano_modo.y > 300.0
		_actualizar_layout_selector()
	if panel_cabecera_selector != null:
		var textura_cabecera := _obtener_textura_skin("songselect-top")
		var estilo_cabecera: StyleBox = (
			_estilo_selector_skin(textura_cabecera, 10.0) if textura_cabecera != null
			else crear_estilo_tarjeta(Color(0.018, 0.032, 0.055, 0.84), borde_acento)
		)
		if not es_movil():
			estilo_cabecera.set_content_margin_all(2.0)
		panel_cabecera_selector.add_theme_stylebox_override("panel", estilo_cabecera)
	if panel_acciones_selector != null:
		var textura_acciones := _obtener_textura_skin("songselect-bottom")
		var estilo_acciones: StyleBox = (
			_estilo_selector_skin(textura_acciones, 0.0) if textura_acciones != null
			else (StyleBoxEmpty.new() if es_movil() else crear_estilo_tarjeta(Color(0.018, 0.025, 0.04, 0.95), Color.TRANSPARENT))
		)
		if not es_movil():
			estilo_acciones.set_content_margin_all(0.0)
		panel_acciones_selector.add_theme_stylebox_override("panel", estilo_acciones)
	if panel_lista_selector != null:
		panel_lista_selector.add_theme_stylebox_override(
			"panel",
			StyleBoxEmpty.new()
			if not es_movil() and _obtener_textura_skin("menu-button-background") != null
			else crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.42), borde_acento)
		)
	if campo_busqueda_mapa != null:
		var estilo_busqueda := StyleBoxFlat.new()
		estilo_busqueda.bg_color = Color(0.025, 0.04, 0.065, 0.96)
		estilo_busqueda.border_color = Color(
			color_acento_selector.r,
			color_acento_selector.g,
			color_acento_selector.b,
			0.55
		)
		estilo_busqueda.set_border_width_all(1)
		estilo_busqueda.set_corner_radius_all(7)
		estilo_busqueda.content_margin_left = 10.0
		estilo_busqueda.content_margin_right = 10.0
		estilo_busqueda.content_margin_top = 7.0 if es_movil() else 3.0
		estilo_busqueda.content_margin_bottom = 7.0 if es_movil() else 3.0
		var estilo_busqueda_foco: StyleBoxFlat = estilo_busqueda.duplicate()
		estilo_busqueda_foco.border_color = borde_acento
		estilo_busqueda_foco.set_border_width_all(2)
		campo_busqueda_mapa.add_theme_stylebox_override("normal", estilo_busqueda)
		campo_busqueda_mapa.add_theme_stylebox_override("focus", estilo_busqueda_foco)
		campo_busqueda_mapa.add_theme_color_override("font_color", color_texto_activo_selector)
		campo_busqueda_mapa.add_theme_color_override(
			"font_placeholder_color", color_texto_inactivo_selector
		)
		campo_busqueda_mapa.add_theme_color_override("caret_color", color_acento_selector)
	if panel_record_selector != null:
		panel_record_selector.add_theme_stylebox_override(
			"panel",
			crear_estilo_tarjeta(
				Color(0.018, 0.03, 0.05, 0.45) if not es_movil() else Color(0.035, 0.06, 0.095, 0.64),
				Color.TRANSPARENT if not es_movil() else Color(color_acento_selector.r, color_acento_selector.g, color_acento_selector.b, 0.4)
			)
		)
	if panel_lateral_selector != null:
		panel_lateral_selector.add_theme_stylebox_override(
			"panel",
			crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.42), Color.TRANSPARENT) if not es_movil()
			else crear_estilo_tarjeta(Color(0.025, 0.04, 0.065, 0.4), borde_acento)
		)

	if lbl_titulo_sel != null:
		lbl_titulo_sel.modulate = color_texto_activo_selector
	if lbl_info_sel != null:
		lbl_info_sel.modulate = color_texto_inactivo_selector
	if lbl_offset_mapa_sel != null:
		lbl_offset_mapa_sel.modulate = color_texto_inactivo_selector
	if lbl_conteo_mapas_sel != null:
		lbl_conteo_mapas_sel.modulate = color_acento_selector.lightened(0.2)
	if panel_selector != null:
		var titulo_biblioteca = panel_selector.find_child("TituloBibliotecaMapas", true, false) as Label
		if titulo_biblioteca != null:
			titulo_biblioteca.modulate = color_texto_activo_selector
		var titulo_mods = panel_selector.find_child("TituloModsSelector", true, false) as Label
		if titulo_mods != null:
			titulo_mods.modulate = color_acento_selector.lightened(0.2)
	if panel_mods_selector != null:
		var titulo_panel_mods := panel_mods_selector.find_child("TituloPanelMods", true, false) as Label
		if titulo_panel_mods != null:
			titulo_panel_mods.modulate = color_acento_selector.lightened(0.2)
		var tarjeta_mods := panel_mods_selector.find_child("PanelModsOpciones", true, false) as PanelContainer
		if tarjeta_mods != null:
			tarjeta_mods.add_theme_stylebox_override(
				"panel",
				crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.98), borde_acento)
			)

	var color_boton_jugar = color_acento_selector
	if color_boton_jugar.get_luminance() > 0.5:
		color_boton_jugar = color_boton_jugar.darkened(0.55)
	for boton in botones_selector_estaticos:
		if not is_instance_valid(boton):
			continue
		if boton == boton_jugar:
			_estilizar_boton_menu(boton, color_boton_jugar, 18)
		else:
			_estilizar_boton_superficie_skin(boton, 14)
	if panel_selector != null and not es_movil():
		for boton in [
			filtro_colecciones,
			filtro_ar,
			panel_selector.find_child("AbrirGestionBiblioteca", true, false) as Button
		]:
			if boton == null:
				continue
			boton.add_theme_font_size_override("font_size", 12)
			for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
				var estilo := boton.get_theme_stylebox(estado).duplicate() as StyleBoxFlat
				estilo.content_margin_top = 3
				estilo.content_margin_bottom = 3
				estilo.content_margin_left = 8
				estilo.content_margin_right = 8
				boton.add_theme_stylebox_override(estado, estilo)
		_aplicar_icono_selector(panel_selector.find_child("VolverMenuSelector", true, false) as Button, "menu-back")
		_aplicar_icono_selector(btn_abrir_mods, "selection-mods")
		_aplicar_icono_selector(btn_mapa_aleatorio, "selection-random")
		_aplicar_icono_selector(panel_selector.find_child("OpcionesSelector", true, false) as Button, "selection-options")
		var boton_ranking := panel_selector.find_child("RankingSelector", true, false) as Button
		if boton_ranking != null:
			boton_ranking.custom_minimum_size = Vector2(42, 42)
			boton_ranking.alignment = HORIZONTAL_ALIGNMENT_CENTER
			for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
				var estilo_ranking := boton_ranking.get_theme_stylebox(estado).duplicate() as StyleBoxFlat
				estilo_ranking.set_corner_radius_all(24)
				estilo_ranking.set_border_width_all(2)
				estilo_ranking.set_content_margin_all(0)
				estilo_ranking.border_color = Color(0.82, 0.87, 0.93, 0.9)
				boton_ranking.add_theme_stylebox_override(estado, estilo_ranking)
		var marco_avatar := panel_selector.find_child("MarcoAvatarSelector", true, false) as PanelContainer
		if marco_avatar != null:
			var estilo_avatar := marco_avatar.get_theme_stylebox("panel") as StyleBoxFlat
			if estilo_avatar != null:
				estilo_avatar.border_color = color_acento_selector
		var grupo_acciones := panel_selector.find_child("GrupoAccionesSelector", true, false) as PanelContainer
		if grupo_acciones != null:
			var estilo_grupo := grupo_acciones.get_theme_stylebox("panel") as StyleBoxFlat
			if estilo_grupo != null:
				estilo_grupo.border_color = Color(color_acento_selector.r, color_acento_selector.g, color_acento_selector.b, 0.6)
				var grupo_completo := (
					_obtener_textura_skin("selection-mods") != null
					and _obtener_textura_skin("selection-random") != null
					and _obtener_textura_skin("selection-options") != null
				)
				estilo_grupo.set_expand_margin(SIDE_TOP, -8 if grupo_completo else 0)
				estilo_grupo.set_expand_margin(SIDE_BOTTOM, -8 if grupo_completo else 0)
		boton_jugar.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if panel_mods_selector != null:
		_aplicar_estilo_botones_skin(panel_mods_selector)
		for etiqueta in panel_mods_selector.find_children("TituloCategoriaMods", "Label", true, false):
			etiqueta.modulate = color_acento_selector.lightened(0.2)
		var vacio := panel_mods_selector.find_child("SinModsEspeciales", true, false) as Label
		if vacio != null:
			vacio.modulate = color_texto_inactivo_selector
	_actualizar_boton_mod_hidden()
	if not es_movil():
		for codigo in botones_mods:
			_aplicar_icono_mod(botones_mods[codigo], codigo)
	_actualizar_resumen_mods()

	if lista_canciones_vbox != null:
		construir_lista_visual()
	_aplicar_skin_multijugador()

func _aplicar_skin_menu():
	if fondo_menu_skin != null:
		fondo_menu_skin.texture = _obtener_textura_skin("menu-background")
		_actualizar_fondo_selector()
	if panel_logo_beatpulse != null:
		var borde := Color(color_acento_selector.r, color_acento_selector.g, color_acento_selector.b, 0.78)
		panel_logo_beatpulse.add_theme_stylebox_override(
			"panel",
			crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.82), borde)
		)
	for boton in botones_menu_principal:
		if not is_instance_valid(boton):
			continue
		if boton.text.contains("Jugar solo"):
			var color_boton := color_acento_selector
			if color_boton.get_luminance() > 0.5:
				color_boton = color_boton.darkened(0.55)
			_estilizar_boton_menu(boton, color_boton, 16)
		else:
			_estilizar_boton_superficie_skin(boton, 16)
	if lbl_logo_titulo != null:
		lbl_logo_titulo.modulate = color_texto_activo_selector
	if panel_menu_principal != null:
		var marca := panel_menu_principal.find_child("MarcaBeatpulse", true, false) as Label
		if marca != null:
			marca.modulate = color_texto_activo_selector
	if lbl_skin_menu != null:
		lbl_skin_menu.modulate = color_texto_inactivo_selector

func _aplicar_skin_opciones():
	if fondo_opciones_skin != null:
		fondo_opciones_skin.texture = _obtener_textura_skin("menu-background")
		fondo_opciones_skin.visible = fondo_opciones_skin.texture != null
	if panel_opciones_completo != null:
		panel_opciones_completo.add_theme_stylebox_override(
			"panel",
			crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.78), Color(
				color_acento_selector.r,
				color_acento_selector.g,
				color_acento_selector.b,
				0.72
			))
		)
	if panel_opciones != null:
		_aplicar_estilo_botones_skin(panel_opciones)

func _actualizar_layout_selector() -> void:
	if panel_selector == null:
		return
	var ancho := panel_selector.size.x
	if ancho <= 0.0:
		ancho = get_viewport_rect().size.x
	var columnas := panel_selector.find_child("ColumnasSelector", true, false) as BoxContainer
	var margen := panel_selector.find_child("MargenSelector", true, false) as MarginContainer
	var cabecera := panel_selector.find_child("ContenidoCabeceraMapa", true, false) as BoxContainer
	var barra_busqueda := panel_selector.find_child("BarraBusquedaBiblioteca", true, false) as BoxContainer
	var margen_lista := panel_selector.find_child("MargenListaCancionesSelector", true, false) as MarginContainer
	if columnas != null:
		columnas.vertical = ancho < 760.0
		columnas.add_theme_constant_override("separation", 12 if ancho < 980.0 else 16)
	if margen != null:
		var padding := 14 if ancho < 760.0 else (28 if es_movil() else 12)
		margen.add_theme_constant_override("margin_left", padding)
		margen.add_theme_constant_override("margin_right", padding)
		margen.add_theme_constant_override("margin_top", (16 if ancho < 760.0 else 22) if es_movil() else 0)
		margen.add_theme_constant_override("margin_bottom", 28 if es_movil() else 100)
	if cabecera != null:
		cabecera.vertical = ancho < (680.0 if es_movil() else 900.0)
	if barra_busqueda != null:
		barra_busqueda.vertical = not es_movil() or ancho < 1150.0
		if not es_movil():
			barra_busqueda.custom_minimum_size.x = 480.0 if ancho >= 1100.0 else 0.0
	if panel_record_selector != null:
		panel_record_selector.visible = ancho >= 720.0
		panel_record_selector.custom_minimum_size.x = 270.0 if ancho >= 980.0 else 220.0
	if panel_lateral_selector != null:
		panel_lateral_selector.custom_minimum_size.x = (
			0.0 if ancho < 760.0 else (250.0 if ancho < 980.0 else 320.0)
		)
		panel_lateral_selector.size_flags_vertical = (
			Control.SIZE_SHRINK_BEGIN if ancho < 760.0 else Control.SIZE_EXPAND_FILL
		)
	if panel_lista_selector != null:
		panel_lista_selector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if margen_lista != null:
		var espacio_central := roundi(minf(ancho * 0.16, 200.0)) if not es_movil() and ancho >= 1100.0 else 0
		margen_lista.add_theme_constant_override("margin_left", espacio_central)
		margen_lista.add_theme_constant_override("margin_right", 0)
	if recorte_ilustracion_selector != null:
		recorte_ilustracion_selector.visible = ancho >= 1100.0 and ilustracion_selector_skin.visible
	_actualizar_ilustracion_selector()

func _actualizar_ilustracion_selector() -> void:
	if ilustracion_selector_skin == null or not ilustracion_selector_skin.visible or panel_selector == null:
		return
	var datos := _obtener_datos_textura_skin("selection-mode")
	var escala_hd := 0.5 if datos.get("hd", false) else 1.0
	var escala := panel_selector.size.y / 768.0
	var tamano := Vector2(ilustracion_selector_skin.texture.get_size()) * escala_hd * escala
	recorte_ilustracion_selector.size = Vector2(minf(panel_selector.size.x * 0.3, 300.0 * escala), 350.0 * escala)
	recorte_ilustracion_selector.position = panel_selector.size - recorte_ilustracion_selector.size
	ilustracion_selector_skin.position = Vector2(panel_selector.size.x - tamano.x, panel_selector.size.y - tamano.y) - recorte_ilustracion_selector.position
	ilustracion_selector_skin.size = tamano

func _aplicar_icono_selector(boton: Button, clave: String) -> void:
	if boton == null:
		return
	var textura := _obtener_textura_skin(clave)
	var alto_barra := ALTURA_BARRA_SELECTOR_PC
	var ancho_natural := alto_barra * textura.get_width() / maxi(textura.get_height(), 1) if textura != null else 0.0
	_asignar_imagen_boton_skin(boton, textura)
	if clave == "menu-back":
		boton.text = "" if textura != null else "← Menú"
		boton.tooltip_text = "Volver al menú"
		boton.custom_minimum_size = Vector2(clampf(ancho_natural, 150.0, 300.0), alto_barra) if textura != null else Vector2(120, 52)
	elif clave == "selection-mods":
		boton.tooltip_text = "Modificadores"
		boton.custom_minimum_size = Vector2(clampf(ancho_natural, 56.0, 120.0), alto_barra) if textura != null else Vector2(70, 52)
	elif clave == "selection-options":
		boton.text = "" if textura != null else "Opciones"
		boton.tooltip_text = "Opciones"
		boton.custom_minimum_size = Vector2(clampf(ancho_natural, 56.0, 120.0), alto_barra) if textura != null else Vector2(90, 52)
	elif clave == "selection-random":
		boton.text = "" if textura != null else "Aleatorio"
		boton.tooltip_text = "Elegir una dificultad al azar entre los resultados"
		boton.custom_minimum_size = Vector2(clampf(ancho_natural, 56.0, 120.0), alto_barra) if textura != null else Vector2(90, 52)
	if textura != null:
		for estado in ["normal", "pressed", "disabled"]:
			boton.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
		var resaltado := StyleBoxFlat.new()
		resaltado.bg_color = Color(1.0, 1.0, 1.0, 0.1)
		resaltado.set_corner_radius_all(8)
		boton.add_theme_stylebox_override("hover", resaltado)
		boton.add_theme_stylebox_override("focus", resaltado)

func _asignar_imagen_boton_skin(boton: Button, textura: Texture2D) -> void:
	var imagen := boton.get_node_or_null("ImagenBotonSkin") as TextureRect
	if imagen == null:
		imagen = TextureRect.new()
		imagen.name = "ImagenBotonSkin"
		imagen.set_anchors_preset(Control.PRESET_FULL_RECT)
		imagen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		imagen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		imagen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		imagen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		boton.add_child(imagen)
	imagen.texture = textura
	imagen.visible = textura != null
	boton.icon = null

func _estilo_selector_skin(textura: Texture2D, margen: float) -> StyleBoxTexture:
	var estilo := StyleBoxTexture.new()
	estilo.texture = textura
	estilo.set_content_margin_all(margen)
	return estilo

func _anadir_miniatura_selector(boton: Button, textura: Texture2D) -> void:
	var miniatura := TextureRect.new()
	miniatura.name = "MiniaturaMapa"
	miniatura.texture = textura
	miniatura.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	miniatura.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	miniatura.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	miniatura.mouse_filter = Control.MOUSE_FILTER_IGNORE
	miniatura.anchor_bottom = 1.0
	miniatura.offset_left = 5.0
	miniatura.offset_right = 81.0
	miniatura.offset_top = 4.0
	miniatura.offset_bottom = -4.0
	boton.add_child(miniatura)

func _registrar_tema_dialogo(nodo: Node) -> void:
	if nodo is AcceptDialog and is_ancestor_of(nodo):
		nodo.theme = tema_dialogos

func _actualizar_tema_dialogos() -> void:
	if tema_dialogos == null:
		return
	var borde := Color(color_acento_selector.r, color_acento_selector.g, color_acento_selector.b, 0.75)
	var panel := crear_estilo_tarjeta(Color(0.025, 0.04, 0.075, 1.0), borde)
	panel.set_corner_radius_all(12)
	panel.set_content_margin_all(18)
	tema_dialogos.set_stylebox("panel", "AcceptDialog", panel)
	var marco := crear_estilo_tarjeta(Color(0.035, 0.06, 0.1, 1.0), borde)
	marco.content_margin_left = 10
	marco.content_margin_top = 28
	marco.content_margin_right = 10
	marco.content_margin_bottom = 8
	marco.expand_margin_left = 8
	marco.expand_margin_top = 32
	marco.expand_margin_right = 8
	marco.expand_margin_bottom = 6
	tema_dialogos.set_stylebox("embedded_border", "Window", marco)
	tema_dialogos.set_stylebox("embedded_unfocused_border", "Window", marco)
	tema_dialogos.set_color("title_color", "Window", Color(0.9, 0.96, 1.0))
	var normal := crear_estilo_tarjeta(Color(0.045, 0.07, 0.115, 1.0), borde.darkened(0.35))
	normal.set_border_width_all(1)
	normal.set_content_margin_all(9)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = normal.bg_color.lerp(color_acento_selector, 0.2)
	hover.border_color = borde
	var pressed: StyleBoxFlat = hover.duplicate()
	pressed.bg_color = normal.bg_color.lerp(color_acento_selector, 0.32)
	var foco := StyleBoxFlat.new()
	foco.bg_color = Color.TRANSPARENT
	foco.border_color = borde
	foco.set_border_width_all(2)
	foco.set_corner_radius_all(8)
	tema_dialogos.set_stylebox("normal", "Button", normal)
	tema_dialogos.set_stylebox("hover", "Button", hover)
	tema_dialogos.set_stylebox("pressed", "Button", pressed)
	tema_dialogos.set_stylebox("disabled", "Button", normal)
	tema_dialogos.set_stylebox("focus", "Button", foco)
	tema_dialogos.set_color("font_color", "Button", Color(0.93, 0.97, 1.0))
	tema_dialogos.set_color("font_disabled_color", "Button", Color(0.48, 0.56, 0.66))
	var campo: StyleBoxFlat = normal.duplicate()
	campo.bg_color = Color(0.015, 0.025, 0.05, 1.0)
	campo.content_margin_left = 12.0
	campo.content_margin_right = 12.0
	tema_dialogos.set_stylebox("normal", "LineEdit", campo)
	tema_dialogos.set_stylebox("focus", "LineEdit", foco)
	tema_dialogos.set_color("font_color", "LineEdit", Color(0.95, 0.98, 1.0))
	tema_dialogos.set_color("font_placeholder_color", "LineEdit", Color(0.58, 0.68, 0.8))
	tema_dialogos.set_color("caret_color", "LineEdit", color_acento_selector.lightened(0.2))
	tema_dialogos.set_color("font_color", "Label", Color(0.88, 0.93, 1.0))

func _aplicar_estilo_botones_skin(nodo: Node):
	for hijo in nodo.get_children():
		if hijo is Button:
			_estilizar_boton_superficie_skin(hijo, 14)
		elif hijo is HSlider:
			var pista := StyleBoxFlat.new()
			pista.bg_color = Color(0.05, 0.075, 0.11, 0.96)
			pista.set_corner_radius_all(4)
			var progreso := StyleBoxFlat.new()
			progreso.bg_color = color_acento_selector
			progreso.set_corner_radius_all(4)
			hijo.add_theme_stylebox_override("slider", pista)
			hijo.add_theme_stylebox_override("grabber_area", progreso)
			hijo.add_theme_stylebox_override("grabber_area_highlight", progreso)
		_aplicar_estilo_botones_skin(hijo)

func _estilizar_boton_superficie_skin(boton: Button, tam_fuente: int = 14):
	var superficie := Color(0.035, 0.05, 0.075, 0.95)
	_estilizar_boton_menu(boton, superficie, tam_fuente)
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		var estilo := StyleBoxFlat.new()
		estilo.bg_color = superficie
		estilo.set_border_width_all(1)
		estilo.border_color = Color(
			color_acento_selector.r,
			color_acento_selector.g,
			color_acento_selector.b,
			0.8 if estado == "focus" else 0.42
		)
		estilo.set_corner_radius_all(10)
		estilo.set_content_margin_all(12)
		estilo.border_width_left = 3
		if estado == "hover":
			estilo.bg_color = superficie.lerp(color_acento_selector, 0.1)
		elif estado == "pressed":
			estilo.bg_color = superficie.lerp(color_acento_selector, 0.17)
		boton.add_theme_stylebox_override(estado, estilo)
	boton.add_theme_color_override("font_color", color_texto_activo_selector)
	boton.add_theme_color_override("font_disabled_color", color_texto_inactivo_selector)

func _on_busqueda_mapa_cambiada(_texto: String):
	construir_lista_visual()

func _id_mapa_biblioteca(mapa: Dictionary) -> String:
	var dificultades: Array = mapa.get("dificultades", [])
	if dificultades.is_empty():
		return ""
	var ruta := str(mapa.get("ruta", ""))
	var archivo := str(dificultades[0].get("archivo", ""))
	var clave_cache := ruta + "\n" + archivo
	if not cache_ids_biblioteca.has(clave_cache):
		var id := _clave_global_dificultad(mapa, dificultades[0])
		if id.is_empty():
			push_warning("No se pudo identificar el mapa para la biblioteca personal: %s" % ruta)
		cache_ids_biblioteca[clave_cache] = id
	return str(cache_ids_biblioteca[clave_cache])

func _filtro_coleccion_actual() -> String:
	if filtro_colecciones == null or filtro_colecciones.selected < 0:
		return "todos"
	return str(filtro_colecciones.get_selected_metadata())

func _refrescar_filtro_colecciones(seleccion: String = "") -> void:
	if filtro_colecciones == null:
		return
	if seleccion.is_empty():
		seleccion = _filtro_coleccion_actual()
	filtro_colecciones.clear()
	filtro_colecciones.add_item("Todos los mapas")
	filtro_colecciones.set_item_metadata(0, "todos")
	filtro_colecciones.add_item("Favoritos")
	filtro_colecciones.set_item_metadata(1, "favoritos")
	var nombres := biblioteca_personal.colecciones.keys()
	nombres.sort()
	for nombre in nombres:
		filtro_colecciones.add_item("Colección: %s" % nombre)
		filtro_colecciones.set_item_metadata(filtro_colecciones.item_count - 1, "coleccion:" + str(nombre))
	filtro_colecciones.select(0)
	for indice in range(filtro_colecciones.item_count):
		if str(filtro_colecciones.get_item_metadata(indice)) == seleccion:
			filtro_colecciones.select(indice)
			break
	_refrescar_acciones_biblioteca()

func _on_filtro_biblioteca(_indice: int) -> void:
	_refrescar_acciones_biblioteca()
	construir_lista_visual()

func _refrescar_acciones_biblioteca() -> void:
	if btn_favorito == null:
		return
	var hay_mapa := indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size()
	var id := _id_mapa_biblioteca(biblioteca_mapas[indice_mapa_sel]) if hay_mapa else ""
	btn_favorito.disabled = id.is_empty()
	btn_favorito.text = "Quitar de favoritos" if biblioteca_personal.favoritos.has(id) else "Añadir a favoritos"
	var filtro := _filtro_coleccion_actual()
	var nombre := filtro.trim_prefix("coleccion:") if filtro.begins_with("coleccion:") else ""
	var existe := biblioteca_personal.colecciones.has(nombre)
	btn_coleccion_mapa.disabled = id.is_empty() or not existe
	btn_eliminar_coleccion.disabled = not existe
	btn_coleccion_mapa.text = (
		"Quitar de colección"
		if existe and biblioteca_personal.colecciones[nombre].has(id)
		else "Añadir a colección"
	)

func _guardar_biblioteca_personal() -> void:
	if biblioteca_personal.guardar() != OK:
		_avisar("No se pudo guardar la biblioteca personal. Los cambios podrían perderse al cerrar.")

func _alternar_favorito() -> void:
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		return
	var id := _id_mapa_biblioteca(biblioteca_mapas[indice_mapa_sel])
	if id.is_empty():
		_avisar("No se pudo identificar el mapa seleccionado.")
		return
	if biblioteca_personal.favoritos.has(id):
		biblioteca_personal.favoritos.erase(id)
	else:
		biblioteca_personal.favoritos.append(id)
	_guardar_biblioteca_personal()
	_refrescar_acciones_biblioteca()
	construir_lista_visual()

func _crear_coleccion() -> void:
	var nombre := campo_nombre_coleccion.text.strip_edges()
	if nombre.is_empty() or biblioteca_personal.colecciones.has(nombre):
		_avisar("Escribe un nombre nuevo para la colección.")
		return
	biblioteca_personal.colecciones[nombre] = []
	_guardar_biblioteca_personal()
	campo_nombre_coleccion.clear()
	_refrescar_filtro_colecciones("coleccion:" + nombre)
	construir_lista_visual()

func _alternar_mapa_coleccion() -> void:
	var filtro := _filtro_coleccion_actual()
	if not filtro.begins_with("coleccion:") or indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		return
	var nombre := filtro.trim_prefix("coleccion:")
	if not biblioteca_personal.colecciones.has(nombre):
		return
	var id := _id_mapa_biblioteca(biblioteca_mapas[indice_mapa_sel])
	if id.is_empty():
		_avisar("No se pudo identificar el mapa seleccionado.")
		return
	var mapas: Array = biblioteca_personal.colecciones[nombre]
	if mapas.has(id):
		mapas.erase(id)
	else:
		mapas.append(id)
	_guardar_biblioteca_personal()
	_refrescar_acciones_biblioteca()
	construir_lista_visual()

func _confirmar_borrado_coleccion() -> void:
	var filtro := _filtro_coleccion_actual()
	if not filtro.begins_with("coleccion:"):
		return
	coleccion_pendiente_borrado = filtro.trim_prefix("coleccion:")
	dialogo_borrar_coleccion.dialog_text = "Eliminar «%s» no borra los mapas. ¿Continuar?" % coleccion_pendiente_borrado
	dialogo_borrar_coleccion.popup_centered()

func _borrar_coleccion() -> void:
	if not biblioteca_personal.colecciones.has(coleccion_pendiente_borrado):
		return
	biblioteca_personal.colecciones.erase(coleccion_pendiente_borrado)
	coleccion_pendiente_borrado = ""
	_guardar_biblioteca_personal()
	_refrescar_filtro_colecciones("todos")
	construir_lista_visual()

func _pasa_filtro_ar(dificultad: Dictionary) -> bool:
	var ar := float(dificultad.get("ar", 5.0))
	match filtro_ar.selected if filtro_ar != null else 0:
		1: return ar < 4.0
		2: return ar >= 4.0 and ar < 7.0
		3: return ar >= 7.0 and ar < 9.0
		4: return ar >= 9.0
	return true

func _mapa_pasa_filtros(mapa: Dictionary, texto: String) -> bool:
	var filtro := _filtro_coleccion_actual()
	if filtro != "todos":
		var id := _id_mapa_biblioteca(mapa)
		if id.is_empty():
			return false
		if filtro == "favoritos" and not biblioteca_personal.favoritos.has(id):
			return false
		if filtro.begins_with("coleccion:"):
			var coleccion: Array = biblioteca_personal.colecciones.get(filtro.trim_prefix("coleccion:"), [])
			if not coleccion.has(id):
				return false
	var coincide_nombre := ("%s %s %s" % [mapa.get("titulo", ""), mapa.get("artista", ""), mapa.get("creador", "")]).to_lower().contains(texto)
	for dificultad in mapa.get("dificultades", []):
		if _pasa_filtro_ar(dificultad) and (texto.is_empty() or coincide_nombre or str(dificultad.get("version", "")).to_lower().contains(texto)):
			return true
	return false

func _seleccionar_mapa_aleatorio() -> void:
	var texto := campo_busqueda_mapa.text.strip_edges().to_lower()
	var opciones: Array[Vector2i] = []
	for i in range(biblioteca_mapas.size()):
		var mapa: Dictionary = biblioteca_mapas[i]
		if not _mapa_pasa_filtros(mapa, texto):
			continue
		var coincide_mapa := ("%s %s %s" % [
			mapa.get("titulo", ""), mapa.get("artista", ""), mapa.get("creador", "")
		]).to_lower().contains(texto)
		var dificultades: Array = mapa.get("dificultades", [])
		for j in range(dificultades.size()):
			var dificultad: Dictionary = dificultades[j]
			if _pasa_filtro_ar(dificultad) and (
				texto.is_empty() or coincide_mapa or str(dificultad.get("version", "")).to_lower().contains(texto)
			):
				opciones.append(Vector2i(i, j))
	if opciones.is_empty():
		_avisar("No hay dificultades que coincidan con los filtros.")
		return
	if opciones.size() > 1:
		opciones.erase(Vector2i(indice_mapa_sel, indice_dif_sel))
	var elegida := opciones[randi_range(0, opciones.size() - 1)]
	seleccionar_cancion(elegida.x, elegida.y)

func _alternar_mod_hidden():
	if btn_mod_hidden == null:
		return
	mod_hidden_activo = btn_mod_hidden.button_pressed
	_actualizar_boton_mod_hidden()

func _actualizar_boton_mod_hidden():
	if btn_mod_hidden == null:
		return
	btn_mod_hidden.button_pressed = mod_hidden_activo
	btn_mod_hidden.text = "HIDDEN  ·  ACTIVADO" if mod_hidden_activo else "HIDDEN  ·  DESACTIVADO"
	if mod_hidden_activo:
		var color_boton := color_acento_selector
		if color_boton.get_luminance() > 0.5:
			color_boton = color_boton.darkened(0.55)
		_estilizar_boton_menu(btn_mod_hidden, color_boton, 14)
	else:
		_estilizar_boton_superficie_skin(btn_mod_hidden, 14)
	if not es_movil():
		_aplicar_icono_mod(btn_mod_hidden, "HD")
	_actualizar_resumen_mods()

func _aplicar_icono_mod(boton: Button, codigo: String) -> void:
	var textura := _obtener_textura_skin(MOD_ICONOS[codigo])
	_asignar_imagen_boton_skin(boton, textura)
	boton.tooltip_text = "Hidden" if codigo == "HD" else str(MOD_NOMBRES[codigo])
	if textura != null:
		boton.text = ""
	else:
		boton.text = codigo
	boton.custom_minimum_size = Vector2(88, 70)
	boton.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

func _alternar_mod(codigo: String, activo: bool) -> void:
	if not MOD_MULTIPLICADORES.has(codigo):
		return
	if activo:
		mods_activos[codigo] = true
		for pareja in MOD_INCOMPATIBLES:
			if codigo not in pareja:
				continue
			var opuesto: String = pareja[1] if pareja[0] == codigo else pareja[0]
			mods_activos.erase(opuesto)
			if botones_mods.has(opuesto):
				botones_mods[opuesto].set_pressed_no_signal(false)
	else:
		mods_activos.erase(codigo)
	_actualizar_resumen_mods()

func _lista_mods_activos() -> Array[String]:
	var lista: Array[String] = []
	for codigo in ["EZ", "HR", "NF", "SD", "DT", "HT", "FL", "PF", "NC", "RX", "AP", "SO"]:
		if mods_activos.has(codigo):
			lista.append(codigo)
	if mod_hidden_activo:
		lista.append("HD")
	return lista

func _cambiar_mod_boton(activo: bool, codigo: String) -> void:
	_alternar_mod(codigo, activo)

func _aplicar_mods_sala(codigos: Variant) -> bool:
	if not codigos is Array:
		return false
	var recibidos: Dictionary = {}
	for codigo in codigos:
		if not codigo is String or (codigo != "HD" and not MOD_MULTIPLICADORES.has(codigo)) or recibidos.has(codigo):
			return false
		recibidos[codigo] = true
	for pareja in MOD_INCOMPATIBLES:
		if recibidos.has(pareja[0]) and recibidos.has(pareja[1]):
			return false
	mods_activos.clear()
	mod_hidden_activo = recibidos.has("HD")
	for codigo in MOD_MULTIPLICADORES:
		if recibidos.has(codigo):
			mods_activos[codigo] = true
		if botones_mods.has(codigo):
			botones_mods[codigo].set_pressed_no_signal(recibidos.has(codigo))
	_actualizar_boton_mod_hidden()
	return true

func _actualizar_resumen_mods() -> void:
	var lista := _lista_mods_activos()
	var cantidad := lista.size()
	if lbl_resumen_mods != null:
		if es_movil():
			lbl_resumen_mods.text = "%d modificador%s activo%s" % [cantidad, "" if cantidad == 1 else "es", "" if cantidad == 1 else "s"] if cantidad > 0 else "Sin modificadores activos"
		elif mods_activos.has("RX") or mods_activos.has("AP"):
			lbl_resumen_mods.text = "%s  ·  práctica sin ranking" % ", ".join(lista)
		else:
			lbl_resumen_mods.text = "%s  ·  puntuación x%.2f" % [
				", ".join(lista) if cantidad > 0 else "Sin modificadores activos",
				_multiplicador_mods()
			]
	if not es_movil():
		for codigo in botones_mods:
			var imagen := botones_mods[codigo].get_node_or_null("ImagenBotonSkin") as TextureRect
			if imagen != null:
				imagen.modulate = Color.WHITE if mods_activos.has(codigo) else Color(0.55, 0.55, 0.55)
		if btn_mod_hidden != null:
			var imagen_hidden := btn_mod_hidden.get_node_or_null("ImagenBotonSkin") as TextureRect
			if imagen_hidden != null:
				imagen_hidden.modulate = Color.WHITE if mod_hidden_activo else Color(0.55, 0.55, 0.55)
	if btn_abrir_mods != null:
		if es_movil():
			btn_abrir_mods.text = "MODS  ·  %d ACTIVO%s" % [cantidad, "" if cantidad == 1 else "S"] if cantidad > 0 else "MODS  ·  SIN MODS"
		else:
			var imagen_mods := btn_abrir_mods.get_node_or_null("ImagenBotonSkin") as TextureRect
			btn_abrir_mods.text = "" if imagen_mods != null and imagen_mods.texture != null else "MODS"
		btn_abrir_mods.tooltip_text = "Modificadores: %s" % (", ".join(lista) if cantidad > 0 else "ninguno")
	_actualizar_iconos_mods()

func _actualizar_iconos_mods() -> void:
	if iconos_mods_selector == null:
		return
	for hijo in iconos_mods_selector.get_children():
		iconos_mods_selector.remove_child(hijo)
		hijo.queue_free()
	for codigo in _lista_mods_activos():
		var textura := _obtener_textura_skin(MOD_ICONOS[codigo])
		if textura != null:
			var icono := TextureRect.new()
			icono.name = "ModActivo" + codigo
			icono.texture = textura
			icono.custom_minimum_size = Vector2(32, 32)
			icono.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icono.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icono.tooltip_text = codigo
			iconos_mods_selector.add_child(icono)
		else:
			var etiqueta := Label.new()
			etiqueta.name = "ModActivo" + codigo
			etiqueta.text = codigo
			etiqueta.tooltip_text = codigo
			iconos_mods_selector.add_child(etiqueta)

func _velocidad_mapa() -> float:
	return 1.5 if mods_activos.has("DT") or mods_activos.has("NC") else (0.75 if mods_activos.has("HT") else 1.0)

func _multiplicador_mods() -> float:
	var multiplicador := 1.06 if mod_hidden_activo else 1.0
	for codigo in mods_activos:
		multiplicador *= float(MOD_MULTIPLICADORES[codigo])
	return multiplicador

func _alternar_panel_mods():
	if panel_mods_selector == null:
		return
	panel_mods_selector.visible = not panel_mods_selector.visible
	if panel_mods_selector.visible:
		var cerrar := panel_mods_selector.find_child("CerrarPanelMods", true, false) as Button
		if cerrar != null:
			cerrar.grab_focus()

func _crear_panel_mods_selector():
	panel_mods_selector = Control.new()
	panel_mods_selector.name = "PanelOpcionesMods"
	panel_mods_selector.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_mods_selector.z_index = 20
	panel_mods_selector.visible = false
	panel_selector.add_child(panel_mods_selector)

	var velo := ColorRect.new()
	velo.name = "VeloMods"
	velo.color = Color(0.004, 0.008, 0.02, 0.74)
	velo.set_anchors_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_STOP
	panel_mods_selector.add_child(velo)

	var centrador := CenterContainer.new()
	centrador.set_anchors_preset(Control.PRESET_FULL_RECT)
	centrador.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_mods_selector.add_child(centrador)

	var tarjeta := PanelContainer.new()
	tarjeta.name = "PanelModsOpciones"
	tarjeta.custom_minimum_size = Vector2(460, 270)
	tarjeta.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.98), Color(
			color_acento_selector.r,
			color_acento_selector.g,
			color_acento_selector.b,
			0.72
		))
	)
	centrador.add_child(tarjeta)

	var contenido := VBoxContainer.new()
	contenido.add_theme_constant_override("separation", 8 if not es_movil() else 14)
	tarjeta.add_child(contenido)

	var cabecera := HBoxContainer.new()
	cabecera.add_theme_constant_override("separation", 8)
	contenido.add_child(cabecera)

	var titulo := Label.new()
	titulo.name = "TituloPanelMods"
	titulo.text = "MODIFICADORES"
	titulo.add_theme_font_size_override("font_size", 21)
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titulo.modulate = color_texto_activo_selector
	cabecera.add_child(titulo)

	var cerrar := Button.new()
	cerrar.name = "CerrarPanelMods"
	cerrar.text = "Cerrar"
	cerrar.custom_minimum_size = Vector2(78, 34)
	cerrar.pressed.connect(func(): panel_mods_selector.visible = false)
	cabecera.add_child(cerrar)

	var descripcion := Label.new()
	descripcion.text = "Activa los modificadores de juego para esta partida."
	descripcion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	descripcion.add_theme_font_size_override("font_size", 13)
	descripcion.modulate = color_texto_inactivo_selector
	contenido.add_child(descripcion)
	contenido.add_child(HSeparator.new())

	var etiqueta_categoria := Label.new()
	etiqueta_categoria.text = "VISIBILIDAD"
	etiqueta_categoria.add_theme_font_size_override("font_size", 11)
	etiqueta_categoria.modulate = color_acento_selector.lightened(0.2)
	contenido.add_child(etiqueta_categoria)

	btn_mod_hidden = Button.new()
	btn_mod_hidden.name = "ModHiddenToggle"
	btn_mod_hidden.toggle_mode = true
	btn_mod_hidden.custom_minimum_size.y = 44
	btn_mod_hidden.tooltip_text = "Desvanece las notas antes del golpe. Multiplicador de puntuación x1.06."
	btn_mod_hidden.pressed.connect(_alternar_mod_hidden)
	contenido.add_child(btn_mod_hidden)

	var descripcion_hidden := Label.new()
	descripcion_hidden.text = "Hidden: las notas se desvanecen al acercarse al momento de golpe."
	descripcion_hidden.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	descripcion_hidden.add_theme_font_size_override("font_size", 12)
	descripcion_hidden.modulate = color_texto_inactivo_selector
	contenido.add_child(descripcion_hidden)

	var grid_mods := GridContainer.new()
	grid_mods.columns = 2
	grid_mods.add_theme_constant_override("h_separation", 6)
	grid_mods.add_theme_constant_override("v_separation", 4)
	var categorias: Dictionary = {}
	if not es_movil():
		descripcion.visible = false
		descripcion_hidden.visible = false
		etiqueta_categoria.visible = false
		for datos in [
			["Ayuda", "AYUDA · REDUCE LA DIFICULTAD"],
			["Dificultad", "DIFICULTAD · AUMENTA EL DESAFÍO"],
			["Especiales", "ESPECIALES"]
		]:
			var categoria := VBoxContainer.new()
			categoria.name = "CategoriaMods" + datos[0]
			categoria.add_theme_constant_override("separation", 3)
			contenido.add_child(categoria)
			var etiqueta := Label.new()
			etiqueta.name = "TituloCategoriaMods"
			etiqueta.text = datos[1]
			etiqueta.add_theme_font_size_override("font_size", 12)
			etiqueta.modulate = color_acento_selector.lightened(0.2)
			categoria.add_child(etiqueta)
			var fila := GridContainer.new()
			fila.name = "FilaMods" + datos[0]
			fila.columns = 4
			fila.add_theme_constant_override("h_separation", 6)
			fila.add_theme_constant_override("v_separation", 6)
			categoria.add_child(fila)
			categorias[datos[0]] = fila
	else:
		contenido.add_child(grid_mods)
	var codigos := ["EZ", "HR", "NF", "SD", "DT", "HT"]
	if not es_movil():
		codigos.append_array(["PF", "NC", "FL", "RX", "AP", "SO"])
	for codigo in codigos:
		var boton := Button.new()
		boton.name = "Mod" + codigo
		boton.toggle_mode = true
		boton.text = "%s  ·  %s" % [codigo, MOD_NOMBRES[codigo]]
		boton.button_pressed = mods_activos.has(codigo)
		boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		boton.toggled.connect(_cambiar_mod_boton.bind(codigo))
		botones_mods[codigo] = boton
		if es_movil():
			grid_mods.add_child(boton)
		else:
			var categoria: String = "Ayuda" if codigo in ["EZ", "NF", "HT"] else ("Especiales" if codigo in ["RX", "AP", "SO"] else "Dificultad")
			categorias[categoria].add_child(boton)
	if not es_movil():
		btn_mod_hidden.reparent(categorias["Dificultad"])
		grid_mods.free()

	lbl_resumen_mods = Label.new()
	lbl_resumen_mods.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_resumen_mods.add_theme_font_size_override("font_size", 11)
	lbl_resumen_mods.modulate = color_texto_inactivo_selector
	contenido.add_child(lbl_resumen_mods)
	_actualizar_boton_mod_hidden()

func _color_texto_selector_legible(color: Color, respaldo: Color) -> Color:
	if color.get_luminance() < 0.3:
		return color.lerp(respaldo, 0.78)
	return color

func reproducir_hitsound():
	if pool_hitsounds.is_empty():
		return
	pool_hitsounds[idx_hitsound].play()
	idx_hitsound = (idx_hitsound + 1) % pool_hitsounds.size()

func _crear_sonidos_nightcore() -> void:
	for tipo in ["kick", "clap", "finish", "hat"]:
		var duracion := 0.14 if tipo == "kick" else (0.11 if tipo == "clap" else 0.35)
		var muestras := PackedByteArray()
		var cantidad := int(22050.0 * duracion)
		muestras.resize(cantidad * 2)
		for i in range(cantidad):
			var t := float(i) / 22050.0
			var ruido := sin(float(i) * 12.9898) * sin(float(i) * 78.233)
			var valor := sin(TAU * (80.0 * t - 120.0 * t * t)) if tipo == "kick" else ruido
			var envolvente := exp(-t * (28.0 if tipo == "kick" else (40.0 if tipo == "clap" else 12.0)))
			muestras.encode_s16(i * 2, int(clampf(valor * envolvente * 0.45, -1.0, 1.0) * 32767.0))
		var audio := AudioStreamWAV.new()
		audio.format = AudioStreamWAV.FORMAT_16_BITS
		audio.mix_rate = 22050
		audio.data = muestras
		sonidos_nightcore_respaldo[tipo] = audio
		var reproductor := AudioStreamPlayer.new()
		add_child(reproductor)
		reproductores_nightcore[tipo] = reproductor

func _actualizar_nightcore(tiempo: float) -> void:
	if not mods_activos.has("NC") or not musica_iniciada or tiempos_nightcore.is_empty():
		return
	var indice := -1
	for i in range(tiempos_nightcore.size()):
		if tiempo < float(tiempos_nightcore[i]["inicio"]):
			break
		indice = i
	if indice < 0:
		return
	var timing: Dictionary = tiempos_nightcore[indice]
	var subdivision := floori((tiempo - float(timing["inicio"])) * 2.0 / float(timing["duracion"]))
	var clave := Vector2i(indice, subdivision)
	if clave == ultimo_pulso_nightcore:
		return
	ultimo_pulso_nightcore = clave
	if subdivision % 2 != 0:
		_reproducir_sonido_nightcore("hat")
		return
	var pulso := subdivision / 2
	var compas := maxi(1, int(timing["compas"]))
	var tipo := "kick" if pulso % compas % 2 == 0 else "clap"
	_reproducir_sonido_nightcore(tipo)
	if pulso % (compas * 4) == 0:
		_reproducir_sonido_nightcore("finish")

func _reproducir_sonido_nightcore(tipo: String) -> void:
	var reproductor: AudioStreamPlayer = reproductores_nightcore[tipo]
	reproductor.stream = skin_manager.sonidos_nightcore.get(tipo, sonidos_nightcore_respaldo[tipo])
	reproductor.volume_db = linear_to_db(maxf(skin_manager.volumen_efectos, 0.0001))
	reproductor.play()

func crear_estilo_tarjeta(color_fondo: Color, color_borde: Color) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = color_fondo
	sb.border_color = color_borde
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	return sb

func _estilizar_boton_menu(boton: Button, color: Color, tam_fuente: int = 16):
	var normal = StyleBoxFlat.new()
	normal.bg_color = color
	normal.border_color = color.lightened(0.22)
	normal.set_border_width_all(1)
	normal.border_width_left = 4
	normal.set_corner_radius_all(10)
	normal.set_content_margin_all(12)
	normal.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0.0, 2.0)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = color.lightened(0.14)
	hover.border_color = Color(0.76, 0.94, 1.0, 0.95)
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = color.darkened(0.16)
	boton.add_theme_stylebox_override("normal", normal)
	boton.add_theme_stylebox_override("hover", hover)
	boton.add_theme_stylebox_override("pressed", pressed)
	boton.add_theme_stylebox_override("focus", hover)
	boton.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	boton.add_theme_color_override("font_hover_color", Color.WHITE)
	boton.add_theme_font_size_override("font_size", tam_fuente)
	boton.alignment = HORIZONTAL_ALIGNMENT_LEFT

func _crear_boton_reproductor_menu(texto: String, ayuda: String) -> Button:
	var boton = Button.new()
	boton.text = texto
	boton.tooltip_text = ayuda
	boton.flat = true
	boton.focus_mode = Control.FOCUS_NONE
	boton.custom_minimum_size = Vector2(32, 34)
	boton.add_theme_font_size_override("font_size", 22)
	boton.add_theme_color_override("font_color", Color(0.82, 0.91, 1.0))
	boton.add_theme_color_override("font_hover_color", Color.WHITE)
	return boton

func _actualizar_reproductor_menu():
	var mapa_valido = indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size()
	var reproductor: AudioStreamPlayer = $AudioStreamPlayer
	if lbl_cancion_menu != null:
		if mapa_valido:
			var mapa: Dictionary = biblioteca_mapas[indice_mapa_sel]
			lbl_cancion_menu.text = "%s - %s" % [
				str(mapa.get("artista", "Artista desconocido")),
				str(mapa.get("titulo", "Sin título"))
			]
		else:
			lbl_cancion_menu.text = "No hay canciones cargadas"
	if btn_cancion_anterior_menu != null:
		btn_cancion_anterior_menu.disabled = not mapa_valido
	if btn_cancion_siguiente_menu != null:
		btn_cancion_siguiente_menu.disabled = not mapa_valido
	if btn_cancion_play_menu != null:
		btn_cancion_play_menu.disabled = not mapa_valido or reproductor.stream == null
		btn_cancion_play_menu.text = "▶" if preview_menu_pausado else "Ⅱ"
		btn_cancion_play_menu.tooltip_text = "Reproducir canción" if preview_menu_pausado else "Pausar canción"

func _alternar_preview_menu():
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		return
	var reproductor: AudioStreamPlayer = $AudioStreamPlayer
	if reproductor.stream == null:
		return
	preview_menu_pausado = not preview_menu_pausado
	reproductor.stream_paused = preview_menu_pausado
	if not preview_menu_pausado and not reproductor.playing:
		reproductor.play(tiempo_preview_seg)
	_actualizar_reproductor_menu()

func _cancion_anterior_menu():
	_mover_cancion_preview(-1)

func _cancion_siguiente_menu():
	_mover_cancion_preview(1)

func _mover_cancion_preview(direccion: int):
	if biblioteca_mapas.is_empty() or direccion == 0:
		return
	var siguiente = 0
	if indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
		siguiente = posmod(indice_mapa_sel + direccion, biblioteca_mapas.size())
	elif direccion < 0:
		siguiente = biblioteca_mapas.size() - 1
	if siguiente == indice_mapa_sel:
		preview_menu_pausado = false
		$AudioStreamPlayer.stream_paused = false
		if $AudioStreamPlayer.stream != null:
			$AudioStreamPlayer.play(tiempo_preview_seg)
		_actualizar_reproductor_menu()
		return
	seleccionar_cancion(siguiente, 0)

func _abrir_importacion_mapas() -> void:
	if cursor_osu != null:
		cursor_osu.establecer_pausado(true)
	if OS.has_feature("android"):
		_preparar_selector_archivos_android("osz", true)
	else:
		dialogo_archivo.popup_centered()

func crear_interfaz_osu():
	capa_ui = CanvasLayer.new()
	add_child(capa_ui)
	capa_flashlight = ColorRect.new()
	capa_flashlight.name = "Flashlight"
	capa_flashlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	capa_flashlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa_flashlight.visible = false
	var material_flashlight := ShaderMaterial.new()
	material_flashlight.shader = SHADER_FLASHLIGHT
	capa_flashlight.material = material_flashlight
	capa_ui.add_child(capa_flashlight)
	
	btn_volver = Button.new()
	btn_volver.text = "Ⅱ Pausa (Esc)"
	btn_volver.z_index = 20
	btn_volver.set_anchors_preset(Control.PRESET_TOP_LEFT)
	btn_volver.offset_left = 15
	btn_volver.offset_top = 15
	btn_volver.offset_right = 135
	btn_volver.offset_bottom = 48
	btn_volver.visible = false
	btn_volver.pressed.connect(alternar_pausa)
	capa_ui.add_child(btn_volver)
	
	construir_hud_juego()
	
	lbl_fps = Label.new()
	lbl_fps.text = "60 FPS"
	lbl_fps.z_index = 20
	lbl_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_fps.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	lbl_fps.offset_left = -120
	lbl_fps.offset_top = -34
	lbl_fps.offset_right = -14
	lbl_fps.offset_bottom = -10
	capa_ui.add_child(lbl_fps)
	
	lbl_preparate = Label.new()
	lbl_preparate.text = "Prepárate..."
	lbl_preparate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_preparate.add_theme_font_size_override("font_size", 28)
	lbl_preparate.set_anchors_preset(Control.PRESET_CENTER)
	lbl_preparate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lbl_preparate.grow_vertical = Control.GROW_DIRECTION_BOTH
	lbl_preparate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_preparate.visible = false
	capa_ui.add_child(lbl_preparate)

	btn_saltar_intro = Button.new()
	btn_saltar_intro.text = "Saltar intro  [Espacio]"
	btn_saltar_intro.flat = true
	btn_saltar_intro.focus_mode = Control.FOCUS_NONE
	btn_saltar_intro.z_index = 20
	btn_saltar_intro.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	btn_saltar_intro.offset_left = -100
	btn_saltar_intro.offset_top = -112
	btn_saltar_intro.offset_right = 100
	btn_saltar_intro.offset_bottom = -68
	btn_saltar_intro.visible = false
	btn_saltar_intro.pressed.connect(_saltar_intro)
	capa_ui.add_child(btn_saltar_intro)
	
	lbl_estado_video = Label.new()
	lbl_estado_video.text = ""
	lbl_estado_video.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_estado_video.add_theme_font_size_override("font_size", 16)
	lbl_estado_video.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	lbl_estado_video.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lbl_estado_video.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lbl_estado_video.offset_bottom = -18
	lbl_estado_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_estado_video.modulate = Color(0.75, 0.85, 1.0)
	lbl_estado_video.visible = false
	capa_ui.add_child(lbl_estado_video)
	
	panel_selector = Control.new()
	panel_selector.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_selector.visible = false
	capa_ui.add_child(panel_selector)

	fondo_selector_skin = TextureRect.new()
	fondo_selector_skin.name = "FondoSelectorSkin"
	fondo_selector_skin.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo_selector_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo_selector_skin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fondo_selector_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_selector_skin.visible = false
	panel_selector.add_child(fondo_selector_skin)

	var sombra_selector = ColorRect.new()
	sombra_selector.name = "FondoSelectorOscuro"
	sombra_selector.color = Color(0.008, 0.014, 0.03, 0.36)
	sombra_selector.set_anchors_preset(Control.PRESET_FULL_RECT)
	sombra_selector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_selector.add_child(sombra_selector)

	recorte_ilustracion_selector = Control.new()
	recorte_ilustracion_selector.name = "RecorteIlustracionSelectorSkin"
	recorte_ilustracion_selector.clip_contents = true
	recorte_ilustracion_selector.z_index = 3
	recorte_ilustracion_selector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_selector.add_child(recorte_ilustracion_selector)
	ilustracion_selector_skin = TextureRect.new()
	ilustracion_selector_skin.name = "IlustracionSelectorSkin"
	ilustracion_selector_skin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ilustracion_selector_skin.stretch_mode = TextureRect.STRETCH_SCALE
	ilustracion_selector_skin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ilustracion_selector_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ilustracion_selector_skin.visible = false
	recorte_ilustracion_selector.add_child(ilustracion_selector_skin)
	
	var margen = MarginContainer.new()
	margen.name = "MargenSelector"
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	margen.add_theme_constant_override("margin_left", 28)
	margen.add_theme_constant_override("margin_right", 28)
	margen.add_theme_constant_override("margin_top", 22)
	margen.add_theme_constant_override("margin_bottom", 28)
	panel_selector.add_child(margen)

	var selector_layout = VBoxContainer.new()
	selector_layout.add_theme_constant_override("separation", 12)
	margen.add_child(selector_layout)

	panel_cabecera_selector = PanelContainer.new()
	panel_cabecera_selector.name = "CabeceraMapaSeleccionado"
	panel_cabecera_selector.custom_minimum_size.y = 90 if es_movil() else 85
	panel_cabecera_selector.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.018, 0.032, 0.055, 0.82), Color(0.26, 0.65, 0.92, 0.68))
	)
	selector_layout.add_child(panel_cabecera_selector)

	if not es_movil():
		var fondo_cabecera := ColorRect.new()
		fondo_cabecera.name = "FondoInformacionSelector"
		fondo_cabecera.color = Color(0.01, 0.01, 0.015, 0.97)
		fondo_cabecera.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fondo_cabecera.z_index = -1
		panel_cabecera_selector.add_child(fondo_cabecera)

	var contenido_cabecera = BoxContainer.new()
	contenido_cabecera.name = "ContenidoCabeceraMapa"
	contenido_cabecera.add_theme_constant_override("separation", 20)
	panel_cabecera_selector.add_child(contenido_cabecera)

	var datos_mapa_cabecera = VBoxContainer.new()
	datos_mapa_cabecera.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	datos_mapa_cabecera.size_flags_stretch_ratio = 1.15
	datos_mapa_cabecera.alignment = BoxContainer.ALIGNMENT_CENTER
	datos_mapa_cabecera.add_theme_constant_override("separation", 4 if es_movil() else 0)
	contenido_cabecera.add_child(datos_mapa_cabecera)

	lbl_titulo_sel = Label.new()
	lbl_titulo_sel.text = "Elige un mapa"
	lbl_titulo_sel.add_theme_font_size_override("font_size", 25 if es_movil() else 18)
	lbl_titulo_sel.modulate = Color(0.96, 0.98, 1.0)
	lbl_titulo_sel.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	datos_mapa_cabecera.add_child(lbl_titulo_sel)

	lbl_info_sel = Label.new()
	lbl_info_sel.text = "Importa un paquete .osz o descarga mapas para empezar."
	lbl_info_sel.modulate = Color(0.7, 0.8, 0.92)
	lbl_info_sel.add_theme_font_size_override("font_size", 13 if es_movil() else 12)
	if not es_movil():
		lbl_info_sel.add_theme_constant_override("line_spacing", -4)
	lbl_info_sel.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl_info_sel.tooltip_text = "Estrellas aproximadas sin mods; no usan el cálculo oficial de osu!stable."
	datos_mapa_cabecera.add_child(lbl_info_sel)

	panel_record_selector = PanelContainer.new()
	panel_record_selector.name = "RecordPersonalDificultad"
	panel_record_selector.custom_minimum_size = Vector2(270, 0)
	panel_record_selector.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.035, 0.06, 0.095, 0.86), Color(0.28, 0.58, 0.8, 0.35))
	)
	contenido_cabecera.add_child(panel_record_selector)

	var contenido_mejor = VBoxContainer.new()
	contenido_mejor.alignment = BoxContainer.ALIGNMENT_CENTER
	contenido_mejor.add_theme_constant_override("separation", 3)
	panel_record_selector.add_child(contenido_mejor)

	var lbl_mejor_titulo = Label.new()
	lbl_mejor_titulo.text = "MEJOR RESULTADO PERSONAL"
	lbl_mejor_titulo.add_theme_font_size_override("font_size", 10)
	lbl_mejor_titulo.modulate = Color(0.63, 0.76, 0.9)
	contenido_mejor.add_child(lbl_mejor_titulo)

	var fila_mejor = HBoxContainer.new()
	fila_mejor.add_theme_constant_override("separation", 10)
	contenido_mejor.add_child(fila_mejor)

	lbl_rango_personal_sel = Label.new()
	lbl_rango_personal_sel.text = "—"
	lbl_rango_personal_sel.custom_minimum_size.x = 48
	lbl_rango_personal_sel.add_theme_font_size_override("font_size", 30)
	lbl_rango_personal_sel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_rango_personal_sel.modulate = Color(0.52, 0.61, 0.73)
	fila_mejor.add_child(lbl_rango_personal_sel)

	var datos_mejor = VBoxContainer.new()
	datos_mejor.alignment = BoxContainer.ALIGNMENT_CENTER
	datos_mejor.add_theme_constant_override("separation", 1)
	fila_mejor.add_child(datos_mejor)

	lbl_score_personal_sel = Label.new()
	lbl_score_personal_sel.text = "Sin partidas aún"
	lbl_score_personal_sel.add_theme_font_size_override("font_size", 13)
	lbl_score_personal_sel.modulate = Color(0.92, 0.95, 1.0)
	datos_mejor.add_child(lbl_score_personal_sel)

	lbl_precision_personal_sel = Label.new()
	lbl_precision_personal_sel.text = "Juega una dificultad para registrar tu rango"
	lbl_precision_personal_sel.add_theme_font_size_override("font_size", 10)
	lbl_precision_personal_sel.modulate = Color(0.65, 0.74, 0.87)
	datos_mejor.add_child(lbl_precision_personal_sel)

	lbl_ranking_global_sel = Label.new()
	lbl_ranking_global_sel.name = "RankingGlobalDificultad"
	lbl_ranking_global_sel.text = "Ranking global: selecciona una dificultad"
	lbl_ranking_global_sel.add_theme_font_size_override("font_size", 10)
	lbl_ranking_global_sel.modulate = Color(0.53, 0.79, 1.0)
	lbl_ranking_global_sel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contenido_mejor.add_child(lbl_ranking_global_sel)
	var titulo_ranking_mapa := Label.new()
	titulo_ranking_mapa.text = "RANKING GLOBAL"
	titulo_ranking_mapa.add_theme_font_size_override("font_size", 11)
	contenido_mejor.add_child(titulo_ranking_mapa)
	var scroll_ranking_mapa := ScrollContainer.new()
	scroll_ranking_mapa.custom_minimum_size.y = 175
	scroll_ranking_mapa.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_ranking_mapa.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll_ranking_mapa)
	contenido_mejor.add_child(scroll_ranking_mapa)
	avatares_ranking_mapa = VBoxContainer.new()
	avatares_ranking_mapa.name = "FotosRankingMapa"
	avatares_ranking_mapa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avatares_ranking_mapa.add_theme_constant_override("separation", 4)
	scroll_ranking_mapa.add_child(avatares_ranking_mapa)
	lbl_puesto_propio_selector = Label.new()
	lbl_puesto_propio_selector.add_theme_font_size_override("font_size", 11)
	lbl_puesto_propio_selector.visible = false
	contenido_mejor.add_child(lbl_puesto_propio_selector)

	var hbox = BoxContainer.new()
	hbox.name = "ColumnasSelector"
	hbox.add_theme_constant_override("separation", 16)
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	selector_layout.add_child(hbox)
	
	panel_lateral_selector = PanelContainer.new()
	panel_lateral_selector.custom_minimum_size = Vector2(320, 0)
	panel_lateral_selector.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.025, 0.04, 0.065, 0.8), Color(0.24, 0.62, 0.9, 0.68))
	)
	hbox.add_child(panel_lateral_selector)
	
	var vbox_izq = VBoxContainer.new()
	vbox_izq.add_theme_constant_override("separation", 10)
	panel_lateral_selector.add_child(vbox_izq)
	panel_record_selector.reparent(vbox_izq)
	panel_record_selector.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var lbl_seleccion = Label.new()
	lbl_seleccion.text = "NAVEGACIÓN"
	lbl_seleccion.add_theme_font_size_override("font_size", 12)
	lbl_seleccion.modulate = Color(0.55, 0.82, 1.0)
	vbox_izq.add_child(lbl_seleccion)
	
	var barra_nav = HBoxContainer.new()
	barra_nav.add_theme_constant_override("separation", 8)
	vbox_izq.add_child(barra_nav)
	
	var btn_menu_inicio = Button.new()
	btn_menu_inicio.name = "VolverMenuSelector"
	btn_menu_inicio.text = "← Menú"
	btn_menu_inicio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_menu_inicio.pressed.connect(_volver_desde_selector)
	botones_selector_estaticos.append(btn_menu_inicio)
	barra_nav.add_child(btn_menu_inicio)
	
	var btn_opciones_sel = Button.new()
	btn_opciones_sel.name = "OpcionesSelector"
	btn_opciones_sel.text = "Opciones"
	btn_opciones_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_opciones_sel.pressed.connect(mostrar_opciones)
	botones_selector_estaticos.append(btn_opciones_sel)
	barra_nav.add_child(btn_opciones_sel)
	
	var btn_ranking_sel = Button.new()
	btn_ranking_sel.name = "RankingSelector"
	btn_ranking_sel.text = "Ranking" if es_movil() else "★"
	btn_ranking_sel.tooltip_text = "Ranking y estadísticas"
	btn_ranking_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_ranking_sel.pressed.connect(func(): mostrar_ranking(false))
	botones_selector_estaticos.append(btn_ranking_sel)
	barra_nav.add_child(btn_ranking_sel)
	
	var lbl_titulo_mods := Label.new()
	lbl_titulo_mods.name = "TituloModsSelector"
	lbl_titulo_mods.text = "MODS"
	lbl_titulo_mods.add_theme_font_size_override("font_size", 12)
	lbl_titulo_mods.modulate = Color(0.55, 0.82, 1.0)
	vbox_izq.add_child(lbl_titulo_mods)

	btn_abrir_mods = Button.new()
	btn_abrir_mods.name = "AbrirOpcionesMods"
	btn_abrir_mods.text = "MODS  ·  SIN MODS"
	btn_abrir_mods.custom_minimum_size.y = 42
	btn_abrir_mods.pressed.connect(_alternar_panel_mods)
	botones_selector_estaticos.append(btn_abrir_mods)
	vbox_izq.add_child(btn_abrir_mods)

	lbl_offset_mapa_sel = Label.new()
	lbl_offset_mapa_sel.modulate = Color(0.55, 0.88, 1.0)
	lbl_offset_mapa_sel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_offset_mapa_sel.text = "Selecciona una dificultad para configurar su offset local."
	vbox_izq.add_child(lbl_offset_mapa_sel)

	controles_offset_mapa = VBoxContainer.new()
	controles_offset_mapa.add_theme_constant_override("separation", 6)
	controles_offset_mapa.visible = false
	vbox_izq.add_child(controles_offset_mapa)

	var fila_offset_mapa = HBoxContainer.new()
	fila_offset_mapa.add_theme_constant_override("separation", 4)
	controles_offset_mapa.add_child(fila_offset_mapa)
	for ajuste in [
		{"texto": "−5 ms", "valor": -5.0},
		{"texto": "−1 ms", "valor": -1.0},
		{"texto": "+1 ms", "valor": 1.0},
		{"texto": "+5 ms", "valor": 5.0}
	]:
		var boton_offset = Button.new()
		boton_offset.text = ajuste["texto"]
		boton_offset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		boton_offset.custom_minimum_size.y = 32
		boton_offset.add_theme_font_size_override("font_size", 12)
		boton_offset.pressed.connect(_ajustar_offset_mapa.bind(ajuste["valor"]))
		botones_offset_mapa.append(boton_offset)
		botones_selector_estaticos.append(boton_offset)
		fila_offset_mapa.add_child(boton_offset)

	var boton_reset_offset = Button.new()
	boton_reset_offset.text = "Restablecer offset"
	boton_reset_offset.custom_minimum_size.y = 32
	boton_reset_offset.pressed.connect(_restablecer_offset_mapa)
	botones_offset_mapa.append(boton_reset_offset)
	botones_selector_estaticos.append(boton_reset_offset)
	controles_offset_mapa.add_child(boton_reset_offset)
	
	var btn_importar: Button
	var btn_osu_web: Button
	if es_movil():
		btn_importar = Button.new()
		btn_importar.text = "+ Importar mapas (.osz)..."
		btn_importar.custom_minimum_size = Vector2(0, 40)
		btn_importar.pressed.connect(_abrir_importacion_mapas)
		botones_selector_estaticos.append(btn_importar)
		vbox_izq.add_child(btn_importar)

		btn_osu_web = Button.new()
		btn_osu_web.text = "Descargar mapas online"
		btn_osu_web.custom_minimum_size = Vector2(0, 40)
		btn_osu_web.pressed.connect(func():
			if ventana_osu != null:
				ventana_osu.visible = true
		)
		botones_selector_estaticos.append(btn_osu_web)
		vbox_izq.add_child(btn_osu_web)
	
	boton_jugar = Button.new()
	boton_jugar.text = "¡JUGAR!" if es_movil() else "▶"
	boton_jugar.tooltip_text = "Jugar el mapa seleccionado"
	boton_jugar.custom_minimum_size = Vector2(0, 52)
	boton_jugar.disabled = true
	boton_jugar.visible = es_movil()
	boton_jugar.pressed.connect(_on_jugar_presionado)
	botones_selector_estaticos.append(boton_jugar)
	vbox_izq.add_child(boton_jugar)

	btn_mj_volver_selector = Button.new()
	btn_mj_volver_selector.name = "VolverSalaMultijugador"
	btn_mj_volver_selector.text = "← Volver a sala multijugador" if es_movil() else "↩"
	btn_mj_volver_selector.tooltip_text = "Volver a la sala multijugador"
	btn_mj_volver_selector.custom_minimum_size = Vector2(0, 42)
	btn_mj_volver_selector.visible = false
	btn_mj_volver_selector.pressed.connect(_volver_a_sala_mj)
	botones_selector_estaticos.append(btn_mj_volver_selector)
	vbox_izq.add_child(btn_mj_volver_selector)
	
	panel_lista_selector = PanelContainer.new()
	panel_lista_selector.name = "PanelBibliotecaMapas"
	panel_lista_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_lista_selector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_lista_selector.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.82), Color(0.24, 0.62, 0.9, 0.55))
	)
	hbox.add_child(panel_lista_selector)

	var margen_lista = MarginContainer.new()
	margen_lista.name = "MargenBibliotecaSelector"
	margen_lista.add_theme_constant_override("margin_left", 12)
	margen_lista.add_theme_constant_override("margin_right", 12)
	margen_lista.add_theme_constant_override("margin_top", 10)
	margen_lista.add_theme_constant_override("margin_bottom", 10)
	panel_lista_selector.add_child(margen_lista)

	var panel_derecho = VBoxContainer.new()
	panel_derecho.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_derecho.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_derecho.add_theme_constant_override("separation", 10)
	margen_lista.add_child(panel_derecho)
	var encabezado_lista = HBoxContainer.new()
	encabezado_lista.name = "EncabezadoBiblioteca"
	encabezado_lista.add_theme_constant_override("separation", 8)
	panel_derecho.add_child(encabezado_lista)

	var lbl_titulo_lista = Label.new()
	lbl_titulo_lista.text = "BIBLIOTECA DE MAPAS"
	lbl_titulo_lista.add_theme_font_size_override("font_size", 14)
	lbl_titulo_lista.modulate = Color(0.86, 0.92, 1.0)
	lbl_titulo_lista.name = "TituloBibliotecaMapas"
	lbl_titulo_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	encabezado_lista.add_child(lbl_titulo_lista)

	lbl_conteo_mapas_sel = Label.new()
	lbl_conteo_mapas_sel.text = "0 canciones"
	lbl_conteo_mapas_sel.add_theme_font_size_override("font_size", 12)
	lbl_conteo_mapas_sel.modulate = Color(0.65, 0.77, 0.92)
	encabezado_lista.add_child(lbl_conteo_mapas_sel)

	var barra_busqueda := BoxContainer.new()
	barra_busqueda.name = "BarraBusquedaBiblioteca"
	barra_busqueda.add_theme_constant_override("separation", 8)
	panel_derecho.add_child(barra_busqueda)

	campo_busqueda_mapa = LineEdit.new()
	campo_busqueda_mapa.name = "BusquedaBibliotecaMapas"
	campo_busqueda_mapa.placeholder_text = "Buscar mapa, artista o creador"
	campo_busqueda_mapa.clear_button_enabled = true
	campo_busqueda_mapa.custom_minimum_size.y = 38
	campo_busqueda_mapa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campo_busqueda_mapa.text_changed.connect(_on_busqueda_mapa_cambiada)
	barra_busqueda.add_child(campo_busqueda_mapa)

	var filtros_biblioteca := HBoxContainer.new()
	filtros_biblioteca.add_theme_constant_override("separation", 6)
	filtros_biblioteca.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filtros_biblioteca.size_flags_stretch_ratio = 1.7
	barra_busqueda.add_child(filtros_biblioteca)
	filtro_colecciones = OptionButton.new()
	filtro_colecciones.name = "FiltroColecciones"
	filtro_colecciones.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filtro_colecciones.item_selected.connect(_on_filtro_biblioteca)
	filtros_biblioteca.add_child(filtro_colecciones)
	botones_selector_estaticos.append(filtro_colecciones)
	filtro_ar = OptionButton.new()
	filtro_ar.name = "FiltroAR"
	for texto in ["Cualquier AR", "AR menor que 4", "AR 4 a menos de 7", "AR 7 a menos de 9", "AR 9 o mayor"]:
		filtro_ar.add_item(texto)
	filtro_ar.item_selected.connect(_on_filtro_biblioteca)
	filtros_biblioteca.add_child(filtro_ar)
	botones_selector_estaticos.append(filtro_ar)

	var dialogo_gestion := AcceptDialog.new()
	dialogo_gestion.title = "Biblioteca personal"
	dialogo_gestion.name = "GestionBiblioteca"
	dialogo_gestion.size = Vector2i(400, 290)
	capa_ui.add_child(dialogo_gestion)
	var acciones_biblioteca := VBoxContainer.new()
	acciones_biblioteca.custom_minimum_size.x = 360
	acciones_biblioteca.add_theme_constant_override("separation", 10)
	dialogo_gestion.add_child(acciones_biblioteca)
	var ayuda_biblioteca := Label.new()
	ayuda_biblioteca.custom_minimum_size.x = 360
	ayuda_biblioteca.text = "Gestiona el mapa y la colección seleccionados."
	ayuda_biblioteca.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	acciones_biblioteca.add_child(ayuda_biblioteca)
	var btn_gestion := Button.new()
	btn_gestion.name = "AbrirGestionBiblioteca"
	btn_gestion.text = "Gestionar"
	btn_gestion.tooltip_text = "Favoritos y colecciones"
	btn_gestion.pressed.connect(func(): dialogo_gestion.popup_centered())
	filtros_biblioteca.add_child(btn_gestion)
	botones_selector_estaticos.append(btn_gestion)
	if not es_movil():
		encabezado_lista.visible = false
		barra_busqueda.reparent(contenido_cabecera)
		barra_busqueda.vertical = true
		barra_busqueda.custom_minimum_size.x = 480
		barra_busqueda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		barra_busqueda.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		barra_busqueda.add_theme_constant_override("separation", 4)
		barra_busqueda.move_child(filtros_biblioteca, 0)
		campo_busqueda_mapa.custom_minimum_size.y = 28

	var btn_crear_coleccion := Button.new()
	btn_crear_coleccion.text = "Nueva colección"
	btn_crear_coleccion.custom_minimum_size.y = 42
	btn_crear_coleccion.pressed.connect(func():
		dialogo_gestion.hide()
		dialogo_coleccion.popup_centered()
	)
	acciones_biblioteca.add_child(btn_crear_coleccion)
	botones_selector_estaticos.append(btn_crear_coleccion)

	btn_favorito = Button.new()
	btn_favorito.name = "AlternarFavorito"
	btn_favorito.text = "Añadir a favoritos"
	btn_favorito.custom_minimum_size.y = 42
	btn_favorito.pressed.connect(_alternar_favorito)
	acciones_biblioteca.add_child(btn_favorito)
	botones_selector_estaticos.append(btn_favorito)
	btn_coleccion_mapa = Button.new()
	btn_coleccion_mapa.name = "AlternarMapaColeccion"
	btn_coleccion_mapa.text = "Añadir a colección"
	btn_coleccion_mapa.custom_minimum_size.y = 42
	btn_coleccion_mapa.pressed.connect(_alternar_mapa_coleccion)
	acciones_biblioteca.add_child(btn_coleccion_mapa)
	botones_selector_estaticos.append(btn_coleccion_mapa)
	btn_eliminar_coleccion = Button.new()
	btn_eliminar_coleccion.text = "Eliminar colección"
	btn_eliminar_coleccion.custom_minimum_size.y = 42
	btn_eliminar_coleccion.pressed.connect(func():
		dialogo_gestion.hide()
		_confirmar_borrado_coleccion()
	)
	acciones_biblioteca.add_child(btn_eliminar_coleccion)
	botones_selector_estaticos.append(btn_eliminar_coleccion)
	if not es_movil():
		var btn_mis_replays := Button.new()
		btn_mis_replays.text = "Mis replays de este mapa"
		btn_mis_replays.custom_minimum_size.y = 42
		btn_mis_replays.pressed.connect(func():
			dialogo_gestion.hide()
			if red.cuenta_id.is_empty() or _clave_global_dificultad_actual().is_empty():
				_mostrar_error_replay("Inicia sesión y selecciona una dificultad para ver tus replays.")
				return
			_abrir_historial_replays(_clave_global_dificultad_actual(), red.cuenta_id, red.cuenta_nombre)
		)
		acciones_biblioteca.add_child(btn_mis_replays)
		botones_selector_estaticos.append(btn_mis_replays)
		var btn_importar_replay := Button.new()
		btn_importar_replay.name = "ImportarReplayOsu"
		btn_importar_replay.text = "Importar replay .osr"
		btn_importar_replay.custom_minimum_size.y = 42
		btn_importar_replay.pressed.connect(func():
			dialogo_gestion.hide()
			if _clave_global_dificultad_actual().is_empty():
				_mostrar_error_replay("Selecciona primero la dificultad exacta de la replay.")
				return
			dialogo_importar_replay.popup_centered()
		)
		acciones_biblioteca.add_child(btn_importar_replay)
		botones_selector_estaticos.append(btn_importar_replay)

	dialogo_coleccion = ConfirmationDialog.new()
	dialogo_coleccion.title = "Nueva colección"
	capa_ui.add_child(dialogo_coleccion)
	campo_nombre_coleccion = LineEdit.new()
	campo_nombre_coleccion.placeholder_text = "Nombre de la colección"
	campo_nombre_coleccion.max_length = 48
	dialogo_coleccion.add_child(campo_nombre_coleccion)
	dialogo_coleccion.confirmed.connect(_crear_coleccion)
	dialogo_borrar_coleccion = ConfirmationDialog.new()
	dialogo_borrar_coleccion.title = "Eliminar colección"
	capa_ui.add_child(dialogo_borrar_coleccion)
	dialogo_borrar_coleccion.confirmed.connect(_borrar_coleccion)
	_refrescar_filtro_colecciones()

	var scroll = ScrollContainer.new()
	scroll.name = "SelectorCancionesScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll)
	var margen_scroll := MarginContainer.new()
	margen_scroll.name = "MargenListaCancionesSelector"
	margen_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margen_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_derecho.add_child(margen_scroll)
	margen_scroll.add_child(scroll)
	
	lista_canciones_vbox = VBoxContainer.new()
	lista_canciones_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_canciones_vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(lista_canciones_vbox)

	panel_acciones_selector = PanelContainer.new()
	panel_acciones_selector.name = "FondoAccionesSelector"
	selector_layout.add_child(panel_acciones_selector)
	var scroll_acciones := ScrollContainer.new()
	scroll_acciones.name = "AccionesSelectorScroll"
	scroll_acciones.custom_minimum_size.y = 54
	scroll_acciones.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_acciones_selector.add_child(scroll_acciones)
	var acciones_selector := HBoxContainer.new()
	acciones_selector.name = "AccionesSelector"
	acciones_selector.add_theme_constant_override("separation", 8)
	acciones_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acciones_selector.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll_acciones.add_child(acciones_selector)
	if not es_movil():
		panel_acciones_selector.reparent(panel_selector)
		panel_acciones_selector.z_index = 2
		panel_acciones_selector.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		panel_acciones_selector.offset_left = 0
		panel_acciones_selector.offset_right = 0
		panel_acciones_selector.offset_top = -ALTURA_BARRA_SELECTOR_PC
		panel_acciones_selector.offset_bottom = 0
		var contenedor_acciones := Control.new()
		contenedor_acciones.custom_minimum_size.y = ALTURA_BARRA_SELECTOR_PC
		panel_acciones_selector.add_child(contenedor_acciones)
		scroll_acciones.reparent(contenedor_acciones)
		scroll_acciones.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll_acciones.offset_top = DESPLAZAMIENTO_ACCIONES_SELECTOR_PC
		scroll_acciones.offset_bottom = DESPLAZAMIENTO_ACCIONES_SELECTOR_PC
		scroll_acciones.custom_minimum_size.y = ALTURA_BARRA_SELECTOR_PC

		var acciones_izquierda := HBoxContainer.new()
		acciones_izquierda.name = "AccionesIzquierdaSelector"
		acciones_izquierda.custom_minimum_size.x = 480
		acciones_izquierda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acciones_izquierda.add_theme_constant_override("separation", 8)
		acciones_selector.add_child(acciones_izquierda)
		for accion in [btn_menu_inicio, btn_ranking_sel]:
			accion.reparent(acciones_izquierda)
			accion.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			accion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		barra_nav.visible = false
		var grupo_acciones := PanelContainer.new()
		grupo_acciones.name = "GrupoAccionesSelector"
		grupo_acciones.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var estilo_grupo := StyleBoxFlat.new()
		estilo_grupo.bg_color = Color(0.025, 0.025, 0.035, 0.94)
		estilo_grupo.border_color = Color(color_acento_selector.r, color_acento_selector.g, color_acento_selector.b, 0.6)
		estilo_grupo.set_border_width_all(1)
		estilo_grupo.set_corner_radius_all(14)
		estilo_grupo.set_content_margin_all(0)
		grupo_acciones.add_theme_stylebox_override("panel", estilo_grupo)
		acciones_izquierda.add_child(grupo_acciones)
		var botones_grupo := HBoxContainer.new()
		botones_grupo.add_theme_constant_override("separation", 0)
		grupo_acciones.add_child(botones_grupo)
		btn_mapa_aleatorio = Button.new()
		btn_mapa_aleatorio.name = "MapaAleatorioSelector"
		btn_mapa_aleatorio.text = "Aleatorio"
		btn_mapa_aleatorio.tooltip_text = "Elegir una dificultad al azar entre los resultados"
		btn_mapa_aleatorio.pressed.connect(_seleccionar_mapa_aleatorio)
		botones_selector_estaticos.append(btn_mapa_aleatorio)
		botones_grupo.add_child(btn_mapa_aleatorio)
		for accion in [btn_abrir_mods, btn_opciones_sel]:
			accion.reparent(botones_grupo)
			accion.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			accion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		botones_grupo.move_child(btn_abrir_mods, 0)
		btn_mapa_aleatorio.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var perfil_selector := HBoxContainer.new()
		perfil_selector.name = "PerfilSelector"
		perfil_selector.add_theme_constant_override("separation", 8)
		perfil_selector.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		acciones_selector.add_child(perfil_selector)
		var marco_avatar := PanelContainer.new()
		marco_avatar.name = "MarcoAvatarSelector"
		var estilo_avatar := StyleBoxFlat.new()
		estilo_avatar.bg_color = Color(0.02, 0.03, 0.05, 0.95)
		estilo_avatar.border_color = color_acento_selector
		estilo_avatar.set_border_width_all(2)
		estilo_avatar.set_corner_radius_all(32)
		estilo_avatar.set_content_margin_all(3)
		marco_avatar.add_theme_stylebox_override("panel", estilo_avatar)
		perfil_selector.add_child(marco_avatar)
		avatar_perfil_selector = TextureRect.new()
		avatar_perfil_selector.name = "AvatarPerfilSelector"
		avatar_perfil_selector.custom_minimum_size = Vector2(54, 54)
		avatar_perfil_selector.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar_perfil_selector.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		avatar_perfil_selector.texture = _textura_avatar_activo()
		var shader_avatar := Shader.new()
		shader_avatar.code = "shader_type canvas_item; void fragment() { COLOR.a *= 1.0 - smoothstep(0.48, 0.5, length(UV - vec2(0.5))); }"
		var material_avatar := ShaderMaterial.new()
		material_avatar.shader = shader_avatar
		avatar_perfil_selector.material = material_avatar
		marco_avatar.add_child(avatar_perfil_selector)
		var datos_perfil := VBoxContainer.new()
		datos_perfil.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		datos_perfil.add_theme_constant_override("separation", 2)
		perfil_selector.add_child(datos_perfil)
		lbl_perfil_selector = Label.new()
		lbl_perfil_selector.name = "NombrePerfilSelector"
		lbl_perfil_selector.text = perfil_manager.nombre_activo()
		lbl_perfil_selector.custom_minimum_size.x = 120
		lbl_perfil_selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl_perfil_selector.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		datos_perfil.add_child(lbl_perfil_selector)
		iconos_mods_selector = HBoxContainer.new()
		iconos_mods_selector.name = "ModsActivosSelector"
		iconos_mods_selector.add_theme_constant_override("separation", 2)
		datos_perfil.add_child(iconos_mods_selector)
		var espacio := Control.new()
		var acciones_derecha := HBoxContainer.new()
		acciones_derecha.name = "AccionesDerechaSelector"
		acciones_derecha.custom_minimum_size.x = 480
		acciones_derecha.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acciones_selector.add_child(acciones_derecha)
		espacio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acciones_derecha.add_child(espacio)
		for accion in [boton_jugar, btn_mj_volver_selector]:
			accion.reparent(acciones_derecha)
			accion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		for accion in [barra_nav, btn_abrir_mods]:
			accion.reparent(acciones_selector)
		for accion in [btn_importar, btn_osu_web]:
			accion.reparent(acciones_selector)
			accion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for accion in [boton_jugar, btn_mj_volver_selector]:
			accion.reparent(acciones_selector)
			accion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_seleccion.visible = false
	lbl_titulo_mods.visible = false

	_crear_panel_mods_selector()
	panel_selector.resized.connect(_actualizar_layout_selector)
	_actualizar_layout_selector()
	
	construir_menu_principal()
	construir_panel_opciones()
	construir_panel_resultados()
	construir_panel_ranking()
	construir_panel_multijugador()
	construir_panel_perfiles()
	_construir_interfaz_replays()
	_conectar_sonidos_interfaz()
	
	dialogo_archivo = FileDialog.new()
	dialogo_archivo.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	dialogo_archivo.access = FileDialog.ACCESS_USERDATA if es_movil() else FileDialog.ACCESS_FILESYSTEM
	dialogo_archivo.filters = PackedStringArray(["*.osz ; Paquetes de mapas osu!"])
	dialogo_archivo.use_native_dialog = OS.get_name() == "Linux"
	dialogo_archivo.size = Vector2i(660, 400)
	dialogo_archivo.files_selected.connect(importar_paquetes_osz)
	dialogo_archivo.canceled.connect(func():
		if cursor_osu != null:
			cursor_osu.establecer_pausado(false)
			cursor_osu.reafirmar_estado()
	)
	dialogo_archivo.visibility_changed.connect(func():
		if not dialogo_archivo.visible and cursor_osu != null:
			cursor_osu.establecer_pausado(false)
			cursor_osu.reafirmar_estado()
	)
	capa_ui.add_child(dialogo_archivo)
	
	dialogo_skin = FileDialog.new()
	dialogo_skin.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialogo_skin.access = FileDialog.ACCESS_USERDATA if es_movil() else FileDialog.ACCESS_FILESYSTEM
	dialogo_skin.filters = PackedStringArray(["*.osk ; Skins de osu!"])
	dialogo_skin.use_native_dialog = OS.get_name() == "Linux"
	dialogo_skin.size = Vector2i(660, 400)
	dialogo_skin.file_selected.connect(_on_skin_importada)
	dialogo_skin.canceled.connect(func():
		if cursor_osu != null:
			cursor_osu.establecer_pausado(false)
			cursor_osu.reafirmar_estado()
	)
	dialogo_skin.visibility_changed.connect(func():
		if not dialogo_skin.visible and cursor_osu != null:
			cursor_osu.establecer_pausado(false)
			cursor_osu.reafirmar_estado()
	)
	capa_ui.add_child(dialogo_skin)
	
	dialogo_foto = FileDialog.new()
	dialogo_foto.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialogo_foto.access = FileDialog.ACCESS_USERDATA if es_movil() else FileDialog.ACCESS_FILESYSTEM
	dialogo_foto.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp, *.bmp ; Imágenes"])
	dialogo_foto.size = Vector2i(900, 560)
	# El diálogo nativo depende del portal del escritorio y en varias distros
	# no abre (o no devuelve rutas reales). Usamos siempre el FileDialog propio,
	# que con ACCESS_FILESYSTEM navega por todo el disco.
	dialogo_foto.use_native_dialog = false
	dialogo_foto.title = "Elegir foto de perfil"
	dialogo_foto.ok_button_text = "Usar esta imagen"
	dialogo_foto.cancel_button_text = "Cancelar"
	dialogo_foto.file_selected.connect(_on_foto_seleccionada)
	dialogo_foto.canceled.connect(func():
		if cursor_osu != null:
			cursor_osu.establecer_pausado(false)
			cursor_osu.reafirmar_estado()
	)
	dialogo_foto.visibility_changed.connect(func():
		if not dialogo_foto.visible and cursor_osu != null:
			cursor_osu.establecer_pausado(false)
			cursor_osu.reafirmar_estado()
	)
	capa_ui.add_child(dialogo_foto)
	
	if ResourceLoader.exists("res://osu_oficial.gd"):
		ventana_osu = load("res://osu_oficial.gd").new()
		ventana_osu.mapa_descargado.connect(escanear_biblioteca)
		capa_ui.add_child(ventana_osu)
	construir_panel_pausa()
	construir_animacion_derrota()

func construir_menu_principal():
	panel_menu_principal = Control.new()
	panel_menu_principal.name = "MenuPrincipal"
	panel_menu_principal.set_anchors_preset(Control.PRESET_FULL_RECT)
	capa_ui.add_child(panel_menu_principal)

	fondo_menu_skin = TextureRect.new()
	fondo_menu_skin.name = "FondoMenuSkin"
	fondo_menu_skin.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo_menu_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo_menu_skin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fondo_menu_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_menu_skin.visible = false
	panel_menu_principal.add_child(fondo_menu_skin)

	var velo_menu := ColorRect.new()
	velo_menu.name = "VeloMenu"
	velo_menu.color = Color(0.008, 0.014, 0.03, 0.48)
	velo_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	velo_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_menu_principal.add_child(velo_menu)

	var margen = MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	margen.add_theme_constant_override("margin_left", 26)
	margen.add_theme_constant_override("margin_right", 26)
	margen.add_theme_constant_override("margin_top", 22)
	margen.add_theme_constant_override("margin_bottom", 20)
	panel_menu_principal.add_child(margen)

	var columna = VBoxContainer.new()
	columna.add_theme_constant_override("separation", 16)
	margen.add_child(columna)

	var barra_superior = PanelContainer.new()
	barra_superior.name = "BarraPerfilYReproduccion"
	barra_superior.custom_minimum_size.y = 64
	barra_superior.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.82), Color(0.3, 0.66, 0.9, 0.38))
	)
	columna.add_child(barra_superior)

	var datos_superiores = HBoxContainer.new()
	datos_superiores.add_theme_constant_override("separation", 14)
	barra_superior.add_child(datos_superiores)

	var perfil = HBoxContainer.new()
	perfil.name = "PerfilActivoMenu"
	perfil.add_theme_constant_override("separation", 10)
	perfil.custom_minimum_size.x = 225
	datos_superiores.add_child(perfil)

	avatar_perfil_menu = TextureRect.new()
	avatar_perfil_menu.custom_minimum_size = Vector2(46, 46)
	avatar_perfil_menu.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_perfil_menu.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar_perfil_menu.texture = _textura_avatar_activo()
	perfil.add_child(avatar_perfil_menu)

	var info_perfil := VBoxContainer.new()
	info_perfil.alignment = BoxContainer.ALIGNMENT_CENTER
	info_perfil.add_theme_constant_override("separation", 2)
	perfil.add_child(info_perfil)
	lbl_perfil_menu = Label.new()
	lbl_perfil_menu.text = perfil_manager.nombre_activo()
	lbl_perfil_menu.modulate = Color(0.9, 0.94, 1.0)
	lbl_perfil_menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl_perfil_menu.add_theme_font_size_override("font_size", 17)
	info_perfil.add_child(lbl_perfil_menu)
	var lbl_perfil_tipo := Label.new()
	lbl_perfil_tipo.text = "PERFIL ACTIVO"
	lbl_perfil_tipo.add_theme_font_size_override("font_size", 9)
	lbl_perfil_tipo.modulate = Color(0.62, 0.74, 0.88)
	info_perfil.add_child(lbl_perfil_tipo)

	var espacio_izquierdo := Control.new()
	espacio_izquierdo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	datos_superiores.add_child(espacio_izquierdo)

	var reproductor_menu = HBoxContainer.new()
	reproductor_menu.name = "ReproductorMusicaMenu"
	reproductor_menu.add_theme_constant_override("separation", 7)
	reproductor_menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	datos_superiores.add_child(reproductor_menu)

	btn_cancion_anterior_menu = _crear_boton_reproductor_menu("‹", "Canción anterior")
	btn_cancion_anterior_menu.name = "CancionAnterior"
	btn_cancion_anterior_menu.pressed.connect(_cancion_anterior_menu)
	reproductor_menu.add_child(btn_cancion_anterior_menu)

	btn_cancion_play_menu = _crear_boton_reproductor_menu("Ⅱ", "Pausar canción")
	btn_cancion_play_menu.name = "ReproducirPausar"
	btn_cancion_play_menu.pressed.connect(_alternar_preview_menu)
	reproductor_menu.add_child(btn_cancion_play_menu)

	btn_cancion_siguiente_menu = _crear_boton_reproductor_menu("›", "Canción siguiente")
	btn_cancion_siguiente_menu.name = "CancionSiguiente"
	btn_cancion_siguiente_menu.pressed.connect(_cancion_siguiente_menu)
	reproductor_menu.add_child(btn_cancion_siguiente_menu)

	lbl_cancion_menu = Label.new()
	lbl_cancion_menu.name = "CancionReproduciendose"
	lbl_cancion_menu.custom_minimum_size.x = 280
	lbl_cancion_menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl_cancion_menu.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl_cancion_menu.add_theme_font_size_override("font_size", 14)
	lbl_cancion_menu.modulate = Color(0.9, 0.94, 1.0)
	reproductor_menu.add_child(lbl_cancion_menu)

	var espacio_derecho := Control.new()
	espacio_derecho.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	datos_superiores.add_child(espacio_derecho)

	lbl_skin_menu = Label.new()
	lbl_skin_menu.text = "SKIN  •  %s" % skin_manager.skin_activa
	lbl_skin_menu.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_skin_menu.modulate = Color(0.68, 0.82, 0.96)
	lbl_skin_menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl_skin_menu.custom_minimum_size.x = 170
	datos_superiores.add_child(lbl_skin_menu)
	_actualizar_reproductor_menu()

	var cuerpo := HBoxContainer.new()
	cuerpo.name = "ContenidoInicio"
	cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cuerpo.add_theme_constant_override("separation", 16)
	columna.add_child(cuerpo)

	var navegacion := PanelContainer.new()
	navegacion.name = "NavegacionInicio"
	navegacion.custom_minimum_size.x = 270
	navegacion.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.82), Color(0.28, 0.58, 0.82, 0.42))
	)
	cuerpo.add_child(navegacion)

	var menu_acciones := VBoxContainer.new()
	menu_acciones.add_theme_constant_override("separation", 9)
	navegacion.add_child(menu_acciones)

	panel_logo_beatpulse = PanelContainer.new()
	panel_logo_beatpulse.name = "LogoBeatpulse"
	panel_logo_beatpulse.custom_minimum_size.y = 102
	panel_logo_beatpulse.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.035, 0.055, 0.085, 0.98), Color(0.28, 0.65, 0.9, 0.78))
	)
	menu_acciones.add_child(panel_logo_beatpulse)

	var contenido_logo := VBoxContainer.new()
	contenido_logo.alignment = BoxContainer.ALIGNMENT_CENTER
	contenido_logo.add_theme_constant_override("separation", 2)
	panel_logo_beatpulse.add_child(contenido_logo)

	var marca_bp := Label.new()
	marca_bp.name = "MarcaBeatpulse"
	marca_bp.text = "B E A T P U L S E"
	marca_bp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marca_bp.add_theme_font_size_override("font_size", 22)
	marca_bp.modulate = Color(0.8, 0.96, 1.0)
	contenido_logo.add_child(marca_bp)

	lbl_logo_titulo = Label.new()
	lbl_logo_titulo.text = "RHYTHM STUDIO  /  EST. 2026"
	lbl_logo_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_logo_titulo.add_theme_font_size_override("font_size", 10)
	lbl_logo_titulo.modulate = Color(0.58, 0.76, 0.92)
	contenido_logo.add_child(lbl_logo_titulo)

	var lbl_nav := Label.new()
	lbl_nav.text = "ESTACIÓN"
	lbl_nav.add_theme_font_size_override("font_size", 11)
	lbl_nav.modulate = Color(0.6, 0.75, 0.91)
	menu_acciones.add_child(lbl_nav)

	var btn_jugar_menu := Button.new()
	btn_jugar_menu.text = "▶   Jugar solo"
	btn_jugar_menu.custom_minimum_size.y = 54
	btn_jugar_menu.pressed.connect(mostrar_selector_canciones)
	menu_acciones.add_child(btn_jugar_menu)
	botones_menu_principal.append(btn_jugar_menu)

	var btn_mj_menu := Button.new()
	btn_mj_menu.text = "Multijugador"
	btn_mj_menu.custom_minimum_size.y = 46
	btn_mj_menu.pressed.connect(mostrar_multijugador)
	menu_acciones.add_child(btn_mj_menu)
	botones_menu_principal.append(btn_mj_menu)

	var btn_descargar_menu := Button.new()
	btn_descargar_menu.name = "DescargarMapasMenu"
	btn_descargar_menu.text = "Descargar mapas"
	btn_descargar_menu.custom_minimum_size.y = 46
	btn_descargar_menu.pressed.connect(func():
		if ventana_osu != null:
			ventana_osu.visible = true
	)
	menu_acciones.add_child(btn_descargar_menu)
	botones_menu_principal.append(btn_descargar_menu)

	if not es_movil():
		var btn_importar_menu := Button.new()
		btn_importar_menu.name = "ImportarMapasMenu"
		btn_importar_menu.text = "Importar mapas (.osz)"
		btn_importar_menu.custom_minimum_size.y = 46
		btn_importar_menu.pressed.connect(_abrir_importacion_mapas)
		menu_acciones.add_child(btn_importar_menu)
		botones_menu_principal.append(btn_importar_menu)

	var btn_ranking_menu := Button.new()
	btn_ranking_menu.text = "Ranking y estadísticas"
	btn_ranking_menu.custom_minimum_size.y = 46
	btn_ranking_menu.pressed.connect(func(): mostrar_ranking(true))
	menu_acciones.add_child(btn_ranking_menu)
	botones_menu_principal.append(btn_ranking_menu)

	var separador_nav := HSeparator.new()
	menu_acciones.add_child(separador_nav)

	var espacio_nav := Control.new()
	espacio_nav.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_acciones.add_child(espacio_nav)

	var fila_utilidades := HBoxContainer.new()
	fila_utilidades.add_theme_constant_override("separation", 7)
	menu_acciones.add_child(fila_utilidades)

	var btn_perfiles_menu := Button.new()
	btn_perfiles_menu.text = "Perfiles"
	btn_perfiles_menu.custom_minimum_size.y = 42
	btn_perfiles_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_perfiles_menu.pressed.connect(mostrar_perfiles)
	fila_utilidades.add_child(btn_perfiles_menu)
	botones_menu_principal.append(btn_perfiles_menu)

	var btn_opciones_menu := Button.new()
	btn_opciones_menu.text = "Opciones"
	btn_opciones_menu.custom_minimum_size.y = 42
	btn_opciones_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_opciones_menu.pressed.connect(mostrar_opciones)
	fila_utilidades.add_child(btn_opciones_menu)
	botones_menu_principal.append(btn_opciones_menu)

	if not OS.has_feature("web") and not es_movil():
		var btn_salir := Button.new()
		btn_salir.text = "Salir"
		btn_salir.custom_minimum_size.y = 42
		btn_salir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_salir.pressed.connect(func(): get_tree().quit())
		fila_utilidades.add_child(btn_salir)
		botones_menu_principal.append(btn_salir)

	var panel_inicio := PanelContainer.new()
	panel_inicio.name = "PanelInicioBeatpulse"
	panel_inicio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_inicio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_inicio.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.66), Color(0.3, 0.62, 0.84, 0.32))
	)
	cuerpo.add_child(panel_inicio)

	var interior_inicio := VBoxContainer.new()
	interior_inicio.add_theme_constant_override("separation", 18)
	panel_inicio.add_child(interior_inicio)

	var lbl_sobrelinea := Label.new()
	lbl_sobrelinea.text = "TU MÚSICA  /  TU RITMO"
	lbl_sobrelinea.add_theme_font_size_override("font_size", 12)
	lbl_sobrelinea.modulate = Color(0.58, 0.82, 1.0)
	interior_inicio.add_child(lbl_sobrelinea)

	var lbl_bienvenida := Label.new()
	lbl_bienvenida.text = "Cada mapa tiene su propio pulso."
	lbl_bienvenida.add_theme_font_size_override("font_size", 34)
	lbl_bienvenida.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_bienvenida.modulate = Color(0.94, 0.97, 1.0)
	interior_inicio.add_child(lbl_bienvenida)

	var lbl_descripcion := Label.new()
	lbl_descripcion.text = "Explora tu biblioteca, ajusta la experiencia a tu skin y vuelve a superar tu mejor marca."
	lbl_descripcion.add_theme_font_size_override("font_size", 16)
	lbl_descripcion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_descripcion.modulate = Color(0.73, 0.82, 0.93)
	interior_inicio.add_child(lbl_descripcion)

	var separador_inicio := HSeparator.new()
	interior_inicio.add_child(separador_inicio)

	var datos_biblioteca := HBoxContainer.new()
	datos_biblioteca.add_theme_constant_override("separation", 12)
	interior_inicio.add_child(datos_biblioteca)

	var tarjeta_biblioteca := PanelContainer.new()
	tarjeta_biblioteca.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tarjeta_biblioteca.custom_minimum_size.y = 112
	tarjeta_biblioteca.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.03, 0.05, 0.08, 0.74), Color(0.28, 0.58, 0.82, 0.3))
	)
	datos_biblioteca.add_child(tarjeta_biblioteca)
	var datos_biblioteca_vbox := VBoxContainer.new()
	datos_biblioteca_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	datos_biblioteca_vbox.add_theme_constant_override("separation", 5)
	tarjeta_biblioteca.add_child(datos_biblioteca_vbox)
	var lbl_biblioteca_titulo := Label.new()
	lbl_biblioteca_titulo.text = "BIBLIOTECA LOCAL"
	lbl_biblioteca_titulo.add_theme_font_size_override("font_size", 11)
	lbl_biblioteca_titulo.modulate = Color(0.62, 0.76, 0.9)
	datos_biblioteca_vbox.add_child(lbl_biblioteca_titulo)
	var lbl_biblioteca_info := Label.new()
	lbl_biblioteca_info.text = "Importa mapas .osz o elige uno de tu colección."
	lbl_biblioteca_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_biblioteca_info.add_theme_font_size_override("font_size", 15)
	lbl_biblioteca_info.modulate = Color(0.9, 0.94, 1.0)
	datos_biblioteca_vbox.add_child(lbl_biblioteca_info)

	var tarjeta_skin := PanelContainer.new()
	tarjeta_skin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tarjeta_skin.custom_minimum_size.y = 112
	tarjeta_skin.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.03, 0.05, 0.08, 0.74), Color(0.28, 0.58, 0.82, 0.3))
	)
	datos_biblioteca.add_child(tarjeta_skin)
	var datos_skin_vbox := VBoxContainer.new()
	datos_skin_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	datos_skin_vbox.add_theme_constant_override("separation", 5)
	tarjeta_skin.add_child(datos_skin_vbox)
	var lbl_skin_titulo := Label.new()
	lbl_skin_titulo.text = "IDENTIDAD VISUAL"
	lbl_skin_titulo.add_theme_font_size_override("font_size", 11)
	lbl_skin_titulo.modulate = Color(0.62, 0.76, 0.9)
	datos_skin_vbox.add_child(lbl_skin_titulo)
	var lbl_skin_info := Label.new()
	lbl_skin_info.text = "Skins, sonidos y colores a tu manera."
	lbl_skin_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_skin_info.add_theme_font_size_override("font_size", 15)
	lbl_skin_info.modulate = Color(0.9, 0.94, 1.0)
	datos_skin_vbox.add_child(lbl_skin_info)

	var espacio_inicio := Control.new()
	espacio_inicio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	interior_inicio.add_child(espacio_inicio)

	var pie_menu = Label.new()
	pie_menu.text = "BEATPULSE  ·  Mapas .osz  ·  Skins .osk  ·  Tu ritmo, tus reglas"
	pie_menu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pie_menu.add_theme_font_size_override("font_size", 12)
	pie_menu.modulate = Color(0.67, 0.76, 0.89)
	columna.add_child(pie_menu)

func construir_panel_opciones():
	panel_opciones = Control.new()
	panel_opciones.name = "PantallaConfiguracion"
	panel_opciones.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_opciones.visible = false
	capa_ui.add_child(panel_opciones)

	temporizador_guardado_opciones = Timer.new()
	temporizador_guardado_opciones.name = "TemporizadorGuardadoOpciones"
	temporizador_guardado_opciones.one_shot = true
	temporizador_guardado_opciones.wait_time = 0.3
	temporizador_guardado_opciones.timeout.connect(_guardar_config_opciones)
	add_child(temporizador_guardado_opciones)

	fondo_opciones_skin = TextureRect.new()
	fondo_opciones_skin.name = "FondoOpcionesSkin"
	fondo_opciones_skin.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo_opciones_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo_opciones_skin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fondo_opciones_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_opciones_skin.visible = false
	panel_opciones.add_child(fondo_opciones_skin)

	var fondo_osc = ColorRect.new()
	fondo_osc.color = Color(0.008, 0.014, 0.03, 0.42)
	fondo_osc.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo_osc.mouse_filter = Control.MOUSE_FILTER_STOP
	panel_opciones.add_child(fondo_osc)

	panel_opciones_completo = PanelContainer.new()
	panel_opciones_completo.name = "PanelOpcionesCompleto"
	panel_opciones_completo.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_opciones_completo.offset_left = 24
	panel_opciones_completo.offset_top = 22
	panel_opciones_completo.offset_right = -24
	panel_opciones_completo.offset_bottom = -22
	panel_opciones_completo.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.018, 0.03, 0.05, 0.78), Color(0.27, 0.59, 0.79, 0.72))
	)
	panel_opciones.add_child(panel_opciones_completo)
	
	var margen = MarginContainer.new()
	margen.name = "MargenOpciones"
	margen.add_theme_constant_override("margin_left", 24)
	margen.add_theme_constant_override("margin_right", 24)
	margen.add_theme_constant_override("margin_top", 20)
	margen.add_theme_constant_override("margin_bottom", 20)
	panel_opciones_completo.add_child(margen)
	
	var vbox_root = VBoxContainer.new()
	vbox_root.add_theme_constant_override("separation", 8)
	margen.add_child(vbox_root)
	
	var barra_sup = HBoxContainer.new()
	barra_sup.add_theme_constant_override("separation", 14)
	vbox_root.add_child(barra_sup)
	
	var titulo = Label.new()
	titulo.text = "Configuración"
	titulo.add_theme_font_size_override("font_size", 28)
	titulo.modulate = Color(0.93, 0.96, 1.0)
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	barra_sup.add_child(titulo)
	
	var btn_cerrar = Button.new()
	btn_cerrar.name = "CerrarOpciones"
	btn_cerrar.text = "Cerrar  •  Esc"
	btn_cerrar.custom_minimum_size = Vector2(140, 42)
	_estilizar_boton_menu(btn_cerrar, Color(0.18, 0.25, 0.37, 0.98), 14)
	btn_cerrar.pressed.connect(func():
		_cancelar_captura_tecla()
		panel_opciones.visible = false
	)
	barra_sup.add_child(btn_cerrar)

	var subtitulo = Label.new()
	subtitulo.text = "PERSONALIZA CONTROLES, APARIENCIA, PANTALLA Y AUDIO"
	subtitulo.add_theme_font_size_override("font_size", 11)
	subtitulo.modulate = Color(0.55, 0.72, 0.88)
	vbox_root.add_child(subtitulo)
	
	var cuerpo_opciones = HBoxContainer.new()
	cuerpo_opciones.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cuerpo_opciones.add_theme_constant_override("separation", 16)
	vbox_root.add_child(cuerpo_opciones)

	var scroll = ScrollContainer.new()
	scroll.name = "OpcionesScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll)
	cuerpo_opciones.add_child(scroll)
	
	var lista = VBoxContainer.new()
	lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista.add_theme_constant_override("separation", 14)
	scroll.add_child(lista)
	var secciones_opciones: Array[Label] = []

	var lbl_sec_controles = Label.new()
	lbl_sec_controles.text = "Controles"
	lbl_sec_controles.modulate = Color(0.45, 0.88, 1.0)
	lista.add_child(lbl_sec_controles)
	secciones_opciones.append(lbl_sec_controles)
	btn_tecla_juego_1 = _crear_fila_tecla(lista, "Tecla 1", skin_manager.tecla_juego_1, 0)
	btn_tecla_juego_2 = _crear_fila_tecla(lista, "Tecla 2", skin_manager.tecla_juego_2, 1)
	lbl_estado_teclas = Label.new()
	lbl_estado_teclas.text = "Asigna las teclas de golpe como en osu!."
	lbl_estado_teclas.modulate = Color(0.75, 0.82, 0.92)
	lista.add_child(lbl_estado_teclas)
	lista.add_child(HSeparator.new())
	
	# --- Sección Skin ---
	var lbl_sec_skin = Label.new()
	lbl_sec_skin.text = "Skin (Compatible con .osk de osu!)"
	lbl_sec_skin.modulate = Color(0.45, 0.88, 1.0)
	lista.add_child(lbl_sec_skin)
	secciones_opciones.append(lbl_sec_skin)
	
	var fila_skin = BoxContainer.new()
	fila_skin.name = "FilaSeleccionSkin"
	fila_skin.add_theme_constant_override("separation", 10)
	lista.add_child(fila_skin)
	
	selector_skin = OptionButton.new()
	selector_skin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector_skin.item_selected.connect(func(idx: int):
		var nombre = selector_skin.get_item_text(idx)
		_cargar_skin_seleccionada(nombre)
	)
	fila_skin.add_child(selector_skin)
	
	var btn_imp_skin = Button.new()
	btn_imp_skin.text = "+ Importar .osk..."
	btn_imp_skin.pressed.connect(func():
		if cursor_osu != null:
			cursor_osu.establecer_pausado(true)
		if OS.has_feature("android"):
			_preparar_selector_archivos_android("osk", false)
		else:
			dialogo_skin.popup_centered()
	)
	fila_skin.add_child(btn_imp_skin)
	_refrescar_selector_skins()
	
	lista.add_child(HSeparator.new())

	if OS.has_feature("android"):
		var lbl_sec_almacenamiento = Label.new()
		lbl_sec_almacenamiento.text = "Almacenamiento del dispositivo"
		lbl_sec_almacenamiento.modulate = Color(0.45, 0.88, 1.0)
		lista.add_child(lbl_sec_almacenamiento)
		secciones_opciones.append(lbl_sec_almacenamiento)

		lbl_estado_almacenamiento = Label.new()
		lbl_estado_almacenamiento.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lista.add_child(lbl_estado_almacenamiento)

		var btn_acceso_almacenamiento = Button.new()
		btn_acceso_almacenamiento.text = "Permitir acceso a /storage"
		btn_acceso_almacenamiento.pressed.connect(func():
			if BeatpulseStorage.tiene_acceso_publico():
				_actualizar_estado_almacenamiento()
			elif not BeatpulseStorage.admite_almacenamiento_publico():
				lbl_estado_almacenamiento.text = (
					"Esta versión de Android no permite el acceso amplio. "
					+ "Puedes seguir importando desde el explorador integrado."
				)
			elif not BeatpulseStorage.solicitar_acceso_publico():
				lbl_estado_almacenamiento.text = "No se pudo abrir el permiso de almacenamiento de Android."
			else:
				lbl_estado_almacenamiento.text = (
					"Activa «Permitir administrar todos los archivos» en Ajustes y vuelve a Beatpulse. "
					+ "El explorador integrado funciona aunque no concedas este permiso."
				)
		)
		lista.add_child(btn_acceso_almacenamiento)
		_actualizar_estado_almacenamiento()
	
	# --- Sección Cursor ---
	var lbl_sec_cur = Label.new()
	lbl_sec_cur.text = "Cursor"
	lbl_sec_cur.modulate = Color(0.45, 0.88, 1.0)
	lista.add_child(lbl_sec_cur)
	secciones_opciones.append(lbl_sec_cur)
	
	_agregar_slider_opcion(lista, "Tamaño del cursor", 0.5, 2.0, 0.05, skin_manager.tamano_cursor, func(v: float): return "%.2fx" % v, func(v: float):
		skin_manager.tamano_cursor = v
	)
	_agregar_toggle_opcion(lista, "Estela del cursor", skin_manager.estela_cursor, func(on: bool):
		skin_manager.estela_cursor = on
		skin_manager.guardar_config()
	)
	_agregar_toggle_opcion(lista, "Rotar cursor", skin_manager.rotar_cursor, func(on: bool):
		skin_manager.rotar_cursor = on
		skin_manager.guardar_config()
	)
	_agregar_toggle_opcion(lista, "Expandir cursor al hacer clic", skin_manager.expandir_cursor, func(on: bool):
		skin_manager.expandir_cursor = on
		skin_manager.guardar_config()
	)
	
	lista.add_child(HSeparator.new())

	var lbl_sec_juego = Label.new()
	lbl_sec_juego.text = "Jugabilidad"
	lbl_sec_juego.modulate = Color(0.45, 0.88, 1.0)
	lista.add_child(lbl_sec_juego)
	secciones_opciones.append(lbl_sec_juego)
	_agregar_toggle_opcion(lista, "Permitir saltar intros largas (Espacio)", skin_manager.permitir_skip_intro, func(on: bool):
		skin_manager.permitir_skip_intro = on
		skin_manager.guardar_config()
		if btn_saltar_intro != null:
			btn_saltar_intro.visible = _puede_saltar_intro()
	)

	lista.add_child(HSeparator.new())

	# --- Sección Gráficos ---
	var lbl_sec_graf = Label.new()
	lbl_sec_graf.text = "Gráficos"
	lbl_sec_graf.modulate = Color(0.45, 0.88, 1.0)
	lista.add_child(lbl_sec_graf)
	secciones_opciones.append(lbl_sec_graf)
	
	_agregar_slider_opcion(lista, "Oscurecer fondo", 0.0, 1.0, 0.02, skin_manager.opacidad_fondo, func(v: float): return "%d%%" % int(round(v * 100.0)), func(v: float):
		skin_manager.opacidad_fondo = v
		_aplicar_opacidad_fondo()
	)
	_agregar_toggle_opcion(lista, "Mostrar borde del área de juego (4:3)", skin_manager.mostrar_borde_campo, func(on: bool):
		skin_manager.mostrar_borde_campo = on
		skin_manager.guardar_config()
	)
	_agregar_toggle_opcion(lista, "Mostrar contador de FPS", skin_manager.mostrar_fps, func(on: bool):
		skin_manager.mostrar_fps = on
		skin_manager.guardar_config()
	)
	var fila_fps = HBoxContainer.new()
	fila_fps.add_theme_constant_override("separation", 12)
	lista.add_child(fila_fps)
	var lbl_fps_modo = Label.new()
	lbl_fps_modo.text = "Límite de FPS"
	lbl_fps_modo.custom_minimum_size = Vector2(190, 0)
	lbl_fps_modo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fila_fps.add_child(lbl_fps_modo)
	selector_fps = OptionButton.new()
	selector_fps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector_fps.item_selected.connect(func(indice: int):
		var modo: Variant = selector_fps.get_item_metadata(indice)
		if not modo is String:
			push_error("La opción de FPS no contiene un modo válido")
			return
		skin_manager.establecer_modo_fps(modo)
	)
	fila_fps.add_child(selector_fps)
	_refrescar_selector_fps()
	var fila_vsync = HBoxContainer.new()
	fila_vsync.add_theme_constant_override("separation", 12)
	lista.add_child(fila_vsync)
	var lbl_vsync_modo = Label.new()
	lbl_vsync_modo.text = "Modo de presentación"
	lbl_vsync_modo.custom_minimum_size = Vector2(190, 0)
	lbl_vsync_modo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fila_vsync.add_child(lbl_vsync_modo)
	selector_vsync = OptionButton.new()
	selector_vsync.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector_vsync.item_selected.connect(func(indice: int):
		var modo: Variant = selector_vsync.get_item_metadata(indice)
		if not modo is String:
			push_error("La opción de presentación no contiene un modo válido")
			return
		skin_manager.establecer_modo_vsync(modo)
	)
	fila_vsync.add_child(selector_vsync)
	_refrescar_selector_vsync()
	var lbl_fps_ayuda = Label.new()
	if OS.has_feature("android"):
		lbl_fps_ayuda.text = (
			"Ilimitados elimina el tope interno y solicita el refresco máximo del móvil; "
			+ "el FPS visible no puede superar los Hz físicos de la pantalla. VSync sigue siendo independiente."
		)
	else:
		lbl_fps_ayuda.text = "VSync limita al monitor; Mailbox permite más FPS sin tearing; Desactivado puede causar tearing. El límite de FPS se ajusta aparte."
	lbl_fps_ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_fps_ayuda.modulate = Color(0.65, 0.72, 0.84)
	lista.add_child(lbl_fps_ayuda)
	_agregar_toggle_opcion(lista, "Reproducir videos de los mapas", skin_manager.mostrar_videos, func(on: bool):
		skin_manager.mostrar_videos = on
		skin_manager.guardar_config()
		if not on:
			detener_video()
		elif indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
			var m = biblioteca_mapas[indice_mapa_sel]
			cargar_fondo_desde_osz(m["ruta"], m["dificultades"][indice_dif_sel]["archivo"])
	)
	var fila_aspecto_video = HBoxContainer.new()
	fila_aspecto_video.add_theme_constant_override("separation", 12)
	lista.add_child(fila_aspecto_video)
	var lbl_aspecto_video = Label.new()
	lbl_aspecto_video.text = "Aspecto del video"
	lbl_aspecto_video.custom_minimum_size = Vector2(190, 0)
	lbl_aspecto_video.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fila_aspecto_video.add_child(lbl_aspecto_video)
	var selector_aspecto_video = OptionButton.new()
	selector_aspecto_video.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector_aspecto_video.add_item("Proporción original")
	selector_aspecto_video.set_item_metadata(0, "original")
	selector_aspecto_video.add_item("Estirar a pantalla")
	selector_aspecto_video.set_item_metadata(1, "stretch")
	selector_aspecto_video.item_selected.connect(func(indice: int):
		var modo: Variant = selector_aspecto_video.get_item_metadata(indice)
		if not modo is String:
			push_error("La opción de aspecto de video no contiene un modo válido")
			return
		if skin_manager.establecer_modo_aspecto_video(modo):
			_aplicar_modo_aspecto_video()
	)
	fila_aspecto_video.add_child(selector_aspecto_video)
	selector_aspecto_video.select(1 if skin_manager.modo_aspecto_video == "stretch" else 0)
	if not OS.has_feature("web") and not OS.has_feature("android") and not OS.has_feature("ios"):
		var fila_resolucion = HBoxContainer.new()
		fila_resolucion.add_theme_constant_override("separation", 12)
		lista.add_child(fila_resolucion)
		var lbl_resolucion = Label.new()
		lbl_resolucion.text = "Resolución de ventana"
		lbl_resolucion.custom_minimum_size = Vector2(190, 0)
		lbl_resolucion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fila_resolucion.add_child(lbl_resolucion)
		selector_resolucion = OptionButton.new()
		selector_resolucion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		selector_resolucion.item_selected.connect(func(indice: int):
			var resolucion: Variant = selector_resolucion.get_item_metadata(indice)
			if not resolucion is Vector2i:
				push_error("La opción de resolución no contiene un tamaño válido")
				return
			skin_manager.resolucion_ventana = resolucion
			skin_manager.guardar_config()
		)
		fila_resolucion.add_child(selector_resolucion)
		_refrescar_selector_resoluciones()
		var lbl_resolucion_ayuda = Label.new()
		lbl_resolucion_ayuda.text = "En pantalla completa se usa la resolución del monitor."
		lbl_resolucion_ayuda.modulate = Color(0.65, 0.72, 0.84)
		lista.add_child(lbl_resolucion_ayuda)
		_agregar_toggle_opcion(lista, "Pantalla completa", skin_manager.pantalla_completa, func(on: bool):
			skin_manager.pantalla_completa = on
			skin_manager.guardar_config()
		)
		
	lista.add_child(HSeparator.new())
	
	# --- Sección Audio ---
	var lbl_sec_aud = Label.new()
	lbl_sec_aud.text = "Audio"
	lbl_sec_aud.modulate = Color(0.45, 0.88, 1.0)
	lista.add_child(lbl_sec_aud)
	secciones_opciones.append(lbl_sec_aud)
	
	_agregar_slider_opcion(lista, "Volumen de música", 0.0, 1.0, 0.02, skin_manager.volumen_musica, func(v: float): return "%d%%" % int(round(v * 100.0)), func(v: float):
		skin_manager.volumen_musica = v
		_actualizar_volumen_musica()
	)
	_agregar_slider_opcion(lista, "Volumen de hitsounds", 0.0, 1.0, 0.02, skin_manager.volumen_efectos, func(v: float): return "%d%%" % int(round(v * 100.0)), func(v: float):
		skin_manager.volumen_efectos = v
		_actualizar_volumen_efectos()
	)
	slider_offset_global = _agregar_slider_opcion(lista, "Offset global", -500.0, 500.0, 1.0, skin_manager.offset_global_ms, func(v: float): return "%+.0f ms" % v, func(v: float):
		skin_manager.offset_global_ms = v
		_actualizar_labels_offset()
	)
	var lbl_offset_ayuda = Label.new()
	lbl_offset_ayuda.text = "Global: positivo adelanta los objetos. Local: positivo los retrasa. El ajuste local se comparte entre dificultades del mismo audio."
	lbl_offset_ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_offset_ayuda.modulate = Color(0.65, 0.72, 0.84)
	lista.add_child(lbl_offset_ayuda)

	var lateral = PanelContainer.new()
	lateral.name = "NavegacionOpciones"
	lateral.custom_minimum_size.x = 195
	lateral.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lateral.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(		Color(0.055, 0.075, 0.12, 0.84), Color(0.2, 0.45, 0.63, 0.5))
	)
	cuerpo_opciones.add_child(lateral)
	cuerpo_opciones.move_child(lateral, 0)

	var contenido_lateral = VBoxContainer.new()
	contenido_lateral.add_theme_constant_override("separation", 10)
	lateral.add_child(contenido_lateral)

	var marca_lateral = Label.new()
	marca_lateral.text = "BEATPULSE"
	marca_lateral.add_theme_font_size_override("font_size", 19)
	marca_lateral.modulate = Color(0.48, 0.88, 1.0)
	contenido_lateral.add_child(marca_lateral)

	var lbl_indicacion_lateral = Label.new()
	lbl_indicacion_lateral.text = "PREFERENCIAS"
	lbl_indicacion_lateral.add_theme_font_size_override("font_size", 11)
	lbl_indicacion_lateral.modulate = Color(0.62, 0.72, 0.87)
	contenido_lateral.add_child(lbl_indicacion_lateral)
	contenido_lateral.add_child(HSeparator.new())

	var nombres_secciones = ["Controles", "Skin"]
	if OS.has_feature("android"):
		nombres_secciones.append("Almacenamiento")
	nombres_secciones.append_array(["Cursor", "Jugabilidad", "Gráficos", "Audio"])
	for i in range(secciones_opciones.size()):
		var boton_seccion = Button.new()
		boton_seccion.text = nombres_secciones[i]
		boton_seccion.custom_minimum_size.y = 40
		boton_seccion.pressed.connect(scroll.ensure_control_visible.bind(secciones_opciones[i]))
		_estilizar_boton_menu(boton_seccion, Color(0.11, 0.16, 0.25, 0.9), 14)
		contenido_lateral.add_child(boton_seccion)

	var espacio_lateral = Control.new()
	espacio_lateral.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contenido_lateral.add_child(espacio_lateral)

	var lbl_guardado = Label.new()
	lbl_guardado.text = "Los cambios se guardan automáticamente."
	lbl_guardado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_guardado.add_theme_font_size_override("font_size", 12)
	lbl_guardado.modulate = Color(0.65, 0.76, 0.88)
	contenido_lateral.add_child(lbl_guardado)

	var separador_lateral = VSeparator.new()
	separador_lateral.name = "SeparadorNavegacionOpciones"
	cuerpo_opciones.add_child(separador_lateral)
	cuerpo_opciones.move_child(separador_lateral, 1)
	panel_opciones.resized.connect(_actualizar_layout_opciones)
	_actualizar_layout_opciones()

func _actualizar_layout_opciones() -> void:
	if panel_opciones == null:
		return
	var ancho := panel_opciones.size.x
	var alto := panel_opciones.size.y
	if ancho <= 0.0:
		ancho = get_viewport_rect().size.x
	var lateral := panel_opciones.find_child("NavegacionOpciones", true, false) as PanelContainer
	var separador := panel_opciones.find_child(
		"SeparadorNavegacionOpciones",
		true,
		false
	) as VSeparator
	var margen := panel_opciones.find_child("MargenOpciones", true, false) as MarginContainer
	var panel_completo := panel_opciones_completo
	var navegacion_visible := ancho >= 920.0
	if lateral != null:
		lateral.visible = navegacion_visible
		lateral.custom_minimum_size.x = minf(195.0, ancho * 0.2)
	if separador != null:
		separador.visible = navegacion_visible
	if margen != null:
		var padding := 12 if ancho < 720.0 else 24
		margen.add_theme_constant_override("margin_left", padding)
		margen.add_theme_constant_override("margin_right", padding)
		margen.add_theme_constant_override("margin_top", 12 if alto < 560.0 else 20)
		margen.add_theme_constant_override("margin_bottom", 12 if alto < 560.0 else 20)
	if panel_completo != null:
		var padding := 12 if ancho < 720.0 else 24
		panel_completo.offset_left = padding
		panel_completo.offset_right = -padding
		panel_completo.offset_top = 12 if alto < 560.0 else 22
		panel_completo.offset_bottom = -12 if alto < 560.0 else -22
	var scroll := panel_opciones.find_child("OpcionesScroll", true, false) as ScrollContainer
	if scroll == null:
		return
	var ancho_etiqueta := 110.0 if ancho < 720.0 else (145.0 if ancho < 1080.0 else 190.0)
	for fila in scroll.find_children("*", "HBoxContainer", true, false):
		var primera_etiqueta := true
		for control in fila.get_children():
			if control is Label and primera_etiqueta:
				control.custom_minimum_size.x = ancho_etiqueta
				primera_etiqueta = false
			elif control is HSlider:
				control.custom_minimum_size.x = 96.0 if ancho < 720.0 else 180.0
	var fila_skin := panel_opciones.find_child("FilaSeleccionSkin", true, false) as BoxContainer
	if fila_skin != null:
		fila_skin.vertical = ancho < 560.0

func _crear_fila_tecla(padre: VBoxContainer, etiqueta: String, tecla: int, indice: int) -> Button:
	var fila = HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	padre.add_child(fila)
	var lbl = Label.new()
	lbl.text = etiqueta
	lbl.custom_minimum_size = Vector2(190, 0)
	fila.add_child(lbl)
	var boton = Button.new()
	boton.text = OS.get_keycode_string(tecla)
	boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boton.custom_minimum_size = Vector2(180, 36)
	boton.pressed.connect(_iniciar_captura_tecla.bind(indice))
	fila.add_child(boton)
	return boton

func _actualizar_botones_teclas():
	if btn_tecla_juego_1 != null:
		btn_tecla_juego_1.text = "Presiona una tecla..." if indice_tecla_captura == 0 else OS.get_keycode_string(skin_manager.tecla_juego_1)
	if btn_tecla_juego_2 != null:
		btn_tecla_juego_2.text = "Presiona una tecla..." if indice_tecla_captura == 1 else OS.get_keycode_string(skin_manager.tecla_juego_2)

func _iniciar_captura_tecla(indice: int):
	indice_tecla_captura = indice
	if lbl_estado_teclas != null:
		lbl_estado_teclas.text = "Pulsa la nueva tecla (Esc para cancelar)."
		lbl_estado_teclas.modulate = Color(0.75, 0.82, 0.92)
	_actualizar_botones_teclas()

func _cancelar_captura_tecla():
	indice_tecla_captura = -1
	_actualizar_botones_teclas()

func _guardar_tecla_capturada(tecla: int):
	if indice_tecla_captura == 0:
		skin_manager.tecla_juego_1 = tecla
	else:
		skin_manager.tecla_juego_2 = tecla
	skin_manager.guardar_config()
	configurar_jugadores_locales()
	indice_tecla_captura = -1
	_actualizar_botones_teclas()
	if lbl_estado_teclas != null:
		lbl_estado_teclas.text = "Controles guardados."
		lbl_estado_teclas.modulate = Color(0.45, 0.88, 1.0)

func _programar_guardado_config_opciones():
	guardado_opciones_pendiente = true
	if temporizador_guardado_opciones != null:
		temporizador_guardado_opciones.start()

func _guardar_config_opciones():
	if not guardado_opciones_pendiente:
		return
	guardado_opciones_pendiente = false
	if temporizador_guardado_opciones != null:
		temporizador_guardado_opciones.stop()
	if skin_manager != null:
		skin_manager.guardar_config()

func _agregar_slider_opcion(padre: VBoxContainer, texto: String, v_min: float, v_max: float, paso: float, inicial: float, formateador: Callable, al_cambiar: Callable) -> HSlider:
	var fila = HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	padre.add_child(fila)
	
	var lbl = Label.new()
	lbl.text = texto
	lbl.custom_minimum_size = Vector2(190, 0)
	fila.add_child(lbl)
	
	var slider = HSlider.new()
	slider.min_value = v_min
	slider.max_value = v_max
	slider.step = paso
	slider.value = clampf(inicial, v_min, v_max)
	slider.custom_minimum_size = Vector2(180, 36)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	slider.focus_mode = Control.FOCUS_ALL
	fila.add_child(slider)
	var estado_arrastre := {"activo": false}
	
	var lbl_val = Label.new()
	lbl_val.text = formateador.call(slider.value)
	lbl_val.custom_minimum_size = Vector2(56, 0)
	lbl_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fila.add_child(lbl_val)
	
	slider.drag_started.connect(func():
		estado_arrastre["activo"] = true
		if temporizador_guardado_opciones != null:
			temporizador_guardado_opciones.stop()
	)
	slider.value_changed.connect(func(v: float):
		lbl_val.text = formateador.call(v)
		al_cambiar.call(v)
		guardado_opciones_pendiente = true
		if not estado_arrastre["activo"]:
			_programar_guardado_config_opciones()
	)
	slider.drag_ended.connect(func(cambio: bool):
		estado_arrastre["activo"] = false
		if cambio:
			_guardar_config_opciones()
		elif guardado_opciones_pendiente:
			_programar_guardado_config_opciones()
	)
	slider.focus_exited.connect(_guardar_config_opciones)
	return slider

func _agregar_toggle_opcion(
	padre: VBoxContainer,
	texto: String,
	inicial: bool,
	al_cambiar: Callable
) -> CheckButton:
	var chk = CheckButton.new()
	chk.text = texto
	chk.button_pressed = inicial
	chk.toggled.connect(al_cambiar)
	padre.add_child(chk)
	return chk

func _refrescar_selector_skins():
	if selector_skin == null or skin_manager == null:
		return
	selector_skin.clear()
	var skins = skin_manager.escanear_skins()
	var idx_sel = 0
	for i in range(skins.size()):
		selector_skin.add_item(skins[i])
		if skins[i] == skin_manager.skin_activa:
			idx_sel = i
	selector_skin.select(idx_sel)

func _cargar_skin_seleccionada(nombre: String) -> void:
	if selector_skin != null:
		selector_skin.disabled = true
	await skin_manager.cargar_skin_progresivamente(nombre)
	skin_manager.guardar_config()
	_refrescar_selector_skins()
	if selector_skin != null:
		selector_skin.disabled = false


func _configurar_selector_archivos_android() -> void:
	if not Engine.has_singleton("BeatpulseVideo"):
		return
	_plugin_android_archivos = Engine.get_singleton("BeatpulseVideo")
	if _plugin_android_archivos.has_signal("file_picker_completed"):
		_plugin_android_archivos.file_picker_completed.connect(_on_selector_archivos_android_completado)
	if _plugin_android_archivos.has_signal("file_picker_error"):
		_plugin_android_archivos.file_picker_error.connect(_on_selector_archivos_android_error)


func _abrir_selector_archivos_android(extension: String, permitir_multiple: bool) -> void:
	if _plugin_android_archivos == null:
		_on_selector_archivos_android_error("El selector de archivos de Android no está incluido en esta exportación.")
		return
	_tipo_importacion_android = extension
	var directorio := ProjectSettings.globalize_path(BeatpulseStorage.directorio_importados())
	var error_directorio := DirAccess.make_dir_recursive_absolute(directorio)
	if error_directorio != OK:
		_on_selector_archivos_android_error(
			"No se pudo preparar la carpeta de importación (error %d)." % error_directorio
		)
		return
	if not bool(_plugin_android_archivos.openDocumentPicker(
		directorio,
		extension,
		permitir_multiple
	)):
		_on_selector_archivos_android_error("Ya hay un selector de archivos abierto.")


func _preparar_selector_archivos_android(extension: String, permitir_multiple: bool) -> void:
	if _plugin_android_archivos == null:
		_on_selector_archivos_android_error("El selector de archivos de Android no está incluido en esta exportación.")
		return
	if lbl_info_sel != null:
		lbl_info_sel.text = (
			"Selecciona el archivo en el explorador del sistema. "
			+ "Sin permiso de almacenamiento, se importará al espacio privado de Beatpulse."
		)
	_abrir_selector_archivos_android(extension, permitir_multiple)

func _actualizar_estado_almacenamiento() -> void:
	var tiene_acceso := BeatpulseStorage.tiene_acceso_publico()
	if lbl_estado_almacenamiento != null:
		if tiene_acceso:
			lbl_estado_almacenamiento.text = (
				"Acceso activo. Mapas y skins se guardan en "
				+ "/storage/emulated/0/Beatpulse/mapas y /storage/emulated/0/Beatpulse/skins."
			)
		else:
			lbl_estado_almacenamiento.text = (
				"Usa el explorador integrado para importar archivos. "
				+ "Sin permiso amplio, Beatpulse los guarda en su espacio privado."
			)
	if tiene_acceso and not jugando:
		var raiz_publica := BeatpulseStorage.directorio_publico()
		for subdirectorio in ["mapas", "skins", "importados"]:
			var ruta := ProjectSettings.globalize_path(raiz_publica.path_join(subdirectorio))
			var error_directorio := DirAccess.make_dir_recursive_absolute(ruta)
			if error_directorio != OK:
				var mensaje := "No se pudo preparar %s (error %d)." % [ruta, error_directorio]
				push_error(mensaje)
				if lbl_estado_almacenamiento != null:
					lbl_estado_almacenamiento.text = mensaje
				return
	if tiene_acceso == _acceso_publico_almacenamiento_anterior:
		return
	_acceso_publico_almacenamiento_anterior = tiene_acceso
	if not jugando:
		escanear_biblioteca()
		if skin_manager != null:
			_refrescar_selector_skins()

func _on_selector_archivos_android_completado(extension: String, rutas_json: String) -> void:
	if extension != _tipo_importacion_android:
		return
	_tipo_importacion_android = ""
	var rutas = JSON.parse_string(rutas_json)
	if typeof(rutas) != TYPE_ARRAY:
		if extension == "image":
			_perfil_para_foto = ""
		_on_selector_archivos_android_error("El selector del sistema devolvió una lista de archivos inválida.")
		return
	var importados := PackedStringArray()
	for ruta in rutas:
		if typeof(ruta) == TYPE_STRING and FileAccess.file_exists(str(ruta)):
			importados.append(str(ruta))
	if extension == "osz" and not importados.is_empty():
		importar_paquetes_osz(importados)
	elif extension == "osk":
		for ruta in importados:
			_on_skin_importada(ruta)
	elif extension == "image":
		if importados.is_empty():
			_perfil_para_foto = ""
		else:
			_on_foto_seleccionada(importados[0])
	for ruta in importados:
		DirAccess.remove_absolute(str(ruta))
	if importados.is_empty() and lbl_info_sel != null:
		lbl_info_sel.text = "No se seleccionaron archivos para importar."
	if cursor_osu != null:
		cursor_osu.establecer_pausado(false)
		cursor_osu.reafirmar_estado()


func _on_selector_archivos_android_error(mensaje: String) -> void:
	if _tipo_importacion_android == "image":
		_perfil_para_foto = ""
	_tipo_importacion_android = ""
	push_error(mensaje)
	if lbl_info_sel != null:
		lbl_info_sel.text = mensaje
	if cursor_osu != null:
		cursor_osu.establecer_pausado(false)
		cursor_osu.reafirmar_estado()


func _on_skin_importada(ruta: String):
	var nombre = skin_manager.importar_osk(ruta)
	if nombre != "":
		await _cargar_skin_seleccionada(nombre)

func mostrar_menu_principal():
	_juego_esperando_video = false
	panel_menu_principal.visible = true
	panel_selector.visible = false
	panel_opciones.visible = false
	panel_multijugador.visible = false
	panel_perfiles.visible = false
	panel_ranking.visible = false
	_seleccionando_mapa_mj = false
	if btn_mj_volver_selector != null:
		btn_mj_volver_selector.visible = false
	_actualizar_reproductor_menu()

func mostrar_selector_canciones():
	panel_menu_principal.visible = false
	panel_selector.visible = true
	panel_opciones.visible = false
	panel_multijugador.visible = false
	panel_perfiles.visible = false
	panel_ranking.visible = false

func _volver_desde_selector():
	if _seleccionando_mapa_mj:
		_volver_a_sala_mj()
	else:
		mostrar_menu_principal()

func _abrir_selector_mapa_mj():
	_seleccionando_mapa_mj = true
	panel_menu_principal.visible = false
	panel_opciones.visible = false
	panel_perfiles.visible = false
	panel_ranking.visible = false
	if btn_mj_volver_selector != null:
		btn_mj_volver_selector.visible = true
	panel_multijugador.visible = false
	mostrar_selector_canciones()
	if boton_jugar != null:
		boton_jugar.disabled = true

func _volver_a_sala_mj():
	_seleccionando_mapa_mj = false
	panel_menu_principal.visible = false
	panel_opciones.visible = false
	panel_perfiles.visible = false
	panel_ranking.visible = false
	btn_volver.visible = false
	if btn_mj_volver_selector != null:
		btn_mj_volver_selector.visible = false
	if boton_jugar != null:
		boton_jugar.disabled = indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size()
	panel_selector.visible = false
	panel_multijugador.visible = true
	_refrescar_panel_multijugador()

func mostrar_opciones():
	_juego_esperando_video = false
	_refrescar_selector_skins()
	_refrescar_selector_resoluciones()
	_refrescar_selector_fps()
	_refrescar_selector_vsync()
	panel_opciones.visible = true

func _refrescar_selector_fps():
	if selector_fps == null or skin_manager == null:
		return
	selector_fps.clear()
	var opciones = [
		{"texto": "Ilimitados", "modo": "unlimited"},
		{"texto": "30 FPS", "modo": "30"},
		{"texto": "60 FPS", "modo": "60"},
		{"texto": "90 FPS", "modo": "90"},
		{"texto": "120 FPS", "modo": "120"},
		{"texto": "144 FPS", "modo": "144"},
		{"texto": "165 FPS", "modo": "165"},
		{"texto": "240 FPS", "modo": "240"},
		{"texto": "360 FPS", "modo": "360"}
	]
	for opcion in opciones:
		selector_fps.add_item(opcion["texto"])
		var indice = selector_fps.item_count - 1
		selector_fps.set_item_metadata(indice, opcion["modo"])
		if opcion["modo"] == skin_manager.modo_fps:
			selector_fps.select(indice)

func _refrescar_selector_vsync():
	if selector_vsync == null or skin_manager == null:
		return
	selector_vsync.clear()
	var opciones = [
		{"texto": "VSync", "modo": "enabled"},
		{"texto": "Mailbox", "modo": "mailbox"},
		{"texto": "Desactivado", "modo": "disabled"}
	]
	for opcion in opciones:
		selector_vsync.add_item(opcion["texto"])
		var indice = selector_vsync.item_count - 1
		selector_vsync.set_item_metadata(indice, opcion["modo"])
		if opcion["modo"] == skin_manager.modo_vsync:
			selector_vsync.select(indice)

func _refrescar_selector_resoluciones():
	if selector_resolucion == null or skin_manager == null:
		return
	selector_resolucion.clear()
	for resolucion in skin_manager.obtener_resoluciones_ventana():
		selector_resolucion.add_item("%d x %d" % [resolucion.x, resolucion.y])
		var indice = selector_resolucion.item_count - 1
		selector_resolucion.set_item_metadata(indice, resolucion)
		if resolucion == skin_manager.resolucion_ventana:
			selector_resolucion.select(indice)

# --- PEGA LA PARTE 2 DE juego.gd DEBAJO DE ESTA LÍNEA ---
func importar_paquetes_osz(rutas: PackedStringArray):
	var ultimo_importado = ""
	var directorio_destino := BeatpulseStorage.directorio_mapas_importacion()
	var error_directorio := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(directorio_destino)
	)
	if error_directorio != OK:
		push_error("No se pudo preparar la carpeta de mapas (error %d)." % error_directorio)
		return
	for r in rutas:
		var ruta_global = ProjectSettings.globalize_path(r)
		var destino = "%s/%s" % [directorio_destino, ruta_global.get_file()]
		var bytes = FileAccess.get_file_as_bytes(ruta_global)
		if bytes.size() > 0:
			var f = FileAccess.open(destino, FileAccess.WRITE)
			if f != null:
				f.store_buffer(bytes)
				f.close()
				ultimo_importado = destino
			else:
				push_error("No se pudo guardar el mapa importado: %s" % destino)
	escanear_biblioteca(ultimo_importado)

func escanear_biblioteca(seleccionar_ruta: String = ""):
	biblioteca_mapas.clear()
	cache_ids_biblioteca.clear()
	var archivos_vistos: Dictionary = {}
	for ruta_directorio in BeatpulseStorage.directorios_mapas():
		var dir = DirAccess.open(ruta_directorio)
		if dir == null:
			continue
		dir.list_dir_begin()
		var nombre = dir.get_next()
		while nombre != "":
			if (
				not dir.current_is_dir()
				and nombre.to_lower().ends_with(".osz")
				and not archivos_vistos.has(nombre.to_lower())
			):
				var ruta_mapa := "%s/%s" % [ruta_directorio, nombre]
				var info = leer_metadatos_osz(ruta_mapa)
				if info != null:
					biblioteca_mapas.append(info)
					archivos_vistos[nombre.to_lower()] = true
			nombre = dir.get_next()
		dir.list_dir_end()
			
	biblioteca_mapas.sort_custom(func(a, b): return a["titulo"].naturalnocasecmp_to(b["titulo"]) < 0)
	
	if biblioteca_mapas.is_empty():
		indice_mapa_sel = -1
		preview_menu_pausado = false
		$AudioStreamPlayer.stop()
		$AudioStreamPlayer.stream = null
		ruta_audio_preview = ""
		lbl_titulo_sel.text = "Sin mapas aún"
		lbl_info_sel.text = "Importa un paquete .osz o descarga mapas para empezar."
		_actualizar_resumen_mejor_dificultad({}, {})
		_refrescar_acciones_biblioteca()
		construir_lista_visual()
		_actualizar_reproductor_menu()
		return
		
	var nuevo_idx = _elegir_indice_mapa_inicial(seleccionar_ruta)
	seleccionar_cancion(nuevo_idx, 0)

func _elegir_indice_mapa_inicial(seleccionar_ruta: String = "") -> int:
	if biblioteca_mapas.is_empty():
		return -1
	if seleccionar_ruta != "":
		for i in range(biblioteca_mapas.size()):
			if biblioteca_mapas[i]["ruta"] == seleccionar_ruta:
				return i
		return 0
	if indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
		return indice_mapa_sel
	return randi_range(0, biblioteca_mapas.size() - 1)

func leer_metadatos_osz(ruta: String):
	var zip = ZIPReader.new()
	if zip.open(ruta) != OK:
		return null
		
	var titulo = ruta.get_file().get_basename()
	var artista = "Artista desconocido"
	var creador = "Mapper"
	var preview_ms = -1
	var difs = []
	
	for archivo in zip.get_files():
		if archivo.to_lower().ends_with(".osu"):
			var texto = zip.read_file(archivo).get_string_from_utf8()
			var version = archivo.get_file().get_basename()
			var seccion = ""
			var modo = 0
			var notas = 0
			var cs = 4.0
			var ar = 5.0
			var od := 5.0
			var hp := 5.0
			var tiene_ar := false
			var circulos := 0
			var sliders := 0
			var ruletas := 0
			var primer_objeto := INF
			var ultimo_objeto := -INF
			var bpms: Array[float] = []
			var cambios_bpm: Array[Vector2] = []
			var nombre_audio = ""
			var nombre_fondo = ""
			var beatmapset_id := 0
			
			for linea_cruda in texto.split("\n"):
				var linea = linea_cruda.strip_edges()
				if linea.begins_with("[") and linea.ends_with("]"):
					seccion = linea
					continue
				if seccion == "[General]":
					if linea.begins_with("Mode:"):
						modo = int(linea.split(":", true, 1)[1].strip_edges())
					elif linea.begins_with("AudioFilename:"):
						nombre_audio = linea.split(":", true, 1)[1].strip_edges()
					elif linea.begins_with("PreviewTime:"):
						var pv = int(linea.split(":", true, 1)[1].strip_edges())
						if pv >= 0:
							preview_ms = pv
				elif seccion == "[Metadata]":
					if linea.begins_with("Title:"):
						titulo = linea.split(":", true, 1)[1].strip_edges()
					elif linea.begins_with("Artist:"):
						artista = linea.split(":", true, 1)[1].strip_edges()
					elif linea.begins_with("Creator:"):
						creador = linea.split(":", true, 1)[1].strip_edges()
					elif linea.begins_with("Version:"):
						version = linea.split(":", true, 1)[1].strip_edges()
					elif linea.begins_with("BeatmapSetID:"):
						beatmapset_id = maxi(0, int(linea.split(":", true, 1)[1].strip_edges()))
				elif seccion == "[Difficulty]":
					if linea.begins_with("CircleSize:"):
						cs = float(linea.split(":", true, 1)[1])
					elif linea.begins_with("ApproachRate:"):
						ar = float(linea.split(":", true, 1)[1])
						tiene_ar = true
					elif linea.begins_with("OverallDifficulty:"):
						od = float(linea.split(":", true, 1)[1])
					elif linea.begins_with("HPDrainRate:"):
						hp = float(linea.split(":", true, 1)[1])
				elif seccion == "[TimingPoints]" and linea != "" and not linea.begins_with("//"):
					var campos_timing := linea.split(",")
					if campos_timing.size() >= 2 and campos_timing[0].is_valid_float() and campos_timing[1].is_valid_float():
						var beat := float(campos_timing[1])
						if beat > 0.0:
							var bpm_actual := 60000.0 / beat
							bpms.append(bpm_actual)
							cambios_bpm.append(Vector2(float(campos_timing[0]), bpm_actual))
				elif seccion == "[Events]" and nombre_fondo.is_empty() and linea.begins_with("0,0,"):
					var inicio := linea.find("\"")
					var fin := linea.find("\"", inicio + 1)
					if inicio >= 0 and fin > inicio:
						nombre_fondo = linea.substr(inicio + 1, fin - inicio - 1).replace("\\", "/").to_lower()
				elif seccion == "[HitObjects]" and linea != "" and not linea.begins_with("//"):
					var campos := linea.split(",")
					if campos.size() < 5 or not campos[2].is_valid_float() or not campos[3].is_valid_int():
						continue
					var tipo := int(campos[3])
					var tiempo := float(campos[2])
					if (tipo & 1) != 0:
						circulos += 1
					elif (tipo & 2) != 0:
						sliders += 1
					elif (tipo & 8) != 0:
						ruletas += 1
					else:
						continue
					notas += 1
					primer_objeto = minf(primer_objeto, tiempo)
					ultimo_objeto = maxf(ultimo_objeto, tiempo)
					
			if modo == 0:
				if not tiene_ar:
					ar = od
				var identificador_offset = "%s|%s|%s" % [
					titulo.strip_edges().to_lower(),
					artista.strip_edges().to_lower(),
					nombre_audio.strip_edges().to_lower()
				]
				difs.append({
					"archivo": archivo,
					"fondo": nombre_fondo,
					"offset_id": str(hash(identificador_offset)),
					"version": version,
					"beatmapset_id": beatmapset_id,
					"notas": notas,
					"cs": cs,
					"ar": ar,
					"od": od,
					"hp": hp,
					"circulos": circulos,
					"sliders": sliders,
					"ruletas": ruletas,
					"duracion_objetos": maxf(0.0, (ultimo_objeto - primer_objeto) / 1000.0) if notas > 0 else 0.0,
					"bpm_min": bpms.min() if not bpms.is_empty() else 0.0,
					"bpm_max": bpms.max() if not bpms.is_empty() else 0.0,
					"bpm_principal": _bpm_principal_selector(cambios_bpm, primer_objeto, ultimo_objeto) if notas > 0 else 0.0
				})
				
	zip.close()
	if difs.is_empty():
		return null
		
	difs.sort_custom(func(a, b): return a["notas"] < b["notas"])
	return {
		"ruta": ruta,
		"titulo": titulo,
		"artista": artista,
		"creador": creador,
		"preview_ms": preview_ms,
		"dificultades": difs
	}

func _bpm_principal_selector(cambios: Array[Vector2], inicio: float, fin: float) -> float:
	if cambios.is_empty():
		return 0.0
	cambios.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var principal := roundi(cambios[0].y)
	for cambio in cambios:
		if cambio.x > inicio:
			break
		principal = roundi(cambio.y)
	if fin <= inicio:
		return float(principal)
	var duraciones := {}
	for i in range(cambios.size()):
		var desde := maxf(inicio, cambios[i].x)
		var hasta := minf(fin, cambios[i + 1].x if i + 1 < cambios.size() else fin)
		var bpm := roundi(cambios[i].y)
		duraciones[bpm] = float(duraciones.get(bpm, 0.0)) + maxf(0.0, hasta - desde)
	var mayor := 0.0
	for bpm in duraciones:
		if duraciones[bpm] > mayor:
			principal = bpm
			mayor = duraciones[bpm]
	return float(principal)

func _calcular_estrellas_dificultad(mapa: Dictionary, dificultad: Dictionary) -> float:
	var ruta := str(mapa.get("ruta", ""))
	var archivo := str(dificultad.get("archivo", ""))
	if ruta.is_empty() or archivo.is_empty():
		return -1.0
	var zip := ZIPReader.new()
	if zip.open(ruta) != OK:
		push_warning("No se pudo abrir el mapa para estimar estrellas: %s" % ruta)
		return -1.0
	var contenido := zip.read_file(archivo).get_string_from_utf8()
	zip.close()
	if contenido.is_empty():
		push_warning("No se pudo leer la dificultad para estimar estrellas: %s" % archivo)
		return -1.0
	var objetos: Array[Dictionary] = []
	var en_objetos := false
	for linea_cruda in contenido.split("\n"):
		var linea := linea_cruda.strip_edges()
		if linea.begins_with("[") and linea.ends_with("]"):
			en_objetos = linea == "[HitObjects]"
			continue
		if not en_objetos or linea.is_empty() or linea.begins_with("//"):
			continue
		var campos := linea.split(",")
		if campos.size() < 5 or not campos[0].is_valid_float() or not campos[1].is_valid_float() or not campos[2].is_valid_float() or not campos[3].is_valid_int():
			continue
		var tipo := int(campos[3])
		if (tipo & 1) != 0 or (tipo & 2) != 0:
			objetos.append({"tiempo": float(campos[2]), "posicion": Vector2(float(campos[0]), float(campos[1]))})
	return _estimar_estrellas_selector(objetos, float(dificultad.get("cs", 4.0)))

func _estimar_estrellas_selector(objetos: Array[Dictionary], cs: float) -> float:
	if objetos.size() < 2:
		return -1.0
	objetos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["tiempo"]) < float(b["tiempo"]))
	var picos_punteria: Array[float] = []
	var picos_velocidad: Array[float] = []
	var punteria := 0.0
	var velocidad := 0.0
	var pico_punteria := 0.0
	var pico_velocidad := 0.0
	var fin_seccion := (floorf(float(objetos[0]["tiempo"]) / 400.0) + 1.0) * 400.0
	var escala := 52.0 / maxf(10.0, 54.4 - 4.48 * clampf(cs, 0.0, 10.0))
	for i in range(1, objetos.size()):
		var anterior := float(objetos[i - 1]["tiempo"])
		var actual := float(objetos[i]["tiempo"])
		var secciones_vacias := 0
		while actual > fin_seccion:
			picos_punteria.append(pico_punteria)
			picos_velocidad.append(pico_velocidad)
			pico_punteria = punteria * pow(0.15, maxf(0.0, fin_seccion - anterior) / 1000.0)
			pico_velocidad = velocidad * pow(0.30, maxf(0.0, fin_seccion - anterior) / 1000.0)
			fin_seccion += 400.0
			secciones_vacias += 1
			if secciones_vacias >= 50 and actual > fin_seccion:
				fin_seccion = floorf(actual / 400.0) * 400.0
				pico_punteria = punteria * pow(0.15, maxf(0.0, fin_seccion - anterior) / 1000.0)
				pico_velocidad = velocidad * pow(0.30, maxf(0.0, fin_seccion - anterior) / 1000.0)
				break
		var intervalo := maxf(50.0, actual - anterior)
		var distancia := (objetos[i]["posicion"] as Vector2).distance_to(objetos[i - 1]["posicion"]) * escala
		punteria = punteria * pow(0.15, (actual - anterior) / 1000.0) + maxf(0.0, distancia - 20.0) / intervalo * 26.25
		velocidad = velocidad * pow(0.30, (actual - anterior) / 1000.0) + 1400.0 / intervalo
		pico_punteria = maxf(pico_punteria, punteria)
		pico_velocidad = maxf(pico_velocidad, velocidad)
	picos_punteria.append(pico_punteria)
	picos_velocidad.append(pico_velocidad)
	picos_punteria.sort()
	picos_velocidad.sort()
	picos_punteria.reverse()
	picos_velocidad.reverse()
	var dificultad_punteria := 0.0
	var dificultad_velocidad := 0.0
	var peso := 1.0
	for i in range(picos_punteria.size()):
		dificultad_punteria += picos_punteria[i] * peso
		dificultad_velocidad += picos_velocidad[i] * peso
		peso *= 0.9
	var estrellas_punteria := sqrt(dificultad_punteria) * 0.0675
	var estrellas_velocidad := sqrt(dificultad_velocidad) * 0.0675
	return estrellas_punteria + estrellas_velocidad + absf(estrellas_punteria - estrellas_velocidad) * 0.5

func construir_lista_visual():
	if lista_canciones_vbox == null:
		return
	_etiquetas_ranking_global.clear()
	for hijo in lista_canciones_vbox.get_children():
		hijo.queue_free()

	var filtro_busqueda := (
		campo_busqueda_mapa.text.strip_edges().to_lower()
		if campo_busqueda_mapa != null
		else ""
	)
	var total_dificultades = 0
	var mapas_visibles = 0
	for mapa in biblioteca_mapas:
		total_dificultades += mapa.get("dificultades", []).size()
		if _mapa_pasa_filtros(mapa, filtro_busqueda):
			mapas_visibles += 1
	if lbl_conteo_mapas_sel != null:
		var texto_canciones = "1 canción" if biblioteca_mapas.size() == 1 else "%d canciones" % biblioteca_mapas.size()
		var texto_dificultades = "1 dificultad" if total_dificultades == 1 else "%d dificultades" % total_dificultades
		lbl_conteo_mapas_sel.text = (
			"%d resultados de %d" % [mapas_visibles, biblioteca_mapas.size()]
			if not filtro_busqueda.is_empty() or _filtro_coleccion_actual() != "todos" or (filtro_ar != null and filtro_ar.selected != 0)
			else "%s  ·  %s" % [texto_canciones, texto_dificultades]
		)
	if btn_mapa_aleatorio != null:
		btn_mapa_aleatorio.disabled = mapas_visibles == 0
		
	for i in range(biblioteca_mapas.size()):
		var mapa = biblioteca_mapas[i]
		var texto_mapa := "%s %s %s" % [
			str(mapa.get("titulo", "")),
			str(mapa.get("artista", "")),
			str(mapa.get("creador", ""))
		]
		if not _mapa_pasa_filtros(mapa, filtro_busqueda):
			continue
		var primera_dif_visible := 0
		for j in range(mapa["dificultades"].size()):
			var dificultad: Dictionary = mapa["dificultades"][j]
			if _pasa_filtro_ar(dificultad) and (
				filtro_busqueda.is_empty()
				or texto_mapa.to_lower().contains(filtro_busqueda)
				or str(dificultad.get("version", "")).to_lower().contains(filtro_busqueda)
			):
				primera_dif_visible = j
				break
		var seleccionado = (i == indice_mapa_sel)
		
		var tarjeta = PanelContainer.new()
		var color_borde = Color(
			color_acento_selector.r,
			color_acento_selector.g,
			color_acento_selector.b,
			0.92 if seleccionado else 0.2
		)
		var estilo_tarjeta = StyleBoxFlat.new()
		estilo_tarjeta.bg_color = Color(
			0.025 + color_acento_selector.r * 0.12,
			0.03 + color_acento_selector.g * 0.12,
			0.05 + color_acento_selector.b * 0.12,
			0.96 if seleccionado else 0.86
		) if seleccionado else Color(0.025, 0.04, 0.07, 0.86)
		estilo_tarjeta.border_color = color_borde
		estilo_tarjeta.set_border_width_all(1)
		estilo_tarjeta.border_width_left = 4 if seleccionado else 1
		estilo_tarjeta.set_corner_radius_all(9)
		estilo_tarjeta.set_content_margin_all(8)
		estilo_tarjeta.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
		estilo_tarjeta.shadow_size = 5 if seleccionado else 2
		if not es_movil() and _obtener_textura_skin("menu-button-background") != null:
			tarjeta.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		else:
			tarjeta.add_theme_stylebox_override("panel", estilo_tarjeta)
		lista_canciones_vbox.add_child(tarjeta)
		
		var vbox_card = VBoxContainer.new()
		vbox_card.add_theme_constant_override("separation", 6)
		tarjeta.add_child(vbox_card)
		
		var btn_song = Button.new()
		btn_song.name = "CancionMapa_%d" % i
		btn_song.flat = true
		btn_song.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn_song.text = "%s\n%s  ·  Mapeado por %s" % [mapa["titulo"], mapa["artista"], mapa["creador"]]
		btn_song.custom_minimum_size.y = 54
		btn_song.add_theme_font_size_override("font_size", 16)
		btn_song.add_theme_color_override(
			"font_color",
			color_texto_activo_selector if seleccionado else color_texto_inactivo_selector
		)
		btn_song.add_theme_color_override("font_hover_color", color_texto_activo_selector)
		var fondo_boton := _obtener_textura_skin("menu-button-background")
		if fondo_boton != null:
			btn_song.flat = false
			for estado in ["normal", "hover", "pressed", "focus"]:
				var estilo_boton := _estilo_selector_skin(fondo_boton, 8.0)
				if not es_movil() and not seleccionado and estado == "normal":
					estilo_boton.modulate_color = Color(0.7, 0.7, 0.75, 1.0)
				if not es_movil() and seleccionado and fondo_sprite.texture != null:
					estilo_boton.content_margin_left = 90.0
				btn_song.add_theme_stylebox_override(estado, estilo_boton)
			if not es_movil() and seleccionado and fondo_sprite.texture != null:
				_anadir_miniatura_selector(btn_song, fondo_sprite.texture)
		btn_song.pressed.connect(seleccionar_cancion.bind(i, primera_dif_visible))
		_conectar_sonido_boton(btn_song)
		vbox_card.add_child(btn_song)
		
		if seleccionado:
			var box_difs = VBoxContainer.new()
			box_difs.add_theme_constant_override("separation", 5)
			vbox_card.add_child(box_difs)
			
			for j in range(mapa["dificultades"].size()):
				var d = mapa["dificultades"][j]
				if not _pasa_filtro_ar(d):
					continue
				if not filtro_busqueda.is_empty() and not texto_mapa.to_lower().contains(filtro_busqueda) and not str(d.get("version", "")).to_lower().contains(filtro_busqueda):
					continue
				var fila_dificultad = HBoxContainer.new()
				fila_dificultad.name = "FilaDificultad_%d" % j
				fila_dificultad.add_theme_constant_override("separation", 8)
				box_difs.add_child(fila_dificultad)

				var btn_dif = Button.new()
				var marca = "▶ " if j == indice_dif_sel else "    "
				btn_dif.name = "Dificultad_%d_%d" % [i, j]
				btn_dif.text = "%s%s\n%d objetos   ·   CS %.1f   ·   AR %.1f" % [
					marca, d["version"], d["notas"], d["cs"], d["ar"]
				]
				btn_dif.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn_dif.custom_minimum_size = Vector2(0, 58)
				btn_dif.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn_dif.add_theme_font_size_override("font_size", 14)
				btn_dif.add_theme_color_override(
					"font_color",
					color_texto_activo_selector if j == indice_dif_sel else color_texto_inactivo_selector
				)
				btn_dif.add_theme_color_override("font_hover_color", color_texto_activo_selector)
				var color_fila = Color(
					0.045 + color_acento_selector.r * 0.16,
					0.05 + color_acento_selector.g * 0.16,
					0.07 + color_acento_selector.b * 0.16,
					0.97
				) if j == indice_dif_sel else Color(0.035, 0.055, 0.085, 0.94)
				var color_borde_dif = Color(
					color_acento_selector.r,
					color_acento_selector.g,
					color_acento_selector.b,
					0.68 if j == indice_dif_sel else 0.18
				)
				var normal_dif = crear_estilo_tarjeta(color_fila, color_borde_dif)
				var hover_dif = normal_dif.duplicate()
				hover_dif.bg_color = color_fila.lightened(0.12)
				btn_dif.add_theme_stylebox_override("normal", normal_dif)
				btn_dif.add_theme_stylebox_override("hover", hover_dif)
				btn_dif.add_theme_stylebox_override("pressed", hover_dif)
				btn_dif.add_theme_stylebox_override("focus", hover_dif)
				if fondo_boton != null:
					var fondo_seleccionado := ""
					if indice_dif_sel >= 0 and indice_dif_sel < mapa["dificultades"].size():
						fondo_seleccionado = str(mapa["dificultades"][indice_dif_sel].get("fondo", ""))
					var misma_imagen := j == indice_dif_sel or (
						not fondo_seleccionado.is_empty() and str(d.get("fondo", "")) == fondo_seleccionado
					)
					for estado in ["normal", "hover", "pressed", "focus"]:
						var estilo_dif := _estilo_selector_skin(fondo_boton, 8.0)
						if not es_movil():
							estilo_dif.content_margin_right = 108.0
						if not es_movil() and j != indice_dif_sel and estado == "normal":
							estilo_dif.modulate_color = Color(0.7, 0.7, 0.75, 1.0)
						if not es_movil() and misma_imagen and fondo_sprite.texture != null:
							estilo_dif.content_margin_left = 90.0
						btn_dif.add_theme_stylebox_override(estado, estilo_dif)
					if not es_movil() and misma_imagen and fondo_sprite.texture != null:
						_anadir_miniatura_selector(btn_dif, fondo_sprite.texture)
				btn_dif.pressed.connect(_on_clic_dificultad.bind(i, j))
				_conectar_sonido_boton(btn_dif)
				fila_dificultad.add_child(btn_dif)

				var placa_global := Label.new()
				placa_global.name = "RankingGlobalDificultad_%d" % j
				placa_global.text = "…"
				placa_global.custom_minimum_size.x = 46
				placa_global.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				placa_global.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				placa_global.add_theme_font_size_override("font_size", 11)
				placa_global.modulate = Color(0.53, 0.79, 1.0)
				fila_dificultad.add_child(placa_global)
				if not es_movil():
					placa_global.reparent(btn_dif, false)
					placa_global.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
					placa_global.offset_left = -108
					placa_global.offset_right = -56
					placa_global.offset_top = 0
					placa_global.offset_bottom = 0
					placa_global.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var clave_global := _clave_global_dificultad(mapa, d)
				if clave_global.is_empty():
					placa_global.text = "—"
					placa_global.tooltip_text = "No se pudo identificar la dificultad"
				else:
					_etiquetas_ranking_global[clave_global] = placa_global
					if red != null and perfil_manager != null:
						red.solicitar_ranking_global(clave_global, perfil_manager.id_activo)

				var rango = _obtener_rango_mejor_dificultad(mapa, d)
				var color_rango = RankingMgr.color_rango(rango) if rango != "" else Color(0.42, 0.5, 0.62)
				var placa_rango = PanelContainer.new()
				placa_rango.name = "RangoDificultad_%d" % j
				placa_rango.custom_minimum_size = Vector2(52, 48)
				placa_rango.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var estilo_rango = StyleBoxFlat.new()
				estilo_rango.bg_color = Color(color_rango.r, color_rango.g, color_rango.b, 0.16)
				estilo_rango.border_color = Color(color_rango.r, color_rango.g, color_rango.b, 0.72)
				estilo_rango.set_border_width_all(1)
				estilo_rango.set_corner_radius_all(8)
				estilo_rango.set_content_margin_all(4)
				placa_rango.add_theme_stylebox_override("panel", estilo_rango)
				fila_dificultad.add_child(placa_rango)
				if not es_movil():
					placa_rango.reparent(btn_dif, false)
					placa_rango.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
					placa_rango.offset_left = -52
					placa_rango.offset_right = -4
					placa_rango.offset_top = 4
					placa_rango.offset_bottom = -4
					placa_rango.mouse_filter = Control.MOUSE_FILTER_IGNORE
					placa_rango.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

				var centro_rango = CenterContainer.new()
				centro_rango.name = "ContenidoRangoDificultad"
				centro_rango.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				centro_rango.size_flags_vertical = Control.SIZE_EXPAND_FILL
				if not es_movil():
					centro_rango.mouse_filter = Control.MOUSE_FILTER_IGNORE
				placa_rango.add_child(centro_rango)

				var lbl_rango_dificultad = Label.new()
				lbl_rango_dificultad.name = "TextoRangoDificultad"
				lbl_rango_dificultad.text = rango if rango != "" else "—"
				lbl_rango_dificultad.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lbl_rango_dificultad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				lbl_rango_dificultad.add_theme_font_size_override("font_size", 17)
				lbl_rango_dificultad.modulate = color_rango
				if not es_movil():
					lbl_rango_dificultad.mouse_filter = Control.MOUSE_FILTER_IGNORE
				centro_rango.add_child(lbl_rango_dificultad)
				var clave_textura_rango = {
					"SS": "ranking-x",
					"S": "ranking-s",
					"A": "ranking-a",
					"B": "ranking-b",
					"C": "ranking-c",
					"D": "ranking-d"
				}.get(rango, "")
				var textura_rango: Texture2D = null
				if clave_textura_rango != "":
					if not es_movil():
						textura_rango = _obtener_textura_skin(clave_textura_rango + "-small")
					if textura_rango == null:
						textura_rango = _obtener_textura_skin(clave_textura_rango)
				if textura_rango != null:
					var imagen_rango = TextureRect.new()
					imagen_rango.name = "ImagenRangoDificultad"
					imagen_rango.texture = textura_rango
					imagen_rango.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL if es_movil() else TextureRect.EXPAND_IGNORE_SIZE
					imagen_rango.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					imagen_rango.custom_minimum_size = Vector2(36, 36)
					imagen_rango.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
					if not es_movil():
						imagen_rango.mouse_filter = Control.MOUSE_FILTER_IGNORE
					lbl_rango_dificultad.visible = false
					centro_rango.add_child(imagen_rango)
				placa_rango.tooltip_text = "Mejor rango: %s" % rango if rango != "" else "Aún sin récord"

	if mapas_visibles == 0:
		var mensaje_vacio := Label.new()
		mensaje_vacio.text = (
			"No hay canciones que coincidan con la búsqueda."
			if not filtro_busqueda.is_empty()
			else "Importa un paquete .osz para llenar tu biblioteca."
		)
		mensaje_vacio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mensaje_vacio.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mensaje_vacio.modulate = color_texto_inactivo_selector
		mensaje_vacio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mensaje_vacio.size_flags_vertical = Control.SIZE_EXPAND_FILL
		lista_canciones_vbox.add_child(mensaje_vacio)

func _obtener_mejor_resultado_dificultad(mapa: Dictionary, dificultad: Dictionary) -> Dictionary:
	if ranking_manager == null:
		return {}
	var entradas: Array = ranking_manager.obtener_ranking_mapa(
		str(mapa.get("titulo", "")),
		str(mapa.get("artista", "")),
		str(dificultad.get("version", ""))
	)
	if entradas.is_empty() or typeof(entradas[0]) != TYPE_DICTIONARY:
		return {}
	return entradas[0]

func _obtener_rango_mejor_dificultad(mapa: Dictionary, dificultad: Dictionary) -> String:
	var mejor = _obtener_mejor_resultado_dificultad(mapa, dificultad)
	if mejor.is_empty():
		return ""
	var rango = str(mejor.get("rango", ""))
	if ["SS", "S", "A", "B", "C", "D"].has(rango):
		return rango
	return RankingMgr.calcular_rango(
		int(mejor.get("c300", 0)),
		int(mejor.get("c100", 0)),
		int(mejor.get("c50", 0)),
		int(mejor.get("cmiss", 0))
	)

func _actualizar_resumen_mejor_dificultad(mapa: Dictionary, dificultad: Dictionary):
	if lbl_rango_personal_sel == null:
		return
	_actualizar_ranking_global_dificultad(mapa, dificultad)
	var mejor = _obtener_mejor_resultado_dificultad(mapa, dificultad)
	if mejor.is_empty():
		lbl_rango_personal_sel.text = "—"
		lbl_rango_personal_sel.modulate = Color(0.52, 0.61, 0.73)
		lbl_score_personal_sel.text = "Sin partidas aún"
		lbl_precision_personal_sel.text = "Juega esta dificultad para guardar tu rango"
		return
	var rango = _obtener_rango_mejor_dificultad(mapa, dificultad)
	lbl_rango_personal_sel.text = rango
	lbl_rango_personal_sel.modulate = RankingMgr.color_rango(rango)
	lbl_score_personal_sel.text = RankingMgr.formatear_score(int(mejor.get("score", 0)))
	lbl_precision_personal_sel.text = "%.2f%%  ·  %dx" % [
		float(mejor.get("accuracy", 0.0)) * 100.0,
		int(mejor.get("max_combo", 0))
	]


func _actualizar_ranking_global_dificultad(mapa: Dictionary, dificultad: Dictionary) -> void:
	if lbl_ranking_global_sel == null:
		return
	_limpiar_filas(avatares_ranking_mapa)
	lbl_ranking_global_sel.visible = true
	lbl_puesto_propio_selector.visible = false
	var clave := _clave_global_dificultad(mapa, dificultad)
	if clave.is_empty():
		lbl_ranking_global_sel.text = "Ranking global: archivo de mapa no disponible"
		return
	if red == null or perfil_manager == null:
		lbl_ranking_global_sel.text = "Ranking global no disponible"
		return
	lbl_ranking_global_sel.text = "Consultando ranking global..."
	red.solicitar_ranking_global(clave, perfil_manager.id_activo)


func _clave_global_dificultad(mapa: Dictionary, dificultad: Dictionary) -> String:
	var clave := str(dificultad.get("hash_sha256", mapa.get("hash_sha256", ""))).to_lower()
	if clave.length() == 64:
		return clave
	if mapa.is_empty() or dificultad.is_empty():
		return ""
	return _calcular_hash_dificultad(
		str(mapa.get("ruta", "")),
		str(dificultad.get("archivo", ""))
	)


func _on_ranking_global_recibido(
	clave: String,
	entradas: Array,
	puesto_local: int,
	puntuacion_local: int
) -> void:
	_actualizar_placa_ranking_global(clave, entradas, puesto_local, puntuacion_local)
	if lbl_ranking_global_sel == null or clave != _clave_global_dificultad_actual():
		return
	var lineas := PackedStringArray()
	for indice in range(mini(3, entradas.size())):
		if typeof(entradas[indice]) != TYPE_DICTIONARY:
			continue
		var entrada_global: Dictionary = entradas[indice]
		var marca := " (tú)" if str(entrada_global.get("player_id", "")) == perfil_manager.id_activo else ""
		lineas.append("#%d  %s%s  ·  %s" % [
			int(entrada_global.get("rank", indice + 1)),
			str(entrada_global.get("name", "Jugador")),
			marca,
			RankingMgr.formatear_score(int(entrada_global.get("score", 0)))
		])
	if puesto_local > 3:
		lineas.append("Tú: #%d  ·  %s" % [
			puesto_local,
			RankingMgr.formatear_score(puntuacion_local)
		])
	lbl_ranking_global_sel.text = (
		"\n".join(lineas)
		if not lineas.is_empty()
		else "Aún no hay puntuaciones globales"
	)
	_actualizar_fotos_ranking_mapa(entradas)
	lbl_ranking_global_sel.visible = entradas.is_empty()
	lbl_puesto_propio_selector.visible = puesto_local > mini(10, entradas.size())
	if lbl_puesto_propio_selector.visible:
		lbl_puesto_propio_selector.text = "Tú: #%d · %s" % [puesto_local, RankingMgr.formatear_score(puntuacion_local)]


func _limpiar_filas(contenedor: Container) -> void:
	if contenedor == null:
		return
	for hijo in contenedor.get_children():
		contenedor.remove_child(hijo)
		hijo.queue_free()


func _avatar_online(foto: String, tamano: int = 36) -> TextureRect:
	var avatar := TextureRect.new()
	avatar.custom_minimum_size = Vector2(tamano, tamano)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if perfil_manager != null:
		avatar.texture = perfil_manager.textura_desde_base64(foto)
	return avatar


func _actualizar_fotos_ranking_mapa(entradas: Array) -> void:
	_limpiar_filas(avatares_ranking_mapa)
	if avatares_ranking_mapa == null:
		return
	for indice in range(mini(10, entradas.size())):
		if not entradas[indice] is Dictionary:
			continue
		var entrada_global: Dictionary = entradas[indice]
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		item.tooltip_text = str(entrada_global.get("name", "Jugador"))
		var numero := Label.new()
		numero.text = "#%d" % int(entrada_global.get("rank", indice + 1))
		numero.add_theme_font_size_override("font_size", 11)
		item.add_child(numero)
		var avatar := _avatar_online(str(entrada_global.get("photo", "")), 28)
		avatar.name = "FotoPuesto%d" % int(entrada_global.get("rank", indice + 1))
		item.add_child(avatar)
		var detalle := VBoxContainer.new()
		detalle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_child(detalle)
		var nombre := Label.new()
		nombre.text = str(entrada_global.get("name", "Jugador"))
		nombre.clip_text = true
		nombre.add_theme_font_size_override("font_size", 11)
		detalle.add_child(nombre)
		var score := Label.new()
		var mods: Array = entrada_global.get("mods", [])
		score.text = RankingMgr.formatear_score(int(entrada_global.get("score", 0)))
		if not mods.is_empty():
			score.text += "  +" + ",".join(mods)
		score.add_theme_font_size_override("font_size", 10)
		score.modulate = color_texto_inactivo_selector
		detalle.add_child(score)
		if not es_movil():
			var btn_replay := Button.new()
			btn_replay.name = "ReplayPuesto%d" % int(entrada_global.get("rank", indice + 1))
			var fecha_unix := int(entrada_global.get("created_at", 0))
			var dato_replay: Variant = entrada_global.get("replay_id")
			var id_replay := int(dato_replay) if dato_replay is int or dato_replay is float else 0
			var sesgo := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
			btn_replay.text = Time.get_datetime_string_from_unix_time(fecha_unix + sesgo).replace("T", " ").substr(0, 16) if fecha_unix > 0 else "Replay"
			btn_replay.tooltip_text = "Ver la replay de este récord"
			btn_replay.add_theme_font_size_override("font_size", 9)
			btn_replay.disabled = id_replay <= 0
			var clave_mapa := _clave_global_dificultad_actual()
			btn_replay.pressed.connect(func():
				red.solicitar_replay({"op": "replay_get", "replay_id": id_replay}, clave_mapa)
			)
			item.add_child(btn_replay)
		avatares_ranking_mapa.add_child(item)

func _construir_interfaz_replays() -> void:
	dialogo_replays = AcceptDialog.new()
	dialogo_replays.title = "Replays"
	dialogo_replays.size = Vector2i(560, 480)
	capa_ui.add_child(dialogo_replays)
	var contenido := VBoxContainer.new()
	contenido.custom_minimum_size = Vector2(500, 360)
	contenido.add_theme_constant_override("separation", 8)
	dialogo_replays.add_child(contenido)
	lbl_estado_replays = Label.new()
	lbl_estado_replays.custom_minimum_size.x = 480
	lbl_estado_replays.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contenido.add_child(lbl_estado_replays)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	contenido.add_child(scroll)
	lista_replays = VBoxContainer.new()
	lista_replays.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(lista_replays)
	btn_mas_replays = Button.new()
	btn_mas_replays.text = "Cargar más"
	btn_mas_replays.visible = false
	btn_mas_replays.pressed.connect(func():
		_solicitar_historial_replays(replay_siguiente)
	)
	contenido.add_child(btn_mas_replays)

	dialogo_importar_replay = FileDialog.new()
	dialogo_importar_replay.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialogo_importar_replay.access = FileDialog.ACCESS_FILESYSTEM
	dialogo_importar_replay.filters = PackedStringArray(["*.osr ; Replay osu!"])
	dialogo_importar_replay.size = Vector2i(660, 400)
	dialogo_importar_replay.file_selected.connect(_importar_replay_osr)
	capa_ui.add_child(dialogo_importar_replay)
	dialogo_exportar_replay = FileDialog.new()
	dialogo_exportar_replay.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialogo_exportar_replay.access = FileDialog.ACCESS_FILESYSTEM
	dialogo_exportar_replay.filters = PackedStringArray(["*.osr ; Replay osu!"])
	dialogo_exportar_replay.size = Vector2i(660, 400)
	dialogo_exportar_replay.file_selected.connect(_guardar_replay_osr)
	dialogo_exportar_replay.canceled.connect(func(): replay_exportacion.clear())
	capa_ui.add_child(dialogo_exportar_replay)

func _abrir_historial_replays(clave: String, jugador: String, nombre: String) -> void:
	replay_historial_clave = clave
	replay_historial_jugador = jugador
	replay_siguiente = 0
	dialogo_replays.title = "Replays · %s" % nombre
	_limpiar_filas(lista_replays)
	dialogo_replays.popup_centered()
	_solicitar_historial_replays(0)

func _solicitar_historial_replays(antes: int) -> void:
	lbl_estado_replays.text = "Consultando replays..."
	btn_mas_replays.disabled = true
	var comando := {
		"op": "replay_list", "map_key": replay_historial_clave,
		"player_id": replay_historial_jugador
	}
	if antes > 0:
		comando["before"] = antes
	red.solicitar_replay(comando, replay_historial_clave)

func _importar_replay_osr(ruta: String) -> void:
	dialogo_importar_replay.hide()
	var archivo := FileAccess.open(ruta, FileAccess.READ)
	if archivo == null:
		_mostrar_error_replay("No se pudo abrir la replay seleccionada.")
		return
	if archivo.get_length() <= 0 or archivo.get_length() > ReplayMgr.MAX_BYTES_COMPRIMIDOS:
		_mostrar_error_replay("La replay está vacía o supera el límite de 4 MiB.")
		return
	var datos := archivo.get_buffer(archivo.get_length())
	if archivo.get_error() != OK:
		_mostrar_error_replay("No se pudo leer la replay seleccionada.")
		return
	dialogo_replays.title = "Importar replay"
	_limpiar_filas(lista_replays)
	lbl_estado_replays.text = "Procesando replay en el servidor..."
	btn_mas_replays.visible = false
	dialogo_replays.popup_centered()
	red.solicitar_replay({
		"op": "replay_import_osr", "data": Marshalls.raw_to_base64(datos)
	}, _clave_global_dificultad_actual())

func _guardar_replay_osr(ruta: String) -> void:
	dialogo_exportar_replay.hide()
	if replay_exportacion.is_empty():
		_mostrar_error_replay("No hay una replay para guardar.")
		return
	var archivo := FileAccess.open(ruta, FileAccess.WRITE)
	if archivo == null:
		_mostrar_error_replay("No se pudo guardar la replay en la ubicación elegida.")
		return
	archivo.store_buffer(replay_exportacion)
	var error := archivo.get_error()
	archivo.close()
	if error != OK:
		_mostrar_error_replay("No se pudo escribir la replay (error %d)." % error)
		return
	replay_exportacion.clear()
	lbl_estado_replays.text = "Replay exportada."
	dialogo_replays.popup_centered()

func _mostrar_error_replay(mensaje: String) -> void:
	if lbl_estado_replays == null:
		push_error(mensaje)
		return
	lbl_estado_replays.text = mensaje
	btn_mas_replays.disabled = false
	dialogo_replays.popup_centered()

func _on_replay_respuesta(tipo: String, mensaje: Dictionary) -> void:
	if tipo == "replay_saved":
		if lbl_res_envio_global != null:
			lbl_res_envio_global.text = "Replay guardada en el servidor."
		return
	if tipo == "replay_list":
		if str(mensaje.get("map_key", "")) != replay_historial_clave or str(mensaje.get("player_id", "")) != replay_historial_jugador:
			return
		var entradas: Array = mensaje.get("entries", [])
		for entrada_replay in entradas:
			if not entrada_replay is Dictionary or int(entrada_replay.get("id", 0)) <= 0:
				continue
			var fila := HBoxContainer.new()
			var detalle := Label.new()
			detalle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var mods: Array = entrada_replay.get("mods", [])
			var fecha := Time.get_datetime_string_from_unix_time(int(entrada_replay.get("created_at", 0))).replace("T", " ")
			detalle.text = "%s · %s · %.2f%%%s%s" % [
				fecha,
				RankingMgr.formatear_score(int(entrada_replay.get("score", 0))),
				float(entrada_replay.get("accuracy", 0.0)) * 100.0,
				" · FALLO" if not bool(entrada_replay.get("passed", true)) else "",
				" · +" + ",".join(mods) if not mods.is_empty() else ""
			]
			detalle.clip_text = true
			detalle.tooltip_text = detalle.text
			fila.add_child(detalle)
			var id := int(entrada_replay["id"])
			var ver := Button.new()
			ver.text = "Ver"
			ver.pressed.connect(func():
				lbl_estado_replays.text = "Descargando replay..."
				red.solicitar_replay({"op": "replay_get", "replay_id": id}, replay_historial_clave)
			)
			fila.add_child(ver)
			var exportar := Button.new()
			exportar.text = ".osr"
			exportar.pressed.connect(func():
				lbl_estado_replays.text = "Preparando archivo .osr..."
				red.solicitar_replay({"op": "replay_export_osr", "replay_id": id}, replay_historial_clave)
			)
			fila.add_child(exportar)
			lista_replays.add_child(fila)
		replay_siguiente = int(mensaje.get("next_before", 0))
		btn_mas_replays.visible = replay_siguiente > 0
		btn_mas_replays.disabled = false
		lbl_estado_replays.text = "Selecciona una replay para verla o exportarla." if lista_replays.get_child_count() > 0 else "Este jugador no tiene replays en este mapa."
		return
	var base64 := str(mensaje.get("data", ""))
	if base64.is_empty() or base64.length() > ((ReplayMgr.MAX_BYTES_COMPRIMIDOS + 2) / 3) * 4:
		_mostrar_error_replay("El servidor envió una replay inválida o demasiado grande.")
		return
	var bytes := Marshalls.base64_to_raw(base64)
	if tipo == "replay_exported":
		if bytes.is_empty() or bytes.size() > ReplayMgr.MAX_BYTES_COMPRIMIDOS:
			_mostrar_error_replay("El archivo .osr recibido no es válido.")
			return
		replay_exportacion = bytes
		dialogo_replays.hide()
		dialogo_exportar_replay.current_file = "beatpulse-replay.osr"
		dialogo_exportar_replay.popup_centered()
	elif tipo in ["replay_data", "replay_imported"]:
		var datos := ReplayMgr.decodificar(bytes)
		if datos.is_empty():
			_mostrar_error_replay("La replay recibida no se pudo leer.")
			return
		_iniciar_replay(datos)

func _iniciar_replay(datos: Dictionary) -> void:
	if jugando or (red != null and red.activo()):
		_mostrar_error_replay("Sal de la partida o de la sala antes de ver una replay.")
		return
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		_mostrar_error_replay("Selecciona la dificultad exacta de la replay.")
		return
	var mapa: Dictionary = biblioteca_mapas[indice_mapa_sel]
	var dificultades: Array = mapa.get("dificultades", [])
	if indice_dif_sel < 0 or indice_dif_sel >= dificultades.size():
		_mostrar_error_replay("Selecciona la dificultad exacta de la replay.")
		return
	var dificultad: Dictionary = dificultades[indice_dif_sel]
	var md5 := _calcular_hash_archivo_osu(
		str(mapa.get("ruta", "")), str(dificultad.get("archivo", "")), HashingContext.HASH_MD5
	)
	if md5.is_empty() or md5 != str(datos.get("map_md5", "")):
		_mostrar_error_replay("La replay necesita el archivo .osu exacto de esta dificultad.")
		return
	var sha := str(datos.get("map_sha256", ""))
	if not sha.is_empty() and sha != _clave_global_dificultad(mapa, dificultad):
		_mostrar_error_replay("El mapa seleccionado no coincide con la replay.")
		return
	mods_antes_replay = _lista_mods_activos()
	if not _aplicar_mods_sala(datos.get("mods", [])):
		mods_antes_replay.clear()
		_mostrar_error_replay("La replay usa mods que Beatpulse no admite.")
		return
	replay_pendiente = datos
	dialogo_replays.hide()
	_on_jugar_presionado()
	if not replay_pendiente.is_empty():
		replay_pendiente = {}
		_aplicar_mods_sala(mods_antes_replay)
		mods_antes_replay.clear()
		_mostrar_error_replay("No se pudo iniciar la replay: %s" % error_carga_mapa)


func _on_ranking_global_actualizado(clave: String, puesto: int, score: int) -> void:
	var etiqueta: Label = _etiquetas_ranking_global.get(clave)
	if etiqueta != null:
		etiqueta.text = "#%d" % puesto
		etiqueta.tooltip_text = "Guardado: puesto global #%d · %s" % [
			puesto,
			RankingMgr.formatear_score(score)
		]
	if lbl_ranking_global_sel != null and clave == _clave_global_dificultad_actual():
		lbl_ranking_global_sel.text = "Puesto global #%d  ·  %s" % [
			puesto,
			RankingMgr.formatear_score(score)
		]
	if (
		panel_resultados != null
		and panel_resultados.visible
		and lbl_res_subtitulo != null
		and clave == _clave_envio_resultado
		and not partida_perdida
	):
		lbl_res_subtitulo.text = "NIVEL COMPLETADO  ·  PUESTO GLOBAL #%d" % puesto
		lbl_res_envio_global.text = "Puntuación global guardada."
		_clave_envio_resultado = ""
	if red != null and perfil_manager != null:
		red.solicitar_ranking_global(clave, perfil_manager.id_activo)


func _on_error_ranking_global(clave: String, mensaje: String) -> void:
	if not _clave_envio_resultado.is_empty() and clave == _clave_envio_resultado and lbl_res_envio_global != null:
		lbl_res_envio_global.text = "Puntuación global no enviada: %s" % mensaje
		_clave_envio_resultado = ""
	var etiqueta: Label = _etiquetas_ranking_global.get(clave)
	if etiqueta != null:
		etiqueta.text = "!"
		etiqueta.tooltip_text = "Ranking global: %s" % mensaje
	if lbl_ranking_global_sel != null and clave == _clave_global_dificultad_actual():
		lbl_ranking_global_sel.text = "Ranking global: %s" % mensaje
		lbl_ranking_global_sel.visible = true
		lbl_puesto_propio_selector.visible = false
		_limpiar_filas(avatares_ranking_mapa)


func _actualizar_placa_ranking_global(
	clave: String,
	entradas: Array,
	puesto_local: int,
	puntuacion_local: int
) -> void:
	var etiqueta: Label = _etiquetas_ranking_global.get(clave)
	if etiqueta == null:
		return
	if puesto_local > 0:
		etiqueta.text = "#%d" % puesto_local
		etiqueta.tooltip_text = "Tu puesto global #%d · %s" % [
			puesto_local,
			RankingMgr.formatear_score(puntuacion_local)
		]
	elif not entradas.is_empty() and typeof(entradas[0]) == TYPE_DICTIONARY:
		var primera: Dictionary = entradas[0]
		etiqueta.text = "—"
		etiqueta.tooltip_text = "Líder: %s · %s" % [
			str(primera.get("name", "Jugador")),
			RankingMgr.formatear_score(int(primera.get("score", 0)))
		]
	else:
		etiqueta.text = "—"
		etiqueta.tooltip_text = "Sin puntuaciones globales"


func _clave_global_dificultad_actual() -> String:
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		return ""
	var mapa: Dictionary = biblioteca_mapas[indice_mapa_sel]
	var dificultades: Array = mapa.get("dificultades", [])
	if indice_dif_sel < 0 or indice_dif_sel >= dificultades.size():
		return ""
	return _clave_global_dificultad(mapa, dificultades[indice_dif_sel])

func _on_clic_dificultad(idx_mapa: int, idx_dif: int):
	if _seleccionando_mapa_mj:
		seleccionar_cancion(idx_mapa, idx_dif)
		return
	if indice_mapa_sel == idx_mapa and indice_dif_sel == idx_dif:
		_on_jugar_presionado()
	else:
		seleccionar_cancion(idx_mapa, idx_dif)

func seleccionar_cancion(idx_mapa: int, idx_dif: int):
	if idx_mapa < 0 or idx_mapa >= biblioteca_mapas.size():
		return
	preview_menu_pausado = false
	$AudioStreamPlayer.stream_paused = false
	_mj_mapa_ya_cargado = false
	indice_mapa_sel = idx_mapa
	var mapa = biblioteca_mapas[idx_mapa]
	indice_dif_sel = clamp(idx_dif, 0, mapa["dificultades"].size() - 1)
	var dif = mapa["dificultades"][indice_dif_sel]
	_refrescar_acciones_biblioteca()
	
	if es_movil():
		lbl_titulo_sel.text = mapa["titulo"]
		lbl_info_sel.text = "%s  ·  Mapeado por %s\n[%s]  %d objetos  ·  CS %.1f  ·  AR %.1f" % [
			mapa["artista"], mapa["creador"], dif["version"], dif["notas"], dif["cs"], dif["ar"]
		]
	else:
		lbl_titulo_sel.text = "%s - %s [%s]" % [mapa["artista"], mapa["titulo"], dif["version"]]
		var bpm_min := float(dif.get("bpm_min", 0.0))
		var bpm_max := float(dif.get("bpm_max", 0.0))
		var bpm := "—" if bpm_min <= 0.0 else "%.0f" % bpm_min
		if bpm_min > 0.0 and bpm_max - bpm_min >= 0.5:
			bpm = "%.0f–%.0f (%.0f)" % [bpm_min, bpm_max, float(dif.get("bpm_principal", bpm_min))]
		var duracion := RankingMgr.formatear_tiempo(float(dif["duracion_objetos"])) if dif.has("duracion_objetos") else "—"
		if not dif.has("estrellas_estimadas"):
			dif["estrellas_estimadas"] = _calcular_estrellas_dificultad(mapa, dif)
		var estrellas := float(dif["estrellas_estimadas"])
		var texto_estrellas := "~%.2f★ (estimadas)" % estrellas if estrellas >= 0.0 else "—"
		lbl_info_sel.text = "Mapeado por %s\nDuración: %s  ·  BPM: %s  ·  Objetos: %d\nCírculos: %s  ·  Sliders: %s  ·  Ruletas: %s\nCS %.1f  ·  AR %.1f  ·  OD %s  ·  HP %s  ·  %s" % [
			mapa["creador"], duracion, bpm, dif["notas"],
			str(dif.get("circulos", "—")), str(dif.get("sliders", "—")), str(dif.get("ruletas", "—")),
			dif["cs"], dif["ar"], "%.1f" % float(dif["od"]) if dif.has("od") else "—",
			"%.1f" % float(dif["hp"]) if dif.has("hp") else "—", texto_estrellas
		]
	_actualizar_resumen_mejor_dificultad(mapa, dif)
	offset_mapa_actual_ms = skin_manager.obtener_offset_mapa(str(dif.get("offset_id", "")))
	_actualizar_labels_offset()
	boton_jugar.disabled = _seleccionando_mapa_mj
	
	cargar_fondo_desde_osz(mapa["ruta"], dif["archivo"])
	
	if ruta_audio_preview != mapa["ruta"]:
		ruta_audio_preview = mapa["ruta"]
		retomar_preview = false
		$AudioStreamPlayer.stop()
		$AudioStreamPlayer.stream = null
		tiempo_preview_seg = 0.0
		cargar_solo_audio_osz(mapa["ruta"], dif["archivo"])
		if $AudioStreamPlayer.stream != null:
			var largo = $AudioStreamPlayer.stream.get_length()
			if mapa["preview_ms"] > 0 and float(mapa["preview_ms"]) / 1000.0 < largo:
				tiempo_preview_seg = float(mapa["preview_ms"]) / 1000.0
			else:
				tiempo_preview_seg = largo * 0.25
			$AudioStreamPlayer.play(tiempo_preview_seg)
			
	_actualizar_reproductor_menu()
	construir_lista_visual()
	_refrescar_panel_multijugador()

func cargar_solo_audio_osz(ruta_zip: String, archivo_osu_interno: String):
	var zip = ZIPReader.new()
	if zip.open(ruta_zip) != OK:
		return
	var texto_osu = zip.read_file(archivo_osu_interno).get_string_from_utf8()
	var nombre_audio = ""
	for linea_cruda in texto_osu.split("\n"):
		var linea = linea_cruda.strip_edges()
		if linea.begins_with("AudioFilename:"):
			nombre_audio = linea.split(":", true, 1)[1].strip_edges()
			break
	for archivo_zip in zip.get_files():
		if archivo_zip.get_file().to_lower() == nombre_audio.to_lower():
			var bytes_audio = zip.read_file(archivo_zip)
			if nombre_audio.to_lower().ends_with(".mp3"):
				var stream = AudioStreamMP3.new()
				stream.data = bytes_audio
				$AudioStreamPlayer.stream = stream
			elif nombre_audio.to_lower().ends_with(".ogg"):
				var stream = AudioStreamOggVorbis.load_from_buffer(bytes_audio)
				$AudioStreamPlayer.stream = stream
			break
	zip.close()

# --- PEGA LA PARTE 3 DE juego.gd DEBAJO DE ESTA LÍNEA ---
func cargar_fondo_desde_osz(ruta_zip: String, archivo_osu_interno: String):
	fondo_sprite.texture = null
	var zip = ZIPReader.new()
	if zip.open(ruta_zip) != OK:
		detener_video()
		return
	var texto_osu = zip.read_file(archivo_osu_interno).get_string_from_utf8()
	var seccion = ""
	var nombre_fondo = ""
	var nombre_video = ""
	for linea_cruda in texto_osu.split("\n"):
		var linea = linea_cruda.strip_edges()
		if linea.begins_with("[") and linea.ends_with("]"):
			seccion = linea
			continue
		if seccion != "[Events]":
			continue
		if linea.begins_with("0,0,") or linea.begins_with("Video,") or linea.begins_with("1,0,"):
			var p1 = linea.find("\"")
			var p2 = linea.find("\"", p1 + 1)
			if p1 == -1 or p2 == -1:
				continue
			var nombre = linea.substr(p1 + 1, p2 - p1 - 1)
			if linea.begins_with("Video,") or linea.begins_with("1,0,"):
				if VideoMgr.es_video(nombre):
					nombre_video = nombre
			elif nombre_fondo == "":
				nombre_fondo = nombre

	var ruta_video_mapa := ""
	if nombre_video != "":
		for archivo in zip.get_files():
			if archivo.get_file().to_lower() == nombre_video.get_file().to_lower():
				ruta_video_mapa = archivo
				break
	if video_fallido.get("ruta", "") != ruta_zip or video_fallido.get("video", "") != ruta_video_mapa:
		video_fallido.clear()
	var conservar_video_actual: bool = not ruta_video_mapa.is_empty() and (
		(video_activo and video_ruta_zip_actual == ruta_zip and video_archivo_actual == ruta_video_mapa)
		or (video_pendiente.get("ruta", "") == ruta_zip and video_pendiente.get("video", "") == ruta_video_mapa)
	)
	if not conservar_video_actual:
		detener_video()
	
	if nombre_fondo != "":
		var archivos_zip := zip.get_files()
		var nombre_normalizado := nombre_fondo.replace("\\", "/").to_lower()
		var ruta_imagen := ""
		for archivo in archivos_zip:
			if archivo.replace("\\", "/").to_lower() == nombre_normalizado:
				ruta_imagen = archivo
				break
		if ruta_imagen == "":
			for archivo in archivos_zip:
				if archivo.get_file().to_lower() == nombre_fondo.get_file().to_lower():
					ruta_imagen = archivo
					break
		if ruta_imagen != "":
			var bytes := zip.read_file(ruta_imagen)
			var imagen := Image.new()
			var extension := ruta_imagen.get_extension().to_lower()
			var error := ERR_FILE_UNRECOGNIZED
			match extension:
				"jpg", "jpeg":
					error = imagen.load_jpg_from_buffer(bytes)
				"png":
					error = imagen.load_png_from_buffer(bytes)
				"webp":
					error = imagen.load_webp_from_buffer(bytes)
				"bmp":
					error = imagen.load_bmp_from_buffer(bytes)
				"tga":
					error = imagen.load_tga_from_buffer(bytes)
			if error == OK and not imagen.is_empty():
				fondo_sprite.texture = ImageTexture.create_from_image(imagen)
				fondo_sprite.visible = true
				ajustar_fondo_a_pantalla()
				_actualizar_fondo_selector()

	if not ruta_video_mapa.is_empty():
		if conservar_video_actual:
			if video_activo:
				ajustar_video_a_pantalla()
		else:
			preparar_video(ruta_zip, ruta_video_mapa)
	zip.close()

func preparar_video(ruta_zip: String, nombre_video: String):
	if skin_manager != null and not skin_manager.mostrar_videos:
		return
	if video_manager == null:
		return
	if video_fallido.get("ruta", "") == ruta_zip and video_fallido.get("video", "") == nombre_video:
		mostrar_aviso_video("No se pudo preparar el video; se usará la imagen del mapa.")
		return
	video_fallido.clear()
	if video_manager.tiene_cache(ruta_zip, nombre_video):
		reproducir_video(ruta_zip, nombre_video)
		return
	if OS.has_feature("android") and VideoMgr.extension_android(nombre_video):
		reproducir_video(ruta_zip, nombre_video)
		return
	if VideoMgr.video_nativo_disponible() and VideoMgr.extension_nativa(nombre_video):
		reproducir_video(ruta_zip, nombre_video)
		return
	if not VideoMgr.ffmpeg_disponible():
		if OS.has_feature("android"):
			mostrar_aviso_video(
				"Android no reconoce el contenedor .%s; prueba con MP4/H.264." %
				nombre_video.get_extension().to_lower()
			)
		else:
			mostrar_aviso_video("Instala FFmpeg para reproducir este formato de video.")
		return
	video_pendiente = {"ruta": ruta_zip, "video": nombre_video}
	mostrar_aviso_video("Preparando video...")
	video_manager.convertir(ruta_zip, nombre_video)

func _on_video_convertido(ruta_ogv: String, exito: bool):
	if video_pendiente.is_empty():
		return
	var pend = video_pendiente
	video_pendiente = {}
	if not exito:
		video_fallido = pend
		mostrar_aviso_video("No se pudo preparar el video; se usará la imagen del mapa.")
		if _juego_esperando_video:
			_juego_esperando_video = false
			_on_jugar_presionado()
		return
	if ruta_ogv != video_manager.ruta_cache(pend["ruta"], pend["video"]):
		push_error("La conversión de video no corresponde al mapa seleccionado.")
		_juego_esperando_video = false
		mostrar_aviso_video("El video preparado no corresponde al mapa seleccionado.")
		return
	if jugando:
		mostrar_aviso_video("Video preparado para la próxima partida.")
		return
	ocultar_aviso_video()
	reproducir_video(pend["ruta"], pend["video"])
	if _juego_esperando_video:
		_juego_esperando_video = false
		_on_jugar_presionado()

func reproducir_video(ruta_zip: String, nombre_video: String):
	if video_player == null or video_manager == null:
		return
	if skin_manager != null and not skin_manager.mostrar_videos:
		return
	video_es_nativo = false
	video_es_android = false
	# 1) Caché .ogv (Linux/Windows con ffmpeg)
	var stream = video_manager.cargar_video(ruta_zip, nombre_video)
	if stream != null:
		video_es_nativo = false
		video_player.stream = stream
		video_player.visible = true
		video_activo = true
		video_ruta_zip_actual = ruta_zip
		video_archivo_actual = nombre_video
		_actualizar_fondo_video_negro()
		_actualizar_fondo_selector()
		ajustar_video_a_pantalla()
		video_player.play()
		ocultar_aviso_video()
		_configurar_finalizacion_mapa()
		return
	# 2) Decodificador MediaCodec del plugin Android
	if OS.has_feature("android") and VideoMgr.extension_android(nombre_video):
		var ruta = video_manager.extraer_video(ruta_zip, nombre_video)
		if ruta == "" or video_player_android == null:
			mostrar_aviso_video("No se pudo extraer el video del mapa")
			return
		video_es_android = true
		video_es_nativo = false
		if not video_player_android.open_video(ruta):
			video_es_android = false
			return
		video_activo = true
		video_ruta_zip_actual = ruta_zip
		video_archivo_actual = nombre_video
		_actualizar_fondo_selector()
		ajustar_video_a_pantalla()
		video_player_android.play()
		ocultar_aviso_video()
		_configurar_finalizacion_mapa()
		return
	# 3) Ogg Theora, compatible con VideoStreamPlayer sin extensiones.
	if VideoMgr.video_nativo_disponible() and VideoMgr.extension_nativa(nombre_video) and video_player_nativo != null:
		var stream_nat = video_manager.cargar_video_nativo(ruta_zip, nombre_video)
		if stream_nat == null:
			return
		video_es_nativo = true
		video_player_nativo.stream = stream_nat
		video_player_nativo.visible = true
		video_activo = true
		video_ruta_zip_actual = ruta_zip
		video_archivo_actual = nombre_video
		_actualizar_fondo_selector()
		ajustar_video_a_pantalla()
		video_player_nativo.play()
		ocultar_aviso_video()
		_configurar_finalizacion_mapa()

func detener_video():
	_juego_esperando_video = false
	_video_espera_audio = false
	video_pendiente.clear()
	if video_manager != null and video_manager.esta_convirtiendo():
		video_manager.cancelar()
	video_activo = false
	video_es_nativo = false
	video_es_android = false
	video_ruta_zip_actual = ""
	video_archivo_actual = ""
	_aspecto_video_nativo_pendiente = false
	_tiempo_reintento_aspecto_video = 0.0
	_actualizar_fondo_video_negro()
	_actualizar_fondo_selector()
	if video_player != null:
		video_player.stop()
		video_player.visible = false
		video_player.stream = null
	if video_player_nativo != null:
		video_player_nativo.stop()
		video_player_nativo.visible = false
		video_player_nativo.stream = null
	if video_player_android != null:
		video_player_android.stop()
		video_player_android.visible = false
		video_player_android.stream = null
	ocultar_aviso_video()

func _reproductor_video_actual() -> Variant:
	if video_es_android:
		return video_player_android
	return video_player_nativo if video_es_nativo else video_player

func _on_android_video_error(message: String) -> void:
	video_activo = false
	video_es_android = false
	if video_player_android != null:
		video_player_android.visible = false
	_actualizar_fondo_video_negro()
	_actualizar_fondo_selector()
	mostrar_aviso_video(message)

func _actualizar_fondo_selector() -> void:
	var hay_fondo_mapa := (
		(fondo_sprite != null and fondo_sprite.texture != null)
		or video_activo
	)
	if fondo_selector_skin != null:
		fondo_selector_skin.visible = not hay_fondo_mapa and fondo_selector_skin.texture != null
	if fondo_menu_skin != null:
		fondo_menu_skin.visible = not hay_fondo_mapa and fondo_menu_skin.texture != null
	if fondo_multijugador_skin != null:
		fondo_multijugador_skin.visible = (
			not hay_fondo_mapa and fondo_multijugador_skin.texture != null
		)

func ajustar_video_a_pantalla():
	var tam_pant = get_viewport_rect().size
	if video_player != null:
		video_player.position = Vector2.ZERO
		video_player.size = tam_pant
	if video_player_nativo != null:
		video_player_nativo.position = Vector2.ZERO
		video_player_nativo.size = tam_pant
	if video_player_android != null:
		video_player_android.position = Vector2.ZERO
		video_player_android.size = tam_pant
	if fondo_video_negro != null:
		fondo_video_negro.position = Vector2.ZERO
		fondo_video_negro.size = tam_pant
	_aplicar_modo_aspecto_video()
	_actualizar_fondo_video_negro()

func _actualizar_fondo_video_negro() -> void:
	if fondo_video_negro != null:
		fondo_video_negro.visible = video_activo

func _aplicar_modo_aspecto_video() -> void:
	if skin_manager == null:
		return
	var modo_estirado := skin_manager.modo_aspecto_video == "stretch"
	if video_es_android and video_player_android != null:
		video_player_android.stretch_mode = (
			TextureRect.STRETCH_SCALE if modo_estirado else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		)
		return
	if not video_activo:
		return
	var reproductor: VideoStreamPlayer = _reproductor_video_actual()
	if reproductor == null:
		return
	reproductor.expand = true
	if modo_estirado:
		reproductor.position = Vector2.ZERO
		reproductor.size = get_viewport_rect().size
		_aspecto_video_nativo_pendiente = false
		return
	var textura_video := reproductor.get_video_texture()
	if textura_video == null:
		_aspecto_video_nativo_pendiente = true
		return
	var tam_video := Vector2(textura_video.get_size())
	if tam_video.x <= 0.0 or tam_video.y <= 0.0:
		_aspecto_video_nativo_pendiente = true
		return
	var rect_video := _calcular_rect_video_proporcional(tam_video, get_viewport_rect().size)
	reproductor.position = rect_video.position
	reproductor.size = rect_video.size
	_aspecto_video_nativo_pendiente = false

func _calcular_rect_video_proporcional(tam_video: Vector2, tam_pantalla: Vector2) -> Rect2:
	if tam_video.x <= 0.0 or tam_video.y <= 0.0 or tam_pantalla.x <= 0.0 or tam_pantalla.y <= 0.0:
		return Rect2(Vector2.ZERO, tam_pantalla)
	var escala := minf(tam_pantalla.x / tam_video.x, tam_pantalla.y / tam_video.y)
	var tam_ajustado := tam_video * escala
	return Rect2((tam_pantalla - tam_ajustado) * 0.5, tam_ajustado)

func mostrar_aviso_video(texto: String):
	if lbl_estado_video == null:
		return
	lbl_estado_video.text = texto
	lbl_estado_video.visible = true

func ocultar_aviso_video():
	if lbl_estado_video != null:
		lbl_estado_video.visible = false

func ajustar_fondo_a_pantalla():
	if fondo_sprite.texture == null:
		return
	var tam_pant = get_viewport_rect().size
	var tam_tex = fondo_sprite.texture.get_size()
	var escala = max(tam_pant.x / tam_tex.x, tam_pant.y / tam_tex.y)
	fondo_sprite.scale = Vector2(escala, escala)
	fondo_sprite.position = tam_pant / 2.0

func construir_hud_juego():
	hud_juego = Control.new()
	hud_juego.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_juego.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_juego.visible = false
	capa_ui.add_child(hud_juego)
	
	lbl_hud_score = Label.new()
	lbl_hud_score.text = "00000000"
	lbl_hud_score.z_index = 20
	lbl_hud_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hud_score.add_theme_font_size_override("font_size", 26)
	lbl_hud_score.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lbl_hud_score.offset_left = -260
	lbl_hud_score.offset_top = 12
	lbl_hud_score.offset_right = -18
	lbl_hud_score.offset_bottom = 48
	hud_juego.add_child(lbl_hud_score)
	
	lbl_hud_acc = Label.new()
	lbl_hud_acc.text = "100.00%"
	lbl_hud_acc.z_index = 20
	lbl_hud_acc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hud_acc.add_theme_font_size_override("font_size", 18)
	lbl_hud_acc.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lbl_hud_acc.offset_left = -260
	lbl_hud_acc.offset_top = 50
	lbl_hud_acc.offset_right = -18
	lbl_hud_acc.offset_bottom = 76
	hud_juego.add_child(lbl_hud_acc)
	
	lbl_hud_tiempo = Label.new()
	lbl_hud_tiempo.text = "0:00 / 0:00"
	lbl_hud_tiempo.z_index = 20
	lbl_hud_tiempo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_hud_tiempo.add_theme_font_size_override("font_size", 16)
	lbl_hud_tiempo.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lbl_hud_tiempo.offset_left = -260
	lbl_hud_tiempo.offset_top = 78
	lbl_hud_tiempo.offset_right = -18
	lbl_hud_tiempo.offset_bottom = 100
	hud_juego.add_child(lbl_hud_tiempo)

	var imagen_solida = Image.create(1, 1, false, Image.FORMAT_RGBA8)
	imagen_solida.fill(Color.WHITE)
	textura_solida_hud = ImageTexture.create_from_image(imagen_solida)

	pista_barra_vida = Panel.new()
	pista_barra_vida.name = "ScorebarTrack"
	pista_barra_vida.position = Vector2(1.0, 12.0)
	pista_barra_vida.size = Vector2(308.0, 16.0)
	pista_barra_vida.z_index = 18
	pista_barra_vida.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_juego.add_child(pista_barra_vida)

	fondo_barra_vida = TextureRect.new()
	fondo_barra_vida.name = "ScorebarBackground"
	fondo_barra_vida.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_barra_vida.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo_barra_vida.stretch_mode = TextureRect.STRETCH_SCALE
	fondo_barra_vida.z_index = 19
	hud_juego.add_child(fondo_barra_vida)

	barra_vida = TextureProgressBar.new()
	barra_vida.name = "ScorebarHealth"
	barra_vida.min_value = 0.0
	barra_vida.max_value = 100.0
	vida_hud_mostrada = vida_actual
	barra_vida.value = vida_hud_mostrada
	barra_vida.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	barra_vida.texture_under = null
	barra_vida.texture_progress = textura_solida_hud
	barra_vida.set_anchors_preset(Control.PRESET_TOP_LEFT)
	barra_vida.z_index = 20
	barra_vida.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_juego.add_child(barra_vida)

	marcador_barra_vida = TextureRect.new()
	marcador_barra_vida.name = "ScorebarMarker"
	marcador_barra_vida.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marcador_barra_vida.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	marcador_barra_vida.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	marcador_barra_vida.z_index = 21
	marcador_barra_vida.visible = false
	hud_juego.add_child(marcador_barra_vida)
	_aplicar_skin_barra_vida()
	
	lbl_hud_combo = Label.new()
	lbl_hud_combo.text = ""
	lbl_hud_combo.z_index = 20
	lbl_hud_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_hud_combo.add_theme_font_size_override("font_size", 34)
	lbl_hud_combo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lbl_hud_combo.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lbl_hud_combo.offset_top = 8
	lbl_hud_combo.offset_bottom = 56
	hud_juego.add_child(lbl_hud_combo)

	img_evento_descanso = TextureRect.new()
	img_evento_descanso.name = "BreakSelection"
	contenedor_evento_descanso = Control.new()
	contenedor_evento_descanso.name = "BreakSelectionEvent"
	contenedor_evento_descanso.set_anchors_preset(Control.PRESET_CENTER)
	contenedor_evento_descanso.offset_left = -150
	contenedor_evento_descanso.offset_top = -90
	contenedor_evento_descanso.offset_right = 150
	contenedor_evento_descanso.offset_bottom = 110
	contenedor_evento_descanso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contenedor_evento_descanso.z_index = 30
	contenedor_evento_descanso.visible = false
	hud_juego.add_child(contenedor_evento_descanso)

	img_evento_descanso.set_anchors_preset(Control.PRESET_CENTER_TOP)
	img_evento_descanso.offset_left = -80
	img_evento_descanso.offset_top = 0
	img_evento_descanso.offset_right = 80
	img_evento_descanso.offset_bottom = 135
	img_evento_descanso.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img_evento_descanso.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img_evento_descanso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contenedor_evento_descanso.add_child(img_evento_descanso)

	panel_evento_descanso = PanelContainer.new()
	panel_evento_descanso.name = "BreakSelectionBanner"
	panel_evento_descanso.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel_evento_descanso.offset_left = -140
	panel_evento_descanso.offset_top = 126
	panel_evento_descanso.offset_right = 140
	panel_evento_descanso.offset_bottom = 182
	panel_evento_descanso.custom_minimum_size = Vector2(280, 56)
	var estilo_evento_descanso := StyleBoxFlat.new()
	estilo_evento_descanso.bg_color = Color(0.055, 0.065, 0.07, 0.94)
	estilo_evento_descanso.set_corner_radius_all(9)
	estilo_evento_descanso.content_margin_left = 14.0
	estilo_evento_descanso.content_margin_right = 14.0
	estilo_evento_descanso.content_margin_top = 5.0
	estilo_evento_descanso.content_margin_bottom = 5.0
	panel_evento_descanso.add_theme_stylebox_override("panel", estilo_evento_descanso)
	panel_evento_descanso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contenedor_evento_descanso.add_child(panel_evento_descanso)

	var fila_evento_descanso := HBoxContainer.new()
	fila_evento_descanso.alignment = BoxContainer.ALIGNMENT_CENTER
	fila_evento_descanso.add_theme_constant_override("separation", 10)
	panel_evento_descanso.add_child(fila_evento_descanso)
	var lbl_marca_inicio := Label.new()
	lbl_marca_inicio.text = "✓"
	lbl_marca_inicio.add_theme_font_size_override("font_size", 25)
	fila_evento_descanso.add_child(lbl_marca_inicio)
	marcas_evento_descanso.append(lbl_marca_inicio)
	var lbl_separador_inicio := Label.new()
	lbl_separador_inicio.text = "·"
	lbl_separador_inicio.add_theme_font_size_override("font_size", 20)
	fila_evento_descanso.add_child(lbl_separador_inicio)
	lbl_estado_evento_descanso = Label.new()
	lbl_estado_evento_descanso.name = "BreakSelectionStatus"
	lbl_estado_evento_descanso.add_theme_font_size_override("font_size", 25)
	fila_evento_descanso.add_child(lbl_estado_evento_descanso)
	var lbl_separador_fin := Label.new()
	lbl_separador_fin.text = "·"
	lbl_separador_fin.add_theme_font_size_override("font_size", 20)
	fila_evento_descanso.add_child(lbl_separador_fin)
	var lbl_marca_fin := Label.new()
	lbl_marca_fin.text = "✓"
	lbl_marca_fin.add_theme_font_size_override("font_size", 25)
	fila_evento_descanso.add_child(lbl_marca_fin)
	marcas_evento_descanso.append(lbl_marca_fin)
	for marca in marcas_evento_descanso:
		marca.add_theme_color_override("font_color", Color(0.26, 0.82, 0.35))
	for separador in [lbl_separador_inicio, lbl_separador_fin]:
		separador.add_theme_color_override("font_color", Color(1.0, 0.25, 0.42))
	var indicadores = HBoxContainer.new()
	indicadores.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	indicadores.offset_left = 18
	indicadores.offset_top = -72
	indicadores.offset_right = 350
	indicadores.offset_bottom = -14
	indicadores.add_theme_constant_override("separation", 8)
	indicadores.mouse_filter = Control.MOUSE_FILTER_IGNORE
	indicadores.z_index = 20
	hud_juego.add_child(indicadores)
	lbl_hud_tecla_1 = _crear_indicador_entrada(indicadores, "Z")
	lbl_hud_tecla_2 = _crear_indicador_entrada(indicadores, "X")
	lbl_hud_mouse_izq = _crear_indicador_entrada(indicadores, "M1")
	lbl_hud_mouse_der = _crear_indicador_entrada(indicadores, "M2")
	
	panel_hud_mj = PanelContainer.new()
	panel_hud_mj.z_index = 20
	panel_hud_mj.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel_hud_mj.offset_left = 12
	panel_hud_mj.offset_top = 12
	panel_hud_mj.offset_right = 320
	panel_hud_mj.offset_bottom = 12
	panel_hud_mj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_hud_mj.visible = false
	var estilo_mj = StyleBoxFlat.new()
	estilo_mj.bg_color = Color(0.05, 0.06, 0.10, 0.72)
	estilo_mj.set_corner_radius_all(8)
	estilo_mj.set_content_margin_all(8)
	estilo_mj.border_width_left = 3
	estilo_mj.border_color = Color(0.35, 0.65, 1.0, 0.9)
	panel_hud_mj.add_theme_stylebox_override("panel", estilo_mj)
	hud_juego.add_child(panel_hud_mj)
	
	var col_mj = VBoxContainer.new()
	col_mj.add_theme_constant_override("separation", 4)
	col_mj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_hud_mj.add_child(col_mj)
	
	lbl_hud_mj_titulo = Label.new()
	lbl_hud_mj_titulo.text = "CLASIFICACIÓN"
	lbl_hud_mj_titulo.add_theme_font_size_override("font_size", 11)
	lbl_hud_mj_titulo.modulate = Color(0.55, 0.72, 0.95)
	lbl_hud_mj_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col_mj.add_child(lbl_hud_mj_titulo)
	
	lista_hud_mj = VBoxContainer.new()
	lista_hud_mj.add_theme_constant_override("separation", 2)
	lista_hud_mj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col_mj.add_child(lista_hud_mj)

func _crear_indicador_entrada(padre: HBoxContainer, texto: String) -> Label:
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(68, 52)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var estilo = StyleBoxFlat.new()
	estilo.bg_color = Color(0.04, 0.06, 0.10, 0.72)
	estilo.set_corner_radius_all(7)
	estilo.set_content_margin_all(4)
	panel.add_theme_stylebox_override("panel", estilo)
	padre.add_child(panel)
	var etiqueta = Label.new()
	etiqueta.text = texto
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	etiqueta.add_theme_font_size_override("font_size", 14)
	etiqueta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(etiqueta)
	return etiqueta

func _registrar_pulsacion_tecla(keycode: int):
	if not jugando or skin_manager == null:
		return
	if _coincide_tecla_indicador(keycode, skin_manager.tecla_juego_1):
		pulsaciones_tecla_1 += 1
		indicador_tecla_1_hasta_ms = Time.get_ticks_msec() + 160
	if _coincide_tecla_indicador(keycode, skin_manager.tecla_juego_2):
		pulsaciones_tecla_2 += 1
		indicador_tecla_2_hasta_ms = Time.get_ticks_msec() + 160

func _coincide_tecla_indicador(a: int, b: int) -> bool:
	if a == b:
		return true
	if a == KEY_NONE or b == KEY_NONE:
		return false
	return OS.get_keycode_string(a) == OS.get_keycode_string(b)

func _registrar_pulsacion_mouse(button_index: int):
	if not jugando:
		return
	var ahora_ms = Time.get_ticks_msec()
	if button_index == MOUSE_BUTTON_LEFT:
		pulsaciones_mouse_izq += 1
		indicador_mouse_izq_hasta_ms = ahora_ms + 160
	elif button_index == MOUSE_BUTTON_RIGHT:
		pulsaciones_mouse_der += 1
		indicador_mouse_der_hasta_ms = ahora_ms + 160

func _actualizar_indicadores_entrada():
	if entrada == null or skin_manager == null:
		return
	var ahora_usec = Time.get_ticks_usec()
	if ahora_usec < _proxima_actualizacion_hud_entrada_usec:
		return
	_proxima_actualizacion_hud_entrada_usec = ahora_usec + INTERVALO_ACTUALIZACION_HUD_ENTRADA_USEC
	var ahora_ms = Time.get_ticks_msec()
	if lbl_hud_tecla_1 != null:
		var texto = "%s\n%d" % [
			OS.get_keycode_string(skin_manager.tecla_juego_1),
			pulsaciones_tecla_1
		]
		var presionada = entrada.tecla_presionada(skin_manager.tecla_juego_1)
		_actualizar_visual_indicador_entrada(
			lbl_hud_tecla_1,
			texto,
			presionada or ahora_ms < indicador_tecla_1_hasta_ms
		)
	if lbl_hud_tecla_2 != null:
		var texto = "%s\n%d" % [
			OS.get_keycode_string(skin_manager.tecla_juego_2),
			pulsaciones_tecla_2
		]
		var presionada = entrada.tecla_presionada(skin_manager.tecla_juego_2)
		_actualizar_visual_indicador_entrada(
			lbl_hud_tecla_2,
			texto,
			presionada or ahora_ms < indicador_tecla_2_hasta_ms
		)
	if lbl_hud_mouse_izq != null:
		var texto = "M1\n%d" % pulsaciones_mouse_izq
		var presionado = entrada.boton_mouse_presionado(MOUSE_BUTTON_LEFT)
		_actualizar_visual_indicador_entrada(
			lbl_hud_mouse_izq,
			texto,
			presionado or ahora_ms < indicador_mouse_izq_hasta_ms
		)
	if lbl_hud_mouse_der != null:
		var texto = "M2\n%d" % pulsaciones_mouse_der
		var presionado = entrada.boton_mouse_presionado(MOUSE_BUTTON_RIGHT)
		_actualizar_visual_indicador_entrada(
			lbl_hud_mouse_der,
			texto,
			presionado or ahora_ms < indicador_mouse_der_hasta_ms
		)

func _actualizar_visual_indicador_entrada(etiqueta: Label, texto: String, activo: bool):
	if etiqueta.text != texto:
		etiqueta.text = texto
	var color = Color(0.35, 1.0, 0.65) if activo else Color(0.78, 0.84, 0.94)
	if etiqueta.modulate != color:
		etiqueta.modulate = color

func construir_panel_pausa():
	panel_pausa = Control.new()
	panel_pausa.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_pausa.visible = false
	panel_pausa.mouse_filter = Control.MOUSE_FILTER_STOP
	capa_ui.add_child(panel_pausa)

	fondo_pausa_respaldo = ColorRect.new()
	fondo_pausa_respaldo.color = Color(0.01, 0.02, 0.05, 0.78)
	fondo_pausa_respaldo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo_pausa_respaldo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_pausa.add_child(fondo_pausa_respaldo)

	fondo_pausa_skin = TextureRect.new()
	fondo_pausa_skin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo_pausa_skin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo_pausa_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo_pausa_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_pausa_skin.visible = false
	panel_pausa.add_child(fondo_pausa_skin)

	var centro = CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel_pausa.add_child(centro)

	panel_visual_pausa = PanelContainer.new()
	panel_visual_pausa.custom_minimum_size = Vector2(450, 390)
	estilo_panel_pausa_respaldo = crear_estilo_tarjeta(Color(0.07, 0.09, 0.14, 0.98), Color(0.35, 0.78, 1.0, 0.85))
	panel_visual_pausa.add_theme_stylebox_override("panel", estilo_panel_pausa_respaldo)
	centro.add_child(panel_visual_pausa)

	var margen = MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 24)
	margen.add_theme_constant_override("margin_right", 24)
	margen.add_theme_constant_override("margin_top", 22)
	margen.add_theme_constant_override("margin_bottom", 22)
	panel_visual_pausa.add_child(margen)

	contenido_pausa = VBoxContainer.new()
	contenido_pausa.add_theme_constant_override("separation", 14)
	margen.add_child(contenido_pausa)

	titulo_pausa = Label.new()
	titulo_pausa.text = "PAUSADO"
	titulo_pausa.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo_pausa.add_theme_font_size_override("font_size", 30)
	titulo_pausa.modulate = Color(0.55, 0.9, 1.0)
	contenido_pausa.add_child(titulo_pausa)

	lbl_mapa_pausa = Label.new()
	lbl_mapa_pausa.text = ""
	lbl_mapa_pausa.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_mapa_pausa.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_mapa_pausa.modulate = Color(0.82, 0.87, 0.96)
	contenido_pausa.add_child(lbl_mapa_pausa)

	btn_pausa_reanudar = Button.new()
	btn_pausa_reanudar.text = "Reanudar (Esc)"
	btn_pausa_reanudar.custom_minimum_size = Vector2(0, 42)
	btn_pausa_reanudar.pressed.connect(reanudar_juego)
	contenido_pausa.add_child(btn_pausa_reanudar)

	btn_pausa_reintentar = Button.new()
	btn_pausa_reintentar.text = "Reintentar"
	btn_pausa_reintentar.custom_minimum_size = Vector2(0, 42)
	btn_pausa_reintentar.pressed.connect(_reintentar_desde_pausa)
	contenido_pausa.add_child(btn_pausa_reintentar)

	btn_pausa_salir = Button.new()
	btn_pausa_salir.text = "Salir a selección de mapas"
	btn_pausa_salir.custom_minimum_size = Vector2(0, 42)
	btn_pausa_salir.pressed.connect(_salir_desde_pausa)
	contenido_pausa.add_child(btn_pausa_salir)
	_aplicar_skin_panel_pausa()

func construir_animacion_derrota():
	panel_derrota = Control.new()
	panel_derrota.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_derrota.z_index = 100
	panel_derrota.mouse_filter = Control.MOUSE_FILTER_STOP
	panel_derrota.visible = false
	capa_ui.add_child(panel_derrota)

	fondo_derrota_skin = TextureRect.new()
	fondo_derrota_skin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo_derrota_skin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo_derrota_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo_derrota_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_derrota_skin.visible = false
	panel_derrota.add_child(fondo_derrota_skin)

	fondo_derrota = ColorRect.new()
	fondo_derrota.color = Color(0.0, 0.0, 0.0, 0.0)
	fondo_derrota.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo_derrota.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_derrota.add_child(fondo_derrota)

	imagen_derrota_skin = TextureRect.new()
	imagen_derrota_skin.set_anchors_preset(Control.PRESET_CENTER)
	imagen_derrota_skin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	imagen_derrota_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	imagen_derrota_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	imagen_derrota_skin.visible = false
	panel_derrota.add_child(imagen_derrota_skin)

	lbl_derrota = Label.new()
	lbl_derrota.text = "FALLASTE"
	lbl_derrota.set_anchors_preset(Control.PRESET_CENTER)
	lbl_derrota.offset_left = -260
	lbl_derrota.offset_top = -55
	lbl_derrota.offset_right = 260
	lbl_derrota.offset_bottom = 55
	lbl_derrota.pivot_offset = Vector2(260, 55)
	lbl_derrota.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_derrota.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_derrota.add_theme_font_size_override("font_size", 64)
	lbl_derrota.modulate = Color(1.0, 0.22, 0.2, 0.0)
	lbl_derrota.scale = Vector2(0.72, 0.72)
	lbl_derrota.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_derrota.add_child(lbl_derrota)
	_aplicar_skin_animacion_derrota()

func _aplicar_skin_animacion_derrota():
	if fondo_derrota_skin != null:
		fondo_derrota_skin.texture = null
		fondo_derrota_skin.visible = false
	if imagen_derrota_skin != null:
		imagen_derrota_skin.texture = null
		imagen_derrota_skin.visible = false
	if lbl_derrota != null:
		lbl_derrota.visible = false

func _obtener_offset_id_seleccionado() -> String:
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		return ""
	var dificultades: Array = biblioteca_mapas[indice_mapa_sel].get("dificultades", [])
	if indice_dif_sel < 0 or indice_dif_sel >= dificultades.size():
		return ""
	return str(dificultades[indice_dif_sel].get("offset_id", ""))

func _actualizar_labels_offset():
	var id_mapa = _obtener_offset_id_seleccionado()
	var mapa_seleccionado = not id_mapa.is_empty()
	if skin_manager != null and mapa_seleccionado:
		offset_mapa_actual_ms = skin_manager.obtener_offset_mapa(id_mapa)
	if lbl_offset_mapa_sel != null:
		if mapa_seleccionado:
			lbl_offset_mapa_sel.text = "Offset local: %+.0f ms\nPositivo retrasa los objetos." % offset_mapa_actual_ms
		else:
			lbl_offset_mapa_sel.text = "Selecciona una dificultad para configurar su offset local."
	if controles_offset_mapa != null:
		controles_offset_mapa.visible = mapa_seleccionado
		for boton in botones_offset_mapa:
			boton.disabled = not mapa_seleccionado
	if lbl_mapa_pausa != null and indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
		var mapa: Dictionary = biblioteca_mapas[indice_mapa_sel]
		var dificultades: Array = mapa.get("dificultades", [])
		if indice_dif_sel >= 0 and indice_dif_sel < dificultades.size():
			lbl_mapa_pausa.text = "%s — %s" % [mapa.get("titulo", ""), dificultades[indice_dif_sel].get("version", "")]

func _ajustar_offset_mapa(cambio_ms: float):
	var id_mapa = _obtener_offset_id_seleccionado()
	if id_mapa.is_empty() or skin_manager == null:
		return
	offset_mapa_actual_ms = clampf(offset_mapa_actual_ms + cambio_ms, -50.0, 50.0)
	skin_manager.establecer_offset_mapa(id_mapa, offset_mapa_actual_ms)
	_actualizar_labels_offset()

func _restablecer_offset_mapa():
	var id_mapa = _obtener_offset_id_seleccionado()
	if id_mapa.is_empty() or skin_manager == null:
		return
	offset_mapa_actual_ms = 0.0
	skin_manager.establecer_offset_mapa(id_mapa, 0.0)
	_actualizar_labels_offset()

func _tiempo_mapa_desde_audio(tiempo_audio: float) -> float:
	# osu! global offset advances gameplay; beatmap-local offset moves it oppositely.
	var offset_total = skin_manager.offset_global_ms - offset_mapa_actual_ms
	return maxf(0.0, tiempo_audio + offset_total / 1000.0 * _velocidad_mapa())

func _tiempo_juego_para_entrada() -> float:
	if procesando_fotograma_replay:
		return tiempo_fotograma_replay
	if pausa_activa:
		return _tiempo_entrada_ultimo_frame
	if musica_iniciada and $AudioStreamPlayer.playing and not $AudioStreamPlayer.stream_paused:
		var tiempo_audio := maxf(
			0.0,
			$AudioStreamPlayer.get_playback_position()
				+ (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * _velocidad_mapa()
		)
		if red != null and red.activo() and _mj_tiempo_inicio_ms > 0:
			var inicio_local := _mj_tiempo_inicio_ms
			if not red.es_host:
				inicio_local = red.reloj_local_desde_host(_mj_tiempo_inicio_ms)
			var esperado := (float(Time.get_ticks_msec()) - float(inicio_local)) / 1000.0 * _velocidad_mapa()
			if esperado > 0.0 and absf(esperado - tiempo_audio) > 0.12:
				tiempo_audio = esperado
		return _tiempo_mapa_desde_audio(tiempo_audio)
	if _tiempo_entrada_ultimo_usec > 0:
		var transcurrido := float(Time.get_ticks_usec() - _tiempo_entrada_ultimo_usec) / 1000000.0
		return _tiempo_entrada_ultimo_frame + maxf(0.0, transcurrido) * _velocidad_mapa()
	return tiempo_jugado_seg if musica_iniciada else -tiempo_espera * _velocidad_mapa()

func alternar_pausa():
	if pausa_activa:
		reanudar_juego()
	else:
		_pausar_juego()

func _puede_saltar_intro() -> bool:
	if not jugando or pausa_activa or tiempo_primer_objeto <= 0.0:
		return false
	if not replay_actual.is_empty():
		return false
	if skin_manager == null or not skin_manager.permitir_skip_intro:
		return false
	if $AudioStreamPlayer.stream == null or (red != null and red.activo()):
		return false
	var tiempo_audio := 0.0
	if musica_iniciada:
		tiempo_audio = $AudioStreamPlayer.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * _velocidad_mapa()
		tiempo_audio = maxf(0.0, tiempo_audio)
	var tiempo_mapa := _tiempo_mapa_desde_audio(tiempo_audio)
	return tiempo_primer_objeto - tiempo_mapa > TIEMPO_MINIMO_SKIP_INTRO * _velocidad_mapa()

func _tiempo_audio_salto_intro() -> float:
	var offset_seg = (skin_manager.offset_global_ms - offset_mapa_actual_ms) / 1000.0 * _velocidad_mapa()
	return maxf(0.0, tiempo_primer_objeto - TIEMPO_MINIMO_SKIP_INTRO * _velocidad_mapa() - offset_seg)

func _saltar_intro() -> void:
	if not _puede_saltar_intro():
		return
	var tiempo_salto := _tiempo_audio_salto_intro()
	$AudioStreamPlayer.stop()
	$AudioStreamPlayer.play(tiempo_salto)
	musica_iniciada = true
	tiempo_espera = 0.0
	lbl_preparate.visible = false
	btn_saltar_intro.visible = false
	tiempo_jugado_seg = _tiempo_mapa_desde_audio(tiempo_salto)
	if video_activo:
		var reproductor_video = _reproductor_video_actual()
		if reproductor_video != null and reproductor_video.stream != null:
			reproductor_video.stop()
			reproductor_video.play()
			reproductor_video.stream_position = clampf(tiempo_salto, 0.0, reproductor_video.get_stream_length())
			reproductor_video.paused = false
			_video_espera_audio = false

func _pausar_juego(automatico_por_foco: bool = false):
	if not jugando or partida_terminada or derrota_pendiente or vida_actual <= 0.0 or pausa_activa:
		return
	_tiempo_entrada_ultimo_frame = _tiempo_juego_para_entrada()
	_tiempo_entrada_ultimo_usec = Time.get_ticks_usec()
	if grabacion_replay != null:
		botones_grabacion_replay = 0
		_grabar_fotograma_replay(_tiempo_entrada_ultimo_frame, entrada.posicion(0))
	pausa_activa = true
	for reproductor in reproductores_nightcore.values():
		reproductor.stop()
	entrada.cursor_automatico_activo = false
	autopilot_objetivo_id = 0
	if btn_saltar_intro != null:
		btn_saltar_intro.visible = false
	pausa_por_foco = automatico_por_foco
	entrada.establecer_bloqueada(true)
	audio_reproduciendose_antes_pausa = $AudioStreamPlayer.playing
	if audio_reproduciendose_antes_pausa:
		$AudioStreamPlayer.stream_paused = true
	var reproductor_video = _reproductor_video_actual()
	video_reproduciendose_antes_pausa = reproductor_video != null and reproductor_video.is_playing()
	if video_reproduciendose_antes_pausa:
		reproductor_video.paused = true
	if cursor_osu != null:
		cursor_osu.establecer_pausado(true)
	if btn_pausa_reintentar != null:
		btn_pausa_reintentar.disabled = red != null and red.activo()
	if panel_pausa != null:
		panel_pausa.visible = true
	if btn_volver != null:
		btn_volver.visible = false
	_actualizar_labels_offset()

func reanudar_juego():
	if not pausa_activa:
		return
	_tiempo_entrada_ultimo_usec = Time.get_ticks_usec()
	pausa_activa = false
	pausa_por_foco = false
	entrada.establecer_bloqueada(false)
	if grabacion_replay != null:
		botones_grabacion_replay = _botones_fisicos_replay()
		_grabar_fotograma_replay(_tiempo_entrada_ultimo_frame, entrada.posicion(0))
	panel_pausa.visible = false
	if audio_reproduciendose_antes_pausa:
		$AudioStreamPlayer.stream_paused = false
	audio_reproduciendose_antes_pausa = false
	var reproductor_video = _reproductor_video_actual()
	if video_reproduciendose_antes_pausa and reproductor_video != null and not _video_espera_audio:
		reproductor_video.paused = false
	video_reproduciendose_antes_pausa = false
	if cursor_osu != null:
		cursor_osu.establecer_pausado(false)
	if btn_volver != null:
		btn_volver.visible = jugando

func _reintentar_desde_pausa():
	if red != null and red.activo():
		return
	reanudar_juego()
	_on_jugar_presionado()

func _salir_desde_pausa():
	reanudar_juego()
	volver_al_menu()

func construir_panel_resultados():
	panel_resultados = Control.new()
	panel_resultados.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_resultados.visible = false
	capa_ui.add_child(panel_resultados)

	fondo_resultados_skin = TextureRect.new()
	fondo_resultados_skin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo_resultados_skin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo_resultados_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo_resultados_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_resultados_skin.visible = false
	panel_resultados.add_child(fondo_resultados_skin)
	
	fondo_resultados_sombra = ColorRect.new()
	fondo_resultados_sombra.color = Color(0.0, 0.0, 0.0, 0.68)
	fondo_resultados_sombra.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo_resultados_sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_resultados.add_child(fondo_resultados_sombra)
	
	centro_resultados = CenterContainer.new()
	centro_resultados.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_resultados.add_child(centro_resultados)
	
	panel_visual_resultados = PanelContainer.new()
	panel_visual_resultados.custom_minimum_size = Vector2(1000, 0)
	panel_visual_resultados.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.055, 0.065, 0.095, 0.97), Color(0.35, 0.78, 1.0, 0.72))
	)
	centro_resultados.add_child(panel_visual_resultados)
	
	var margen = MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 24)
	margen.add_theme_constant_override("margin_right", 24)
	margen.add_theme_constant_override("margin_top", 12)
	margen.add_theme_constant_override("margin_bottom", 12)
	panel_visual_resultados.add_child(margen)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 11)
	margen.add_child(vbox)

	var encabezado = HBoxContainer.new()
	encabezado.add_theme_constant_override("separation", 14)
	vbox.add_child(encabezado)
	var titulos_encabezado = VBoxContainer.new()
	titulos_encabezado.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titulos_encabezado.add_theme_constant_override("separation", 2)
	encabezado.add_child(titulos_encabezado)

	lbl_res_subtitulo = Label.new()
	lbl_res_subtitulo.text = "NIVEL COMPLETADO"
	lbl_res_subtitulo.add_theme_font_size_override("font_size", 12)
	lbl_res_subtitulo.modulate = Color(0.35, 0.82, 1.0)
	titulos_encabezado.add_child(lbl_res_subtitulo)
	
	lbl_res_titulo = Label.new()
	lbl_res_titulo.text = "Artista - Canción [Dificultad]"
	lbl_res_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_res_titulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_res_titulo.add_theme_font_size_override("font_size", 21)
	titulos_encabezado.add_child(lbl_res_titulo)

	lbl_res_envio_global = Label.new()
	lbl_res_envio_global.name = "EstadoEnvioGlobal"
	lbl_res_envio_global.add_theme_font_size_override("font_size", 11)
	lbl_res_envio_global.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titulos_encabezado.add_child(lbl_res_envio_global)

	img_res_titulo_skin = TextureRect.new()
	img_res_titulo_skin.custom_minimum_size = Vector2(150, 34)
	img_res_titulo_skin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img_res_titulo_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img_res_titulo_skin.visible = false
	encabezado.add_child(img_res_titulo_skin)
	lbl_res_etiqueta = Label.new()
	lbl_res_etiqueta.text = "RESULTADOS"
	lbl_res_etiqueta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_res_etiqueta.add_theme_font_size_override("font_size", 15)
	lbl_res_etiqueta.modulate = Color(0.78, 0.86, 1.0)
	encabezado.add_child(lbl_res_etiqueta)

	vbox.add_child(HSeparator.new())

	var columnas_resultados = HBoxContainer.new()
	columnas_resultados.add_theme_constant_override("separation", 18)
	columnas_resultados.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(columnas_resultados)
	var columna_principal = VBoxContainer.new()
	columna_principal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columna_principal.add_theme_constant_override("separation", 10)
	columnas_resultados.add_child(columna_principal)
	var columna_lateral = VBoxContainer.new()
	columna_lateral.custom_minimum_size = Vector2(210, 0)
	columna_lateral.add_theme_constant_override("separation", 10)
	columnas_resultados.add_child(columna_lateral)
	var titulo_ranking_resultados = Label.new()
	titulo_ranking_resultados.text = "RANKING"
	titulo_ranking_resultados.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo_ranking_resultados.add_theme_font_size_override("font_size", 28)
	titulo_ranking_resultados.modulate = Color(0.92, 0.95, 1.0)
	columna_lateral.add_child(titulo_ranking_resultados)

	var resumen = HBoxContainer.new()
	resumen.add_theme_constant_override("separation", 18)
	columna_principal.add_child(resumen)

	var tarjeta_rango = PanelContainer.new()
	tarjeta_rango.custom_minimum_size = Vector2(210, 230)
	tarjeta_rango.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.09, 0.11, 0.16, 0.95), Color(0.35, 0.78, 1.0, 0.45))
	)
	columna_lateral.add_child(tarjeta_rango)
	var contenido_rango = VBoxContainer.new()
	contenido_rango.alignment = BoxContainer.ALIGNMENT_CENTER
	contenido_rango.add_theme_constant_override("separation", 3)
	tarjeta_rango.add_child(contenido_rango)
	var etiqueta_rango = Label.new()
	etiqueta_rango.text = "RANGO"
	etiqueta_rango.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta_rango.add_theme_font_size_override("font_size", 12)
	etiqueta_rango.modulate = Color(0.65, 0.73, 0.86)
	contenido_rango.add_child(etiqueta_rango)

	img_res_rango = TextureRect.new()
	img_res_rango.custom_minimum_size = Vector2(180, 155)
	img_res_rango.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	img_res_rango.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img_res_rango.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img_res_rango.visible = false
	contenido_rango.add_child(img_res_rango)

	lbl_res_rango = Label.new()
	lbl_res_rango.text = "SS"
	lbl_res_rango.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_res_rango.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_res_rango.add_theme_font_size_override("font_size", 112)
	contenido_rango.add_child(lbl_res_rango)

	var datos_principales = VBoxContainer.new()
	datos_principales.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	datos_principales.add_theme_constant_override("separation", 6)
	resumen.add_child(datos_principales)
	var etiqueta_score = Label.new()
	etiqueta_score.text = "PUNTUACIÓN TOTAL"
	etiqueta_score.add_theme_font_size_override("font_size", 12)
	etiqueta_score.modulate = Color(0.68, 0.76, 0.9)
	datos_principales.add_child(etiqueta_score)
	
	lbl_res_score = Label.new()
	lbl_res_score.text = "00000000"
	lbl_res_score.add_theme_font_size_override("font_size", 38)
	datos_principales.add_child(lbl_res_score)

	barra_res_precision = ProgressBar.new()
	barra_res_precision.min_value = 0.0
	barra_res_precision.max_value = 100.0
	barra_res_precision.value = 100.0
	barra_res_precision.show_percentage = false
	barra_res_precision.custom_minimum_size = Vector2(0, 12)
	barra_res_precision.add_theme_stylebox_override(
		"background",
		crear_estilo_tarjeta(Color(0.025, 0.03, 0.045, 1.0), Color(0.22, 0.27, 0.36, 0.8))
	)
	var estilo_precision = StyleBoxFlat.new()
	estilo_precision.bg_color = Color(0.25, 0.8, 1.0)
	estilo_precision.set_corner_radius_all(4)
	barra_res_precision.add_theme_stylebox_override("fill", estilo_precision)
	datos_principales.add_child(barra_res_precision)

	var metricas = HBoxContainer.new()
	metricas.add_theme_constant_override("separation", 10)
	datos_principales.add_child(metricas)
	var tarjeta_precision = _crear_tarjeta_metrica_resultados("PRECISIÓN", "100.00%", Color(0.32, 0.82, 1.0), "ranking-accuracy")
	metricas.add_child(tarjeta_precision["panel"])
	lbl_res_acc = tarjeta_precision["valor"]
	img_res_accuracy_skin = tarjeta_precision["icono"]
	lbl_res_accuracy_titulo = tarjeta_precision["titulo"]
	var tarjeta_combo = _crear_tarjeta_metrica_resultados("COMBO MÁXIMO", "0x", Color(1.0, 0.76, 0.32), "ranking-maxcombo")
	metricas.add_child(tarjeta_combo["panel"])
	lbl_res_combo = tarjeta_combo["valor"]
	img_res_combo_skin = tarjeta_combo["icono"]
	lbl_res_combo_titulo = tarjeta_combo["titulo"]
	var tarjeta_tiempo = _crear_tarjeta_metrica_resultados("TIEMPO JUGADO", "00:00", Color(0.62, 0.82, 1.0))
	metricas.add_child(tarjeta_tiempo["panel"])
	lbl_res_tiempo = tarjeta_tiempo["valor"]

	columna_principal.add_child(HSeparator.new())
	var detalles = VBoxContainer.new()
	detalles.add_theme_constant_override("separation", 8)
	detalles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columna_principal.add_child(detalles)
	var columna_aciertos = VBoxContainer.new()
	columna_aciertos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columna_aciertos.add_theme_constant_override("separation", 8)
	detalles.add_child(columna_aciertos)
	var titulo_aciertos = Label.new()
	titulo_aciertos.text = "RESULTADOS DE GOLPE"
	titulo_aciertos.add_theme_font_size_override("font_size", 14)
	titulo_aciertos.modulate = Color(0.8, 0.88, 1.0)
	columna_aciertos.add_child(titulo_aciertos)

	var grid_aciertos = GridContainer.new()
	grid_aciertos.columns = 3
	grid_aciertos.add_theme_constant_override("h_separation", 8)
	grid_aciertos.add_theme_constant_override("v_separation", 8)
	columna_aciertos.add_child(grid_aciertos)
	var nombres_acierto = ["300", "100", "50", "GEKI", "KATU", "MISS"]
	var colores_acierto = [
		Color(0.35, 0.85, 1.0),
		Color(0.4, 1.0, 0.65),
		Color(1.0, 0.82, 0.35),
		Color(0.35, 0.85, 1.0),
		Color(0.4, 1.0, 0.65),
		Color(1.0, 0.4, 0.42)
	]
	for i in range(nombres_acierto.size()):
		var tarjeta_hit = PanelContainer.new()
		tarjeta_hit.custom_minimum_size = Vector2(112, 68)
		tarjeta_hit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tarjeta_hit.add_theme_stylebox_override(
			"panel",
			crear_estilo_tarjeta(Color(0.085, 0.1, 0.145, 0.96), colores_acierto[i].darkened(0.35))
		)
		grid_aciertos.add_child(tarjeta_hit)
		var datos_hit = VBoxContainer.new()
		datos_hit.alignment = BoxContainer.ALIGNMENT_CENTER
		datos_hit.add_theme_constant_override("separation", 1)
		tarjeta_hit.add_child(datos_hit)
		var fila_hit = HBoxContainer.new()
		fila_hit.alignment = BoxContainer.ALIGNMENT_CENTER
		fila_hit.add_theme_constant_override("separation", 5)
		datos_hit.add_child(fila_hit)
		var icono_hit = TextureRect.new()
		icono_hit.custom_minimum_size = Vector2(38, 24)
		icono_hit.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icono_hit.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icono_hit.visible = false
		fila_hit.add_child(icono_hit)
		img_res_hits.append(icono_hit)
		var nombre_hit = Label.new()
		nombre_hit.text = nombres_acierto[i]
		nombre_hit.add_theme_font_size_override("font_size", 14)
		nombre_hit.modulate = colores_acierto[i]
		fila_hit.add_child(nombre_hit)
		var valor_hit = Label.new()
		valor_hit.text = "0"
		valor_hit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		valor_hit.add_theme_font_size_override("font_size", 24)
		datos_hit.add_child(valor_hit)
		lbl_res_hit_values.append(valor_hit)
		var porcentaje_hit = Label.new()
		porcentaje_hit.text = "0.0%"
		porcentaje_hit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		porcentaje_hit.add_theme_font_size_override("font_size", 11)
		porcentaje_hit.modulate = Color(0.67, 0.73, 0.84)
		datos_hit.add_child(porcentaje_hit)
		lbl_res_hit_percentages.append(porcentaje_hit)

	lbl_res_conteos = Label.new()
	lbl_res_conteos.text = "Golpes contabilizados: 0"
	lbl_res_conteos.add_theme_font_size_override("font_size", 12)
	lbl_res_conteos.modulate = Color(0.67, 0.73, 0.84)
	columna_aciertos.add_child(lbl_res_conteos)

	seccion_ranking_resultados = VBoxContainer.new()
	seccion_ranking_resultados.custom_minimum_size = Vector2(315, 0)
	seccion_ranking_resultados.add_theme_constant_override("separation", 6)
	detalles.add_child(seccion_ranking_resultados)

	seccion_resultados_online = VBoxContainer.new()
	seccion_resultados_online.name = "ResultadosMultijugadorOnline"
	seccion_resultados_online.add_theme_constant_override("separation", 4)
	seccion_ranking_resultados.add_child(seccion_resultados_online)

	var titulo_online := Label.new()
	titulo_online.text = "RESULTADO DE LA SALA"
	titulo_online.add_theme_font_size_override("font_size", 14)
	titulo_online.modulate = Color(0.8, 0.88, 1.0)
	seccion_resultados_online.add_child(titulo_online)

	lbl_resultados_online_estado = Label.new()
	lbl_resultados_online_estado.name = "EstadoResultadosOnline"
	lbl_resultados_online_estado.add_theme_font_size_override("font_size", 12)
	lbl_resultados_online_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	seccion_resultados_online.add_child(lbl_resultados_online_estado)

	lista_resultados_online = VBoxContainer.new()
	lista_resultados_online.name = "ListaResultadosOnline"
	lista_resultados_online.add_theme_constant_override("separation", 3)
	seccion_resultados_online.add_child(lista_resultados_online)

	var lbl_top = Label.new()
	lbl_top.text = "MEJORES PUNTUACIONES"
	lbl_top.add_theme_font_size_override("font_size", 14)
	lbl_top.modulate = Color(0.8, 0.88, 1.0)
	seccion_ranking_resultados.add_child(lbl_top)
	
	var scroll = ScrollContainer.new()
	scroll.name = "ResultadosRankingScroll"
	scroll.custom_minimum_size = Vector2(0, 54)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_habilitar_desplazamiento_tactil(scroll)
	seccion_ranking_resultados.add_child(scroll)
	
	lista_res_ranking = VBoxContainer.new()
	lista_res_ranking.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_res_ranking.add_theme_constant_override("separation", 4)
	scroll.add_child(lista_res_ranking)
	
	var hbox_btn = VBoxContainer.new()
	hbox_btn.add_theme_constant_override("separation", 8)
	columna_lateral.add_child(hbox_btn)
	
	btn_res_reintentar = Button.new()
	btn_res_reintentar.text = "REINTENTAR"
	btn_res_reintentar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_res_reintentar.custom_minimum_size = Vector2(0, 46)
	btn_res_reintentar.pressed.connect(func():
		panel_resultados.visible = false
		_on_jugar_presionado()
	)
	hbox_btn.add_child(btn_res_reintentar)

	btn_res_ranking = Button.new()
	btn_res_ranking.text = "RANKING"
	btn_res_ranking.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_res_ranking.custom_minimum_size = Vector2(0, 46)
	btn_res_ranking.pressed.connect(func(): mostrar_ranking(false))
	hbox_btn.add_child(btn_res_ranking)

	btn_res_volver = Button.new()
	btn_res_volver.text = "VOLVER AL SELECTOR"
	btn_res_volver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_res_volver.custom_minimum_size = Vector2(0, 46)
	btn_res_volver.pressed.connect(func():
		panel_resultados.visible = false
		volver_al_menu()
	)
	hbox_btn.add_child(btn_res_volver)

	lbl_timing_resultados = Label.new()
	lbl_timing_resultados.name = "ResumenTiming"
	lbl_timing_resultados.text = "Sin golpes para analizar"
	lbl_timing_resultados.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_timing_resultados.add_theme_font_size_override("font_size", 12)
	columna_lateral.add_child(lbl_timing_resultados)
	grafico_timing = GraficoTiming.new()
	grafico_timing.name = "GraficoTiming"
	grafico_timing.custom_minimum_size = Vector2(0, 40)
	grafico_timing.tooltip_text = "Arriba: temprano. Abajo: tarde. Escala: ±200 ms."
	columna_lateral.add_child(grafico_timing)
	btn_calibrar_timing = Button.new()
	btn_calibrar_timing.name = "CalibrarOffset"
	btn_calibrar_timing.text = "Calibrar offset"
	btn_calibrar_timing.tooltip_text = "Usa el error medio de los golpes de esta partida. Puede reflejar tu forma de jugar, no solo el retraso del equipo."
	btn_calibrar_timing.disabled = true
	btn_calibrar_timing.pressed.connect(_calibrar_offset_desde_timing)
	columna_lateral.add_child(btn_calibrar_timing)

	acciones_fallo_skin = Control.new()
	acciones_fallo_skin.set_anchors_preset(Control.PRESET_FULL_RECT)
	acciones_fallo_skin.mouse_filter = Control.MOUSE_FILTER_PASS
	acciones_fallo_skin.visible = false
	panel_resultados.add_child(acciones_fallo_skin)

	parche_continue_fallo = ColorRect.new()
	parche_continue_fallo.color = Color(0.10, 0.10, 0.10, 1.0)
	parche_continue_fallo.anchor_left = 0.394
	parche_continue_fallo.anchor_right = 0.607
	parche_continue_fallo.anchor_top = 0.249
	parche_continue_fallo.anchor_bottom = 0.37
	parche_continue_fallo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	acciones_fallo_skin.add_child(parche_continue_fallo)

	btn_fallo_skin_reintentar = Button.new()
	btn_fallo_skin_reintentar.pressed.connect(func():
		panel_resultados.visible = false
		_on_jugar_presionado()
	)
	acciones_fallo_skin.add_child(btn_fallo_skin_reintentar)

	btn_fallo_skin_volver = Button.new()
	btn_fallo_skin_volver.pressed.connect(func():
		panel_resultados.visible = false
		volver_al_menu()
	)
	acciones_fallo_skin.add_child(btn_fallo_skin_volver)
	_aplicar_skin_panel_resultados(false)

func _crear_tarjeta_metrica_resultados(
	titulo: String,
	valor: String,
	color: Color,
	clave_icono: String = ""
) -> Dictionary:
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(150, 70)
	panel.add_theme_stylebox_override(
		"panel",
		crear_estilo_tarjeta(Color(0.085, 0.1, 0.145, 0.96), color.darkened(0.42))
	)
	var contenido = VBoxContainer.new()
	contenido.add_theme_constant_override("separation", 2)
	panel.add_child(contenido)
	var fila_titulo = HBoxContainer.new()
	fila_titulo.add_theme_constant_override("separation", 4)
	contenido.add_child(fila_titulo)
	var icono = TextureRect.new()
	icono.custom_minimum_size = Vector2(90, 24)
	icono.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icono.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icono.visible = not clave_icono.is_empty()
	fila_titulo.add_child(icono)
	var etiqueta = Label.new()
	etiqueta.text = titulo
	etiqueta.add_theme_font_size_override("font_size", 10)
	etiqueta.modulate = Color(0.67, 0.73, 0.84)
	fila_titulo.add_child(etiqueta)
	var lbl_valor = Label.new()
	lbl_valor.text = valor
	lbl_valor.add_theme_font_size_override("font_size", 18)
	lbl_valor.modulate = color
	contenido.add_child(lbl_valor)
	return {"panel": panel, "valor": lbl_valor, "icono": icono, "titulo": etiqueta}

func construir_panel_ranking():
	panel_ranking = Control.new()
	panel_ranking.name = "PantallaRanking"
	panel_ranking.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_ranking.visible = false
	capa_ui.add_child(panel_ranking)
	
	var fondo = ColorRect.new()
	fondo.color = Color(0.0, 0.0, 0.0, 0.80)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_ranking.add_child(fondo)
	
	var centro = CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_ranking.add_child(centro)
	
	var panel = PanelContainer.new()
	panel.name = "PanelRankingPrincipal"
	panel.custom_minimum_size = Vector2(
		minf(1080.0, maxf(340.0, get_viewport_rect().size.x - 32.0)),
		minf(680.0, maxf(320.0, get_viewport_rect().size.y - 40.0))
	)
	panel.add_theme_stylebox_override("panel", crear_estilo_tarjeta(Color(0.07, 0.08, 0.13, 0.96), Color(0.35, 0.78, 1.0, 0.75)))
	centro.add_child(panel)
	
	var margen = MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 24)
	margen.add_theme_constant_override("margin_right", 24)
	margen.add_theme_constant_override("margin_top", 20)
	margen.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margen)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margen.add_child(vbox)
	
	var lbl_titulo_rank = Label.new()
	lbl_titulo_rank.text = "★  Rankings"
	lbl_titulo_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_titulo_rank.add_theme_font_size_override("font_size", 24)
	vbox.add_child(lbl_titulo_rank)

	var vistas_scroll := ScrollContainer.new()
	vistas_scroll.name = "RankingVistasScroll"
	vistas_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vistas_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(vistas_scroll)
	vbox.add_child(vistas_scroll)

	var columnas := BoxContainer.new()
	columnas.name = "ColumnasRanking"
	columnas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columnas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columnas.add_theme_constant_override("separation", 16)
	vistas_scroll.add_child(columnas)

	var columna_local := VBoxContainer.new()
	columna_local.name = "RankingLocal"
	columna_local.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columna_local.add_theme_constant_override("separation", 10)
	columnas.add_child(columna_local)

	var lbl_local := Label.new()
	lbl_local.text = "★  Ranking local"
	lbl_local.add_theme_font_size_override("font_size", 18)
	columna_local.add_child(lbl_local)
	
	lbl_rank_stats = Label.new()
	lbl_rank_stats.text = ""
	lbl_rank_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_rank_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_rank_stats.add_theme_font_size_override("font_size", 14)
	lbl_rank_stats.modulate = Color(0.78, 0.86, 0.96)
	columna_local.add_child(lbl_rank_stats)
	
	var hbox_modo = HBoxContainer.new()
	hbox_modo.add_theme_constant_override("separation", 8)
	columna_local.add_child(hbox_modo)
	
	btn_rank_modo_mapa = Button.new()
	btn_rank_modo_mapa.text = "Mapa seleccionado"
	btn_rank_modo_mapa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rank_modo_mapa.pressed.connect(func():
		rank_ver_todos = false
		_refrescar_panel_ranking()
	)
	hbox_modo.add_child(btn_rank_modo_mapa)
	
	btn_rank_modo_todos = Button.new()
	btn_rank_modo_todos.text = "Todos los mapas"
	btn_rank_modo_todos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rank_modo_todos.pressed.connect(func():
		rank_ver_todos = true
		_refrescar_panel_ranking()
	)
	hbox_modo.add_child(btn_rank_modo_todos)
	
	var scroll = ScrollContainer.new()
	scroll.name = "RankingScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_habilitar_desplazamiento_tactil(scroll)
	columna_local.add_child(scroll)
	
	lista_rank_vbox = VBoxContainer.new()
	lista_rank_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_rank_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(lista_rank_vbox)

	var tarjeta_servidor := PanelContainer.new()
	tarjeta_servidor.name = "PanelRankingGeneralServidor"
	tarjeta_servidor.custom_minimum_size.x = 320.0
	tarjeta_servidor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var estilo_servidor := crear_estilo_tarjeta(
		Color(0.032, 0.048, 0.072, 0.94),
		Color(color_acento_selector.r, color_acento_selector.g, color_acento_selector.b, 0.48)
	)
	estilo_servidor.set_content_margin_all(14)
	tarjeta_servidor.add_theme_stylebox_override("panel", estilo_servidor)
	columnas.add_child(tarjeta_servidor)

	var contenido_servidor := VBoxContainer.new()
	contenido_servidor.add_theme_constant_override("separation", 10)
	tarjeta_servidor.add_child(contenido_servidor)

	var titulo_servidor := Label.new()
	titulo_servidor.text = "Ranking general del servidor"
	titulo_servidor.add_theme_font_size_override("font_size", 19)
	titulo_servidor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titulo_servidor.modulate = color_texto_activo_selector
	contenido_servidor.add_child(titulo_servidor)

	var metrica_servidor := Label.new()
	metrica_servidor.text = "SUMA DE MEJORES SCORES  ·  SIN PP"
	metrica_servidor.add_theme_font_size_override("font_size", 11)
	metrica_servidor.modulate = color_acento_selector.lightened(0.2)
	contenido_servidor.add_child(metrica_servidor)

	var columnas_servidor := HBoxContainer.new()
	columnas_servidor.add_theme_constant_override("separation", 10)
	contenido_servidor.add_child(columnas_servidor)
	var encabezado_usuario := Label.new()
	encabezado_usuario.text = "FOTO  /  JUGADOR"
	encabezado_usuario.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	encabezado_usuario.add_theme_font_size_override("font_size", 10)
	encabezado_usuario.modulate = color_texto_inactivo_selector
	columnas_servidor.add_child(encabezado_usuario)
	var encabezado_score := Label.new()
	encabezado_score.text = "SCORE TOTAL"
	encabezado_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	encabezado_score.add_theme_font_size_override("font_size", 10)
	encabezado_score.modulate = color_texto_inactivo_selector
	columnas_servidor.add_child(encabezado_score)

	lbl_estado_ranking_servidor = Label.new()
	lbl_estado_ranking_servidor.name = "EstadoRankingGeneralServidor"
	lbl_estado_ranking_servidor.text = "El ranking del servidor aparecerá aquí."
	lbl_estado_ranking_servidor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_estado_ranking_servidor.add_theme_font_size_override("font_size", 12)
	lbl_estado_ranking_servidor.modulate = color_texto_inactivo_selector
	contenido_servidor.add_child(lbl_estado_ranking_servidor)

	var scroll_servidor := ScrollContainer.new()
	scroll_servidor.name = "RankingGeneralServidorScroll"
	scroll_servidor.custom_minimum_size.y = 260.0
	scroll_servidor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_servidor.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll_servidor)
	contenido_servidor.add_child(scroll_servidor)

	lista_ranking_servidor = VBoxContainer.new()
	lista_ranking_servidor.name = "ListaRankingGeneralServidor"
	lista_ranking_servidor.custom_minimum_size.y = 260.0
	lista_ranking_servidor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_ranking_servidor.add_theme_constant_override("separation", 8)
	scroll_servidor.add_child(lista_ranking_servidor)
	
	var btn_cerrar_rank = Button.new()
	btn_cerrar_rank.name = "CerrarRanking"
	btn_cerrar_rank.text = "←  Cerrar"
	btn_cerrar_rank.custom_minimum_size = Vector2(0, 40)
	btn_cerrar_rank.pressed.connect(func():
		panel_ranking.visible = false
	)
	vbox.add_child(btn_cerrar_rank)
	panel_ranking.resized.connect(_actualizar_layout_ranking)
	_actualizar_layout_ranking()

func _actualizar_layout_ranking() -> void:
	if panel_ranking == null:
		return
	var ancho := panel_ranking.size.x
	var alto := panel_ranking.size.y
	if ancho <= 0.0:
		ancho = get_viewport_rect().size.x
	if alto <= 0.0:
		alto = get_viewport_rect().size.y
	var panel := panel_ranking.find_child("PanelRankingPrincipal", true, false) as PanelContainer
	if panel != null:
		panel.custom_minimum_size = Vector2(
			minf(1080.0, maxf(320.0, ancho - 32.0)),
			minf(680.0, maxf(280.0, alto - 40.0))
		)
	var columnas := panel_ranking.find_child("ColumnasRanking", true, false) as BoxContainer
	if columnas != null:
		columnas.vertical = ancho < 900.0
		columnas.add_theme_constant_override("separation", 12 if ancho < 900.0 else 16)
	var tarjeta_servidor := panel_ranking.find_child(
		"PanelRankingGeneralServidor",
		true,
		false
	) as PanelContainer
	if tarjeta_servidor != null:
		tarjeta_servidor.custom_minimum_size.x = 0.0 if ancho < 900.0 else 320.0

func construir_panel_perfiles():
	panel_perfiles = Control.new()
	panel_perfiles.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_perfiles.visible = false
	capa_ui.add_child(panel_perfiles)
	
	var fondo = ColorRect.new()
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.color = Color(0.03, 0.04, 0.08, 0.94)
	panel_perfiles.add_child(fondo)
	
	var centro = CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_perfiles.add_child(centro)
	
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	centro.add_child(panel)
	
	var margen = MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 26)
	margen.add_theme_constant_override("margin_right", 26)
	margen.add_theme_constant_override("margin_top", 22)
	margen.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margen)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margen.add_child(vbox)
	
	var titulo = Label.new()
	titulo.text = "Perfiles"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 26)
	vbox.add_child(titulo)

	var fila_cuenta := HBoxContainer.new()
	fila_cuenta.add_theme_constant_override("separation", 10)
	vbox.add_child(fila_cuenta)
	lbl_cuenta_online = Label.new()
	lbl_cuenta_online.text = "Cuenta online: sin iniciar sesión"
	lbl_cuenta_online.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila_cuenta.add_child(lbl_cuenta_online)
	var dialogo_cuenta := AcceptDialog.new()
	dialogo_cuenta.title = "Cuenta online"
	dialogo_cuenta.name = "DialogoCuentaOnline"
	dialogo_cuenta.size = Vector2i(430, 340)
	capa_ui.add_child(dialogo_cuenta)
	var contenido_cuenta := VBoxContainer.new()
	contenido_cuenta.custom_minimum_size.x = 390
	contenido_cuenta.add_theme_constant_override("separation", 12)
	dialogo_cuenta.add_child(contenido_cuenta)
	var titulo_cuenta := Label.new()
	titulo_cuenta.text = "TU CUENTA BEATPULSE"
	titulo_cuenta.add_theme_font_size_override("font_size", 20)
	titulo_cuenta.add_theme_color_override("font_color", Color(0.52, 0.86, 1.0))
	contenido_cuenta.add_child(titulo_cuenta)
	var ayuda_cuenta := Label.new()
	ayuda_cuenta.custom_minimum_size.x = 390
	ayuda_cuenta.text = "La cuenta protege tu identidad en el ranking. Sin recuperación por correo; guarda tu contraseña."
	ayuda_cuenta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contenido_cuenta.add_child(ayuda_cuenta)
	campo_cuenta_nombre = LineEdit.new()
	campo_cuenta_nombre.placeholder_text = "Nombre de usuario"
	campo_cuenta_nombre.max_length = 24
	campo_cuenta_nombre.custom_minimum_size.y = 40
	contenido_cuenta.add_child(campo_cuenta_nombre)
	campo_cuenta_clave = LineEdit.new()
	campo_cuenta_clave.placeholder_text = "Contraseña (mínimo 10 caracteres)"
	campo_cuenta_clave.secret = true
	campo_cuenta_clave.max_length = 128
	campo_cuenta_clave.custom_minimum_size.y = 40
	contenido_cuenta.add_child(campo_cuenta_clave)
	campo_cuenta_recordar = CheckBox.new()
	campo_cuenta_recordar.name = "RecordarSesion"
	campo_cuenta_recordar.text = "Mantener sesión iniciada"
	campo_cuenta_recordar.disabled = OS.get_name() != "Linux"
	campo_cuenta_recordar.button_pressed = red.cuenta_recordada
	campo_cuenta_recordar.tooltip_text = "En Linux guarda un token en el equipo, accesible solo para tu usuario. No guarda la contraseña."
	contenido_cuenta.add_child(campo_cuenta_recordar)
	var botones_cuenta := HBoxContainer.new()
	botones_cuenta.add_theme_constant_override("separation", 8)
	contenido_cuenta.add_child(botones_cuenta)
	for accion in [
		{"texto": "Iniciar sesión", "registrar": false},
		{"texto": "Crear cuenta", "registrar": true}
	]:
		var boton := Button.new()
		boton.text = accion["texto"]
		boton.name = "CrearCuenta" if accion["registrar"] else "IniciarSesionCuenta"
		boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		boton.custom_minimum_size.y = 40
		boton.pressed.connect(func():
			if red.iniciar_sesion_cuenta(campo_cuenta_nombre.text, campo_cuenta_clave.text, accion["registrar"], campo_cuenta_recordar.button_pressed):
				campo_cuenta_clave.clear()
		)
		botones_cuenta.add_child(boton)
	var boton_salir_cuenta := Button.new()
	boton_salir_cuenta.name = "CerrarSesionCuenta"
	boton_salir_cuenta.text = "Cerrar sesión"
	boton_salir_cuenta.custom_minimum_size.y = 40
	boton_salir_cuenta.pressed.connect(red.cerrar_sesion_cuenta)
	contenido_cuenta.add_child(boton_salir_cuenta)
	lbl_estado_cuenta = Label.new()
	lbl_estado_cuenta.custom_minimum_size.x = 390
	lbl_estado_cuenta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contenido_cuenta.add_child(lbl_estado_cuenta)
	dialogo_cuenta.visibility_changed.connect(func():
		if not dialogo_cuenta.visible:
			campo_cuenta_clave.clear()
	)
	var boton_cuenta := Button.new()
	boton_cuenta.name = "AbrirCuentaOnline"
	boton_cuenta.text = "Cuenta online"
	boton_cuenta.custom_minimum_size.y = 40
	boton_cuenta.pressed.connect(func(): dialogo_cuenta.popup_centered())
	fila_cuenta.add_child(boton_cuenta)
	
	var scroll = ScrollContainer.new()
	scroll.name = "PerfilesScroll"
	scroll.custom_minimum_size = Vector2(0, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll)
	vbox.add_child(scroll)
	
	lista_perfiles_vbox = VBoxContainer.new()
	lista_perfiles_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_perfiles_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(lista_perfiles_vbox)
	
	vbox.add_child(HSeparator.new())
	
	var fila_nuevo = HBoxContainer.new()
	fila_nuevo.add_theme_constant_override("separation", 8)
	vbox.add_child(fila_nuevo)
	
	var campo_nombre = LineEdit.new()
	campo_nombre.placeholder_text = "Nombre del nuevo perfil"
	campo_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campo_nombre.max_length = 20
	fila_nuevo.add_child(campo_nombre)
	
	var btn_crear = Button.new()
	btn_crear.text = "Crear perfil"
	btn_crear.custom_minimum_size = Vector2(140, 40)
	btn_crear.pressed.connect(func():
		var n = campo_nombre.text.strip_edges()
		if n == "":
			return
		if perfil_manager.crear_perfil(n) != "":
			campo_nombre.text = ""
	)
	fila_nuevo.add_child(btn_crear)
	
	var btn_cerrar = Button.new()
	btn_cerrar.text = "←  Cerrar"
	btn_cerrar.custom_minimum_size = Vector2(0, 40)
	btn_cerrar.pressed.connect(func():
		panel_perfiles.visible = false
		if _perfiles_desde_multijugador:
			_perfiles_desde_multijugador = false
			mostrar_multijugador()
	)
	vbox.add_child(btn_cerrar)
	
	_refrescar_panel_perfiles()

func _on_cuenta_cambiada(nombre: String, mensaje: String) -> void:
	if lbl_cuenta_online != null:
		lbl_cuenta_online.text = "Cuenta online: %s" % nombre if not nombre.is_empty() else "Cuenta online: sin iniciar sesión"
	if lbl_estado_cuenta != null:
		lbl_estado_cuenta.text = mensaje
	if not nombre.is_empty() and campo_cuenta_nombre != null:
		campo_cuenta_nombre.text = nombre
	if red.cuenta_recordada and campo_cuenta_recordar != null:
		campo_cuenta_recordar.button_pressed = true

func _refrescar_panel_perfiles():
	if lista_perfiles_vbox == null or perfil_manager == null:
		return
	for hijo in lista_perfiles_vbox.get_children():
		hijo.queue_free()
	
	for p in perfil_manager.perfiles:
		lista_perfiles_vbox.add_child(_fila_perfil(p))

func _fila_perfil(p: Dictionary) -> Control:
	var activo = (p.get("id", "") == perfil_manager.id_activo)
	
	var fila = PanelContainer.new()
	var estilo = StyleBoxFlat.new()
	estilo.bg_color = Color(0.10, 0.16, 0.26, 0.95) if activo else Color(0.07, 0.09, 0.14, 0.85)
	estilo.border_color = Color(0.35, 0.75, 1.0) if activo else Color(0.18, 0.22, 0.30)
	estilo.set_border_width_all(2 if activo else 1)
	estilo.set_corner_radius_all(8)
	estilo.set_content_margin_all(8)
	fila.add_theme_stylebox_override("panel", estilo)
	
	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	fila.add_child(hbox)
	
	var avatar = TextureRect.new()
	avatar.custom_minimum_size = Vector2(52, 52)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.texture = perfil_manager.textura_foto(p)
	hbox.add_child(avatar)
	
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	hbox.add_child(col)
	
	var lbl_nombre = Label.new()
	lbl_nombre.text = p.get("nombre", "?") + ("   ✔" if activo else "")
	lbl_nombre.add_theme_font_size_override("font_size", 17)
	col.add_child(lbl_nombre)
	
	var est = p.get("estadisticas", {})
	var lbl_stats = Label.new()
	lbl_stats.text = "%d partidas · %s pts · combo %d" % [
		int(est.get("partidas_jugadas", 0)),
		RankingMgr.formatear_score(int(est.get("score_total", 0))),
		int(est.get("mejor_combo_global", 0))
	]
	lbl_stats.add_theme_font_size_override("font_size", 12)
	lbl_stats.modulate = Color(0.65, 0.75, 0.9)
	col.add_child(lbl_stats)
	
	var btn_activar = Button.new()
	btn_activar.text = "Activo" if activo else "Usar"
	btn_activar.disabled = activo
	btn_activar.custom_minimum_size = Vector2(80, 34)
	btn_activar.pressed.connect(func():
		perfil_manager.activar(p.get("id", ""))
	)
	hbox.add_child(btn_activar)
	
	var btn_foto = Button.new()
	btn_foto.text = "Foto"
	btn_foto.custom_minimum_size = Vector2(70, 34)
	btn_foto.pressed.connect(func():
		_perfil_para_foto = p.get("id", "")
		if cursor_osu != null:
			cursor_osu.establecer_pausado(true)
		if OS.has_feature("android"):
			_preparar_selector_archivos_android("image", false)
		else:
			_abrir_dialogo_foto()
	)
	hbox.add_child(btn_foto)
	
	var btn_renombrar = Button.new()
	btn_renombrar.text = "✎"
	btn_renombrar.custom_minimum_size = Vector2(38, 34)
	btn_renombrar.pressed.connect(func():
		_abrir_renombrar(p.get("id", ""), p.get("nombre", ""))
	)
	hbox.add_child(btn_renombrar)
	
	var btn_borrar = Button.new()
	btn_borrar.text = "🗑"
	btn_borrar.custom_minimum_size = Vector2(38, 34)
	btn_borrar.disabled = perfil_manager.perfiles.size() <= 1
	btn_borrar.pressed.connect(func():
		perfil_manager.eliminar_perfil(p.get("id", ""))
	)
	hbox.add_child(btn_borrar)
	
	return fila

func _abrir_renombrar(id: String, nombre_actual: String):
	var dlg = AcceptDialog.new()
	dlg.title = "Renombrar perfil"
	dlg.ok_button_text = "Guardar"
	dlg.size = Vector2i(360, 140)
	capa_ui.add_child(dlg)
	
	var campo = LineEdit.new()
	campo.text = nombre_actual
	campo.max_length = 20
	campo.custom_minimum_size = Vector2(300, 36)
	dlg.add_child(campo)
	
	dlg.confirmed.connect(func():
		perfil_manager.renombrar(id, campo.text)
	)
	dlg.canceled.connect(func():
		dlg.queue_free()
	)
	dlg.visibility_changed.connect(func():
		if not dlg.visible:
			dlg.queue_free()
	)
	dlg.popup_centered()

func _abrir_dialogo_foto():
	if dialogo_foto == null:
		return
	# En escritorio el diálogo nativo del sistema siempre puede navegar por
	# todo el disco; el FileDialog propio se quedaba encerrado en user://.
	if not es_movil():
		dialogo_foto.access = FileDialog.ACCESS_FILESYSTEM
		dialogo_foto.current_dir = _carpeta_imagenes_inicial()
	else:
		dialogo_foto.access = FileDialog.ACCESS_USERDATA
		dialogo_foto.current_dir = "user://"
	dialogo_foto.popup_centered()

func _carpeta_imagenes_inicial() -> String:
	var candidatas := [
		OS.get_system_dir(OS.SYSTEM_DIR_PICTURES),
		OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS),
		OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS),
		OS.get_environment("HOME"),
	]
	for c in candidatas:
		if c != "" and DirAccess.dir_exists_absolute(c):
			return c
	return ""

func _on_foto_seleccionada(ruta: String):
	if _perfil_para_foto == "":
		return
	var ok: bool = perfil_manager.establecer_foto(_perfil_para_foto, ruta)
	_perfil_para_foto = ""
	if not ok:
		_avisar("No se pudo cargar la imagen.\nFormatos válidos: PNG, JPG, WEBP, BMP.")
		return
	_refrescar_panel_perfiles()
	_on_perfil_cambiado(perfil_manager.id_activo)

func _avisar(texto: String):
	var dlg = AcceptDialog.new()
	dlg.title = "Beatpulse"
	dlg.dialog_text = texto
	dlg.ok_button_text = "Entendido"
	capa_ui.add_child(dlg)
	dlg.popup_centered()
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)

func _textura_avatar_activo() -> Texture2D:
	if perfil_manager == null:
		return null
	return perfil_manager.textura_foto(perfil_manager.perfil_activo())

func _on_perfil_cambiado(_id: String):
	if lbl_perfil_menu != null:
		lbl_perfil_menu.text = "Perfil: %s" % perfil_manager.nombre_activo()
	if avatar_perfil_menu != null:
		avatar_perfil_menu.texture = _textura_avatar_activo()
	if avatar_perfil_selector != null:
		avatar_perfil_selector.texture = _textura_avatar_activo()
	if lbl_perfil_selector != null:
		lbl_perfil_selector.text = perfil_manager.nombre_activo()
	if lbl_mj_perfil != null:
		lbl_mj_perfil.text = perfil_manager.nombre_activo()
	if red != null and red.activo():
		red.nombre_local = perfil_manager.nombre_activo()
		red.foto_local = perfil_manager.foto_activa_base64()
		red.enviar_nombre()
	if red != null:
		red.configurar_perfil_online(
			perfil_manager.id_activo,
			perfil_manager.nombre_activo(),
			perfil_manager.foto_activa_base64()
		)
	_refrescar_panel_perfiles()

func mostrar_perfiles():
	_juego_esperando_video = false
	if panel_perfiles == null:
		return
	_refrescar_panel_perfiles()
	panel_perfiles.visible = true

func construir_panel_multijugador():
	panel_multijugador = Control.new()
	panel_multijugador.name = "PanelMultijugador"
	panel_multijugador.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_multijugador.visible = false
	capa_ui.add_child(panel_multijugador)
	
	var fondo = ColorRect.new()
	fondo.name = "FondoMultijugador"
	fondo.color = Color(0.005, 0.012, 0.026, 0.88)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_multijugador.add_child(fondo)

	fondo_multijugador_skin = TextureRect.new()
	fondo_multijugador_skin.name = "FondoMultijugadorSkin"
	fondo_multijugador_skin.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo_multijugador_skin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fondo_multijugador_skin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fondo_multijugador_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fondo_multijugador_skin.visible = false
	panel_multijugador.add_child(fondo_multijugador_skin)

	var velo := ColorRect.new()
	velo.name = "VeloMultijugador"
	velo.color = Color(0.005, 0.012, 0.026, 0.5)
	velo.set_anchors_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_multijugador.add_child(velo)
	
	var centro = CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_multijugador.add_child(centro)
	
	var panel = PanelContainer.new()
	panel.name = "PanelPrincipalMultijugador"
	var alto_disponible := maxf(300.0, get_viewport_rect().size.y - 40.0)
	panel.custom_minimum_size = Vector2(
		minf(1120.0, maxf(340.0, get_viewport_rect().size.x - 32.0)),
		minf(680.0, alto_disponible)
	)
	centro.add_child(panel)
	
	var margen = MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 22)
	margen.add_theme_constant_override("margin_right", 22)
	margen.add_theme_constant_override("margin_top", 18)
	margen.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margen)

	var scroll_diseno := ScrollContainer.new()
	scroll_diseno.name = "DisenoMultijugadorScroll"
	scroll_diseno.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_diseno.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_diseno.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll_diseno)
	margen.add_child(scroll_diseno)
	
	var columnas := BoxContainer.new()
	columnas.name = "ColumnasMultijugador"
	columnas.vertical = get_viewport_rect().size.x < 980.0
	columnas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columnas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columnas.add_theme_constant_override("separation", 14)
	scroll_diseno.add_child(columnas)

	var contenido = ScrollContainer.new()
	contenido.name = "ContenidoSalaMJ"
	contenido.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contenido.custom_minimum_size.x = 0.0 if columnas.vertical else 560.0
	contenido.custom_minimum_size = Vector2(
		0.0 if columnas.vertical else 560.0,
		maxf(240.0, alto_disponible - 76.0)
	)
	contenido.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(contenido)
	columnas.add_child(contenido)

	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	contenido.add_child(vbox)
	
	var titulo = Label.new()
	titulo.name = "TituloMultijugador"
	titulo.text = "SALA MULTIJUGADOR"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	titulo.add_theme_font_size_override("font_size", 27)
	titulo.modulate = color_texto_activo_selector
	vbox.add_child(titulo)

	var subtitulo = Label.new()
	subtitulo.name = "SubtituloMultijugador"
	subtitulo.text = "Juega con amigos por LAN o por Internet"
	subtitulo.add_theme_font_size_override("font_size", 13)
	subtitulo.modulate = color_texto_inactivo_selector
	vbox.add_child(subtitulo)
	
	# --- Perfil ---
	var lbl_perfil = Label.new()
	lbl_perfil.name = "EtiquetaMJPerfil"
	lbl_perfil.text = "PERFIL ACTIVO"
	lbl_perfil.add_theme_font_size_override("font_size", 11)
	lbl_perfil.modulate = color_acento_selector.lightened(0.18)
	vbox.add_child(lbl_perfil)

	var tarjeta_perfil = PanelContainer.new()
	tarjeta_perfil.name = "TarjetaPerfilMJ"
	vbox.add_child(tarjeta_perfil)
	
	var fila_perfil = HBoxContainer.new()
	fila_perfil.add_theme_constant_override("separation", 10)
	tarjeta_perfil.add_child(fila_perfil)
	
	var avatar_mj = TextureRect.new()
	avatar_mj.custom_minimum_size = Vector2(48, 48)
	avatar_mj.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_mj.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar_mj.texture = _textura_avatar_activo()
	fila_perfil.add_child(avatar_mj)
	
	lbl_mj_perfil = Label.new()
	lbl_mj_perfil.name = "NombrePerfilMJ"
	lbl_mj_perfil.text = perfil_manager.nombre_activo()
	lbl_mj_perfil.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_mj_perfil.add_theme_font_size_override("font_size", 16)
	fila_perfil.add_child(lbl_mj_perfil)
	
	var btn_perfil_mj = Button.new()
	btn_perfil_mj.name = "BtnCambiarPerfilMJ"
	btn_perfil_mj.text = "Cambiar perfil"
	btn_perfil_mj.custom_minimum_size = Vector2(128, 40)
	btn_perfil_mj.pressed.connect(func():
		_perfiles_desde_multijugador = true
		panel_multijugador.visible = false
		mostrar_perfiles()
	)
	fila_perfil.add_child(btn_perfil_mj)
	
	vbox.add_child(HSeparator.new())
	
	# --- Mapa de la sala ---
	var lbl_lan = Label.new()
	lbl_lan.name = "EtiquetaMJMapa"
	lbl_lan.text = "MAPA DE LA SALA"
	lbl_lan.add_theme_font_size_override("font_size", 11)
	lbl_lan.modulate = color_acento_selector.lightened(0.18)
	vbox.add_child(lbl_lan)

	var tarjeta_mapa = PanelContainer.new()
	tarjeta_mapa.name = "TarjetaMapaMJ"
	vbox.add_child(tarjeta_mapa)

	var fila_mapa = HBoxContainer.new()
	fila_mapa.add_theme_constant_override("separation", 10)
	tarjeta_mapa.add_child(fila_mapa)

	lbl_mj_mapa = Label.new()
	lbl_mj_mapa.name = "MapaSeleccionadoMJ"
	lbl_mj_mapa.text = "Ningún mapa seleccionado. Elige uno para iniciar."
	lbl_mj_mapa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_mj_mapa.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fila_mapa.add_child(lbl_mj_mapa)

	var btn_mj_elegir_mapa = Button.new()
	btn_mj_elegir_mapa.name = "BtnElegirMapaMJ"
	btn_mj_elegir_mapa.text = "Elegir mapa"
	btn_mj_elegir_mapa.custom_minimum_size = Vector2(128, 40)
	btn_mj_elegir_mapa.pressed.connect(_abrir_selector_mapa_mj)
	fila_mapa.add_child(btn_mj_elegir_mapa)
	
	var lbl_conexion = Label.new()
	lbl_conexion.name = "EtiquetaMJConexion"
	lbl_conexion.text = "CONEXIÓN"
	lbl_conexion.add_theme_font_size_override("font_size", 11)
	lbl_conexion.modulate = color_acento_selector.lightened(0.18)
	vbox.add_child(lbl_conexion)

	var tarjeta_conexion = PanelContainer.new()
	tarjeta_conexion.name = "TarjetaConexionMJ"
	vbox.add_child(tarjeta_conexion)

	var contenido_conexion = VBoxContainer.new()
	contenido_conexion.add_theme_constant_override("separation", 9)
	tarjeta_conexion.add_child(contenido_conexion)

	var fila_direccion = HBoxContainer.new()
	fila_direccion.add_theme_constant_override("separation", 10)
	contenido_conexion.add_child(fila_direccion)

	var insignia_wss = Label.new()
	insignia_wss.text = "WSS"
	insignia_wss.custom_minimum_size = Vector2(48, 36)
	insignia_wss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	insignia_wss.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	insignia_wss.add_theme_font_size_override("font_size", 12)
	fila_direccion.add_child(insignia_wss)

	var detalle_direccion = VBoxContainer.new()
	detalle_direccion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detalle_direccion.alignment = BoxContainer.ALIGNMENT_CENTER
	fila_direccion.add_child(detalle_direccion)

	var ayuda_direccion = Label.new()
	ayuda_direccion.text = "Dirección del relay público"
	ayuda_direccion.add_theme_font_size_override("font_size", 11)
	ayuda_direccion.modulate = color_texto_inactivo_selector
	detalle_direccion.add_child(ayuda_direccion)

	lbl_mj_direccion = Label.new()
	lbl_mj_direccion.name = "DireccionPublicaMJ"
	lbl_mj_direccion.text = "El navegador de salas conecta a todos automáticamente."
	lbl_mj_direccion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_mj_direccion.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_mj_direccion.add_theme_font_size_override("font_size", 15)
	detalle_direccion.add_child(lbl_mj_direccion)

	var btn_copiar_direccion = Button.new()
	btn_copiar_direccion.name = "BtnCopiarDireccionMJ"
	btn_copiar_direccion.text = "Copiar"
	btn_copiar_direccion.custom_minimum_size = Vector2(86, 38)
	btn_copiar_direccion.visible = false
	fila_direccion.add_child(btn_copiar_direccion)

	var lbl_mj_ayuda = Label.new()
	lbl_mj_ayuda.name = "AyudaConexionMJ"
	lbl_mj_ayuda.text = "En LAN, usa la dirección que comparta el anfitrión. La IP privada del equipo no se muestra en este menú."
	lbl_mj_ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_mj_ayuda.add_theme_font_size_override("font_size", 12)
	lbl_mj_ayuda.modulate = color_texto_inactivo_selector
	contenido_conexion.add_child(lbl_mj_ayuda)
	
	var fila_lan = HBoxContainer.new()
	fila_lan.add_theme_constant_override("separation", 10)
	
	btn_mj_host = Button.new()
	btn_mj_host.name = "BtnCrearSalaMJ"
	btn_mj_host.text = "Crear sala LAN"
	btn_mj_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_mj_host.custom_minimum_size = Vector2(0, 44)
	btn_mj_host.pressed.connect(_on_mj_host_lan)
	contenido_conexion.add_child(btn_mj_host)

	contenido_conexion.add_child(fila_lan)
	
	campo_mj_ip = LineEdit.new()
	campo_mj_ip.name = "DireccionServidorMJ"
	campo_mj_ip.placeholder_text = "Host:puerto o wss://..."
	campo_mj_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campo_mj_ip.custom_minimum_size = Vector2(0, 42)
	fila_lan.add_child(campo_mj_ip)
	
	btn_mj_unir = Button.new()
	btn_mj_unir.name = "BtnUnirseSalaMJ"
	btn_mj_unir.text = "Unirse"
	btn_mj_unir.custom_minimum_size = Vector2(112, 42)
	btn_mj_unir.pressed.connect(_on_mj_unir)
	fila_lan.add_child(btn_mj_unir)
	
	lbl_mj_estado = Label.new()
	lbl_mj_estado.name = "EstadoMultijugador"
	lbl_mj_estado.text = "Sin conexión"
	lbl_mj_estado.add_theme_font_size_override("font_size", 13)
	lbl_mj_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	contenido_conexion.add_child(lbl_mj_estado)

	var lbl_titulo_jugadores = Label.new()
	lbl_titulo_jugadores.name = "EtiquetaMJJugadores"
	lbl_titulo_jugadores.text = "JUGADORES EN LA SALA"
	lbl_titulo_jugadores.add_theme_font_size_override("font_size", 11)
	lbl_titulo_jugadores.modulate = color_acento_selector.lightened(0.18)
	vbox.add_child(lbl_titulo_jugadores)

	var tarjeta_jugadores = PanelContainer.new()
	tarjeta_jugadores.name = "TarjetaJugadoresMJ"
	vbox.add_child(tarjeta_jugadores)

	var contenido_jugadores = VBoxContainer.new()
	tarjeta_jugadores.add_child(contenido_jugadores)
	
	var scroll = ScrollContainer.new()
	scroll.name = "ListaJugadoresScrollMJ"
	scroll.custom_minimum_size = Vector2(0, 112)
	_habilitar_desplazamiento_tactil(scroll)
	contenido_jugadores.add_child(scroll)
	
	lista_mj_jugadores = VBoxContainer.new()
	lista_mj_jugadores.name = "ListaJugadoresMJ"
	lista_mj_jugadores.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_mj_jugadores.add_theme_constant_override("separation", 4)
	scroll.add_child(lista_mj_jugadores)

	var titulo_chat := Label.new()
	titulo_chat.name = "EtiquetaMJChat"
	titulo_chat.text = "CHAT DE LA SALA"
	titulo_chat.add_theme_font_size_override("font_size", 11)
	vbox.add_child(titulo_chat)
	historial_chat_mj = TextEdit.new()
	historial_chat_mj.name = "HistorialChatMJ"
	historial_chat_mj.editable = false
	historial_chat_mj.custom_minimum_size.y = 110
	historial_chat_mj.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	vbox.add_child(historial_chat_mj)
	var fila_chat := HBoxContainer.new()
	vbox.add_child(fila_chat)
	campo_chat_mj = LineEdit.new()
	campo_chat_mj.placeholder_text = "Escribe un mensaje para la sala"
	campo_chat_mj.max_length = NetMgr.MAX_CHAT_CARACTERES
	campo_chat_mj.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campo_chat_mj.text_submitted.connect(func(_texto: String): _enviar_chat_mj())
	fila_chat.add_child(campo_chat_mj)
	btn_enviar_chat_mj = Button.new()
	btn_enviar_chat_mj.text = "Enviar"
	btn_enviar_chat_mj.pressed.connect(_enviar_chat_mj)
	fila_chat.add_child(btn_enviar_chat_mj)
	lbl_error_chat_mj = Label.new()
	lbl_error_chat_mj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl_error_chat_mj)
	
	var hbox_btn = HBoxContainer.new()
	hbox_btn.add_theme_constant_override("separation", 10)
	vbox.add_child(hbox_btn)
	
	btn_mj_iniciar = Button.new()
	btn_mj_iniciar.name = "BtnIniciarPartidaMJ"
	btn_mj_iniciar.text = "▶  Iniciar partida"
	btn_mj_iniciar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_mj_iniciar.custom_minimum_size = Vector2(0, 44)
	btn_mj_iniciar.pressed.connect(_on_mj_iniciar)
	hbox_btn.add_child(btn_mj_iniciar)
	
	btn_mj_salir = Button.new()
	btn_mj_salir.name = "BtnSalirSalaMJ"
	btn_mj_salir.text = "Salir de la sala"
	btn_mj_salir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_mj_salir.custom_minimum_size = Vector2(0, 44)
	btn_mj_salir.pressed.connect(func():
		if red != null:
			red.desconectar()
		_refrescar_panel_multijugador()
	)
	hbox_btn.add_child(btn_mj_salir)

	var panel_publicas := PanelContainer.new()
	panel_publicas.name = "PanelSalasPublicasMJ"
	panel_publicas.custom_minimum_size.x = 0.0 if columnas.vertical else 340.0
	panel_publicas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columnas.add_child(panel_publicas)

	var contenido_publicas := VBoxContainer.new()
	contenido_publicas.add_theme_constant_override("separation", 10)
	panel_publicas.add_child(contenido_publicas)

	var titulo_publicas := Label.new()
	titulo_publicas.text = "SALAS PÚBLICAS"
	titulo_publicas.add_theme_font_size_override("font_size", 21)
	titulo_publicas.modulate = color_texto_activo_selector
	contenido_publicas.add_child(titulo_publicas)

	var ayuda_publicas := Label.new()
	ayuda_publicas.text = "Únete a una partida abierta o crea tu propia sala pública."
	ayuda_publicas.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda_publicas.add_theme_font_size_override("font_size", 12)
	ayuda_publicas.modulate = color_texto_inactivo_selector
	contenido_publicas.add_child(ayuda_publicas)

	campo_mj_nombre_sala = LineEdit.new()
	campo_mj_nombre_sala.name = "NombreSalaPublicaMJ"
	campo_mj_nombre_sala.placeholder_text = "Nombre de la sala"
	campo_mj_nombre_sala.max_length = 48
	campo_mj_nombre_sala.custom_minimum_size.y = 42
	campo_mj_nombre_sala.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contenido_publicas.add_child(campo_mj_nombre_sala)

	var fila_publicas := HBoxContainer.new()
	fila_publicas.add_theme_constant_override("separation", 8)
	contenido_publicas.add_child(fila_publicas)

	var btn_crear_publica := Button.new()
	btn_crear_publica.name = "BtnCrearSalaPublicaMJ"
	btn_crear_publica.text = "＋  Crear sala pública"
	btn_crear_publica.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_crear_publica.custom_minimum_size.y = 42
	btn_crear_publica.pressed.connect(_on_mj_host)
	fila_publicas.add_child(btn_crear_publica)

	var btn_actualizar_publicas := Button.new()
	btn_actualizar_publicas.name = "BtnActualizarSalasPublicasMJ"
	btn_actualizar_publicas.text = "↻"
	btn_actualizar_publicas.tooltip_text = "Actualizar salas"
	btn_actualizar_publicas.custom_minimum_size = Vector2(42, 42)
	btn_actualizar_publicas.pressed.connect(func():
		red.solicitar_salones_publicos()
		_actualizar_lista_salones_publicas(red.salas_publicas)
	)
	fila_publicas.add_child(btn_actualizar_publicas)

	lbl_mj_salones_estado = Label.new()
	lbl_mj_salones_estado.name = "EstadoSalasPublicasMJ"
	lbl_mj_salones_estado.add_theme_font_size_override("font_size", 12)
	lbl_mj_salones_estado.modulate = color_texto_inactivo_selector
	contenido_publicas.add_child(lbl_mj_salones_estado)

	var scroll_publicas := ScrollContainer.new()
	scroll_publicas.name = "SalasPublicasScrollMJ"
	scroll_publicas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_publicas.custom_minimum_size.y = 260
	scroll_publicas.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll_publicas)
	contenido_publicas.add_child(scroll_publicas)

	lista_mj_salones_publicas = VBoxContainer.new()
	lista_mj_salones_publicas.name = "ListaSalasPublicasMJ"
	lista_mj_salones_publicas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_mj_salones_publicas.add_theme_constant_override("separation", 8)
	scroll_publicas.add_child(lista_mj_salones_publicas)

	var tarjeta_usuarios := PanelContainer.new()
	tarjeta_usuarios.name = "TarjetaUsuariosOnlineMJ"
	tarjeta_usuarios.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contenido_publicas.add_child(tarjeta_usuarios)

	var contenido_usuarios := VBoxContainer.new()
	contenido_usuarios.add_theme_constant_override("separation", 8)
	tarjeta_usuarios.add_child(contenido_usuarios)

	var titulo_usuarios := Label.new()
	titulo_usuarios.text = "USUARIOS ONLINE"
	titulo_usuarios.add_theme_font_size_override("font_size", 15)
	titulo_usuarios.modulate = color_texto_activo_selector
	contenido_usuarios.add_child(titulo_usuarios)

	lbl_estado_usuarios_online_mj = Label.new()
	lbl_estado_usuarios_online_mj.name = "EstadoUsuariosOnlineMJ"
	lbl_estado_usuarios_online_mj.text = "La presencia de usuarios aparecerá aquí."
	lbl_estado_usuarios_online_mj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_estado_usuarios_online_mj.add_theme_font_size_override("font_size", 12)
	lbl_estado_usuarios_online_mj.modulate = color_texto_inactivo_selector
	contenido_usuarios.add_child(lbl_estado_usuarios_online_mj)

	var scroll_usuarios := ScrollContainer.new()
	scroll_usuarios.name = "UsuariosOnlineScrollMJ"
	scroll_usuarios.custom_minimum_size.y = 170
	scroll_usuarios.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_usuarios.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_habilitar_desplazamiento_tactil(scroll_usuarios)
	contenido_usuarios.add_child(scroll_usuarios)

	lista_usuarios_online_mj = VBoxContainer.new()
	lista_usuarios_online_mj.name = "ListaUsuariosOnlineMJ"
	lista_usuarios_online_mj.custom_minimum_size.y = 170
	lista_usuarios_online_mj.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_usuarios_online_mj.add_theme_constant_override("separation", 8)
	scroll_usuarios.add_child(lista_usuarios_online_mj)
	
	var btn_cerrar_mj = Button.new()
	btn_cerrar_mj.name = "BtnVolverMenuMJ"
	btn_cerrar_mj.text = "Volver al menú principal"
	btn_cerrar_mj.custom_minimum_size = Vector2(0, 40)
	btn_cerrar_mj.pressed.connect(mostrar_menu_principal)
	vbox.add_child(btn_cerrar_mj)

	_aplicar_skin_multijugador()
	panel_multijugador.resized.connect(_actualizar_layout_multijugador)
	_actualizar_layout_multijugador()

func _aplicar_skin_multijugador():
	if panel_multijugador == null:
		return

	var color_borde := Color(
		color_acento_selector.r,
		color_acento_selector.g,
		color_acento_selector.b,
		0.72
	)
	var panel_principal := panel_multijugador.find_child(
		"PanelPrincipalMultijugador",
		true,
		false
	) as PanelContainer
	if panel_principal != null:
		var estilo_principal := crear_estilo_tarjeta(Color(0.018, 0.03, 0.052, 0.98), color_borde)
		estilo_principal.set_border_width_all(1)
		estilo_principal.set_corner_radius_all(16)
		estilo_principal.set_content_margin_all(0)
		estilo_principal.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
		estilo_principal.shadow_size = 18
		panel_principal.add_theme_stylebox_override("panel", estilo_principal)

	for nombre in [
		"TarjetaPerfilMJ",
		"TarjetaMapaMJ",
		"TarjetaConexionMJ",
		"TarjetaJugadoresMJ",
		"TarjetaUsuariosOnlineMJ"
	]:
		var tarjeta := panel_multijugador.find_child(nombre, true, false) as PanelContainer
		if tarjeta == null:
			continue
		var estilo := crear_estilo_tarjeta(Color(0.032, 0.048, 0.072, 0.94), color_borde)
		estilo.set_border_width_all(1)
		estilo.set_corner_radius_all(11)
		estilo.set_content_margin_all(12)
		estilo.border_color.a = 0.46
		tarjeta.add_theme_stylebox_override("panel", estilo)

	for nodo in panel_multijugador.find_children("*", "Label", true, false):
		var etiqueta := nodo as Label
		if etiqueta.name.begins_with("EtiquetaMJ"):
			etiqueta.modulate = color_acento_selector.lightened(0.18)
	if lbl_mj_direccion != null:
		lbl_mj_direccion.modulate = color_texto_activo_selector

	_aplicar_estilo_botones_skin(panel_multijugador)
	var color_primario := color_acento_selector
	if color_primario.get_luminance() > 0.5:
		color_primario = color_primario.darkened(0.55)
	for boton in [btn_mj_host, btn_mj_iniciar]:
		if boton != null:
			_estilizar_boton_menu(boton, color_primario, 15)
			boton.alignment = HORIZONTAL_ALIGNMENT_CENTER

	var estilo_campo := StyleBoxFlat.new()
	estilo_campo.bg_color = Color(0.018, 0.03, 0.05, 0.96)
	estilo_campo.border_color = color_borde
	estilo_campo.set_border_width_all(1)
	estilo_campo.set_corner_radius_all(9)
	estilo_campo.set_content_margin_all(10)
	var estilo_campo_foco: StyleBoxFlat = estilo_campo.duplicate()
	estilo_campo_foco.set_border_width_all(2)
	if campo_mj_ip != null:
		campo_mj_ip.add_theme_stylebox_override("normal", estilo_campo)
		campo_mj_ip.add_theme_stylebox_override("focus", estilo_campo_foco)
		campo_mj_ip.add_theme_color_override("font_color", color_texto_activo_selector)
		campo_mj_ip.add_theme_color_override("font_placeholder_color", color_texto_inactivo_selector)
	if campo_mj_nombre_sala != null:
		campo_mj_nombre_sala.add_theme_stylebox_override("normal", estilo_campo)
		campo_mj_nombre_sala.add_theme_stylebox_override("focus", estilo_campo_foco)
		campo_mj_nombre_sala.add_theme_color_override("font_color", color_texto_activo_selector)
		campo_mj_nombre_sala.add_theme_color_override("font_placeholder_color", color_texto_inactivo_selector)
	if fondo_multijugador_skin != null:
		fondo_multijugador_skin.texture = _obtener_textura_skin("menu-background")
		_actualizar_fondo_selector()

func _actualizar_layout_multijugador() -> void:
	if panel_multijugador == null:
		return
	var ancho := panel_multijugador.size.x
	var alto := panel_multijugador.size.y
	if ancho <= 0.0:
		ancho = get_viewport_rect().size.x
	if alto <= 0.0:
		alto = get_viewport_rect().size.y
	var panel_principal := panel_multijugador.find_child(
		"PanelPrincipalMultijugador",
		true,
		false
	) as PanelContainer
	if panel_principal != null:
		panel_principal.custom_minimum_size = Vector2(
			minf(1120.0, maxf(280.0, ancho - 32.0)),
			minf(680.0, maxf(280.0, alto - 40.0))
		)
	var columnas := panel_multijugador.find_child(
		"ColumnasMultijugador",
		true,
		false
	) as BoxContainer
	if columnas != null:
		columnas.vertical = ancho < 1020.0
	var contenido := panel_multijugador.find_child(
		"ContenidoSalaMJ",
		true,
		false
	) as ScrollContainer
	if contenido != null:
		contenido.custom_minimum_size = Vector2(
			0.0 if ancho < 1020.0 else 560.0,
			maxf(220.0, minf(604.0, alto - 116.0))
		)
	var publicas := panel_multijugador.find_child(
		"PanelSalasPublicasMJ",
		true,
		false
	) as PanelContainer
	if publicas != null:
		publicas.custom_minimum_size.x = 0.0 if ancho < 1020.0 else 340.0

func mostrar_multijugador():
	_juego_esperando_video = false
	if panel_multijugador == null:
		return
	panel_menu_principal.visible = false
	panel_selector.visible = false
	panel_opciones.visible = false
	panel_perfiles.visible = false
	panel_ranking.visible = false
	_seleccionando_mapa_mj = false
	if btn_mj_volver_selector != null:
		btn_mj_volver_selector.visible = false
	panel_multijugador.visible = true
	red.solicitar_salones_publicos()
	_actualizar_lista_salones_publicas(red.salas_publicas)
	_refrescar_panel_multijugador()


func _habilitar_desplazamiento_tactil(scroll: ScrollContainer) -> void:
	scroll.gui_input.connect(_procesar_desplazamiento_tactil.bind(scroll))


func _procesar_desplazamiento_tactil(event: InputEvent, scroll: ScrollContainer) -> void:
	var dedo_activo := int(scroll.get_meta("dedo_desplazamiento", -1))
	if event is InputEventScreenTouch:
		if event.pressed and dedo_activo == -1:
			scroll.set_meta("dedo_desplazamiento", event.index)
		elif not event.pressed and event.index == dedo_activo:
			scroll.set_meta("dedo_desplazamiento", -1)
	elif event is InputEventScreenDrag and event.index == dedo_activo:
		scroll.scroll_vertical = maxi(
			0,
			scroll.scroll_vertical - roundi(event.relative.y)
		)
		scroll.accept_event()


func _refrescar_panel_multijugador():
	if lbl_mj_estado == null:
		return
	if red == null:
		return
	if lbl_mj_direccion != null:
		lbl_mj_direccion.text = "Usa el navegador de salas para conectarte sin copiar direcciones."
	
	match red.estado:
		NetMgr.Estado.DESCONECTADO:
			lbl_mj_estado.text = "Sin conexión" + ("" if red.error_ultimo == "" else "  ·  " + red.error_ultimo)
			lbl_mj_estado.modulate = Color(0.75, 0.8, 0.9)
		NetMgr.Estado.HOSTEANDO:
			lbl_mj_estado.text = (
				"Sala pública lista en el navegador."
				if red.get("_relay_host_mode")
				else "Sala LAN creada. Comparte la dirección con tus amigos."
			)
			lbl_mj_estado.modulate = Color(0.4, 1.0, 0.6)
		NetMgr.Estado.CONECTANDO:
			lbl_mj_estado.text = "Conectando..."
			lbl_mj_estado.modulate = Color(1.0, 0.85, 0.35)
		NetMgr.Estado.CONECTADO:
			lbl_mj_estado.text = "Conectado a la sala"
			lbl_mj_estado.modulate = Color(0.4, 1.0, 0.6)
	
	if btn_mj_host != null:
		btn_mj_host.disabled = red.activo()
	if btn_mj_unir != null:
		btn_mj_unir.disabled = red.activo()
	if btn_mj_iniciar != null:
		btn_mj_iniciar.text = "Cancelar partida" if red.partida_en_curso else "▶  Iniciar partida"
		btn_mj_iniciar.disabled = not red.es_host or (not red.partida_en_curso and (indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size()))
	if btn_mj_salir != null:
		btn_mj_salir.disabled = not red.activo()
	var chat_disponible: bool = red.estado in [NetMgr.Estado.HOSTEANDO, NetMgr.Estado.CONECTADO]
	if campo_chat_mj != null:
		campo_chat_mj.editable = chat_disponible
	if btn_enviar_chat_mj != null:
		btn_enviar_chat_mj.disabled = not chat_disponible
	if red.estado == NetMgr.Estado.DESCONECTADO and historial_chat_mj != null:
		mensajes_chat_mj.clear()
		historial_chat_mj.clear()
		campo_chat_mj.clear()
		lbl_error_chat_mj.text = ""
	if lbl_mj_mapa != null:
		if indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
			var mapa_seleccionado: Dictionary = biblioteca_mapas[indice_mapa_sel]
			var dif_seleccionada: Dictionary = mapa_seleccionado["dificultades"][indice_dif_sel]
			lbl_mj_mapa.text = "%s — %s [%s]" % [
				str(mapa_seleccionado["artista"]),
				str(mapa_seleccionado["titulo"]),
				str(dif_seleccionada["version"])
			]
		else:
			lbl_mj_mapa.text = "Ningún mapa seleccionado. Elige uno para iniciar."
	
	if lista_mj_jugadores != null:
		for hijo in lista_mj_jugadores.get_children():
			hijo.queue_free()
		if red.jugadores.is_empty():
			var lbl_vacio = Label.new()
			lbl_vacio.text = "Nadie en la sala todavía."
			lbl_vacio.add_theme_font_size_override("font_size", 13)
			lbl_vacio.modulate = Color(0.65, 0.72, 0.85)
			lista_mj_jugadores.add_child(lbl_vacio)
		else:
			for j in red.lista_ordenada():
				lista_mj_jugadores.add_child(_fila_jugador_red(j))
	_actualizar_lista_salones_publicas(red.salas_publicas)

func _enviar_chat_mj() -> void:
	if red.enviar_mensaje_sala(campo_chat_mj.text):
		campo_chat_mj.clear()
		lbl_error_chat_mj.text = ""
	else:
		lbl_error_chat_mj.text = "No se pudo enviar el mensaje. Comprueba la conexión y el texto."


func _recibir_chat_mj(_id: int, nombre: String, texto: String) -> void:
	if historial_chat_mj == null:
		return
	mensajes_chat_mj.append("%s: %s" % [nombre, texto])
	if mensajes_chat_mj.size() > 100:
		mensajes_chat_mj.pop_front()
	historial_chat_mj.text = "\n".join(mensajes_chat_mj)
	historial_chat_mj.scroll_vertical = historial_chat_mj.get_line_count()


func _actualizar_lista_salones_publicas(salas: Array) -> void:
	if lista_mj_salones_publicas == null:
		return
	for hijo in lista_mj_salones_publicas.get_children():
		hijo.queue_free()

	if lbl_mj_salones_estado != null:
		if red != null and not red.error_lobby.is_empty():
			lbl_mj_salones_estado.text = red.error_lobby
			lbl_mj_salones_estado.modulate = Color(1.0, 0.55, 0.4)
		elif salas.is_empty():
			lbl_mj_salones_estado.text = "No hay salas públicas abiertas. ¡Crea una!"
			lbl_mj_salones_estado.modulate = color_texto_inactivo_selector
		else:
			lbl_mj_salones_estado.text = "%d sala(s) disponible(s)" % salas.size()
			lbl_mj_salones_estado.modulate = Color(0.4, 1.0, 0.6)

	for sala in salas:
		if typeof(sala) != TYPE_DICTIONARY:
			continue
		var id_sala := str(sala.get("id", ""))
		if id_sala.is_empty():
			continue
		var nombre := str(sala.get("name", "Sala pública"))
		var anfitrion := str(sala.get("host", "Anfitrión"))
		var mapa := str(sala.get("map", "Sin mapa seleccionado"))
		var jugadores_sala := int(sala.get("players", 0))
		var max_jugadores := int(sala.get("max_players", NetMgr.MAX_JUGADORES))
		var boton := Button.new()
		boton.name = "SalaPublica_%s" % id_sala
		boton.text = "%s\n%s  ·  %d/%d jugadores" % [
			nombre,
			("%s  —  %s" % [anfitrion, mapa]) if mapa != "" else anfitrion,
			jugadores_sala,
			max_jugadores
		]
		boton.custom_minimum_size.y = 68
		boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		boton.pressed.connect(_on_unirse_sala_publica.bind(id_sala))
		_conectar_sonido_boton(boton)
		lista_mj_salones_publicas.add_child(boton)


func _on_unirse_sala_publica(room_id: String) -> void:
	if red == null:
		return
	red.nombre_local = perfil_manager.nombre_activo()
	red.foto_local = perfil_manager.foto_activa_base64()
	if not red.unirse_sala_publica(room_id):
		_refrescar_panel_multijugador()
		return
	_refrescar_panel_multijugador()

func _fila_jugador_red(j: Dictionary) -> Control:
	var fila = HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	
	var avatar = TextureRect.new()
	avatar.custom_minimum_size = Vector2(40, 40)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.texture = _textura_jugador_red(j)
	fila.add_child(avatar)
	
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	fila.add_child(col)
	
	var es_host_j = int(j.get("id", 0)) == 1
	var lbl_nombre = Label.new()
	lbl_nombre.text = str(j.get("nombre", "Jugador")) + ("  👑" if es_host_j else "")
	lbl_nombre.add_theme_font_size_override("font_size", 15)
	col.add_child(lbl_nombre)
	
	var lbl_score = Label.new()
	lbl_score.text = RankingMgr.formatear_score(int(j.get("score", 0)))
	lbl_score.add_theme_font_size_override("font_size", 12)
	lbl_score.modulate = Color(0.65, 0.78, 0.95)
	col.add_child(lbl_score)

	var id_jugador := int(j.get("id", 0))
	if red != null and red.es_host and id_jugador > 1:
		var expulsar := Button.new()
		expulsar.name = "ExpulsarJugador_%d" % id_jugador
		expulsar.text = "Expulsar"
		expulsar.pressed.connect(func():
			var confirmacion := ConfirmationDialog.new()
			confirmacion.title = "Expulsar jugador"
			confirmacion.dialog_text = "¿Expulsar a %s de la sala?" % str(j.get("nombre", "este jugador"))
			capa_ui.add_child(confirmacion)
			confirmacion.confirmed.connect(func():
				if not red.expulsar_jugador(id_jugador):
					lbl_mj_estado.text = red.error_ultimo if not red.error_ultimo.is_empty() else "No se pudo expulsar al jugador."
				confirmacion.queue_free()
			)
			confirmacion.canceled.connect(confirmacion.queue_free)
			confirmacion.popup_centered()
		)
		fila.add_child(expulsar)
	
	return fila


func _textura_jugador_red(j: Dictionary) -> Texture2D:
	if perfil_manager == null:
		return null
	var b64 = str(j.get("foto", ""))
	if b64 != "":
		var tex = perfil_manager.textura_desde_base64(b64)
		if tex != null:
			return tex
	# Sin foto: usar la del perfil local si es uno mismo
	if red != null and int(j.get("id", 0)) == red._mi_id:
		return _textura_avatar_activo()
	return null


func _on_mj_host(direccion_relay: String = NetMgr.ENDPOINT_RELAY_PUBLICO):
	if red == null:
		return
	red.nombre_local = perfil_manager.nombre_activo()
	red.foto_local = perfil_manager.foto_activa_base64()
	var nombre_sala := campo_mj_nombre_sala.text.strip_edges() if campo_mj_nombre_sala != null else ""
	red.hostear_publico(nombre_sala, direccion_relay)
	_refrescar_panel_multijugador()


func _on_mj_host_lan():
	if red == null:
		return
	red.nombre_local = perfil_manager.nombre_activo()
	red.foto_local = perfil_manager.foto_activa_base64()
	red.hostear()
	_refrescar_panel_multijugador()

func _on_mj_unir():
	if red == null or campo_mj_ip == null:
		return
	var ip = campo_mj_ip.text.strip_edges()
	if ip == "":
		lbl_mj_estado.text = "Escribe una IP LAN o una URL ws:// / wss://."
		lbl_mj_estado.modulate = Color(1.0, 0.5, 0.4)
		campo_mj_ip.grab_focus()
		return
	red.nombre_local = perfil_manager.nombre_activo()
	red.foto_local = perfil_manager.foto_activa_base64()
	red.unirse(ip)
	_refrescar_panel_multijugador()

func _on_mj_iniciar():
	if red == null or not red.es_host:
		return
	if red.partida_en_curso:
		red.cancelar_partida_host()
		return
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		lbl_mj_estado.text = "Elige un mapa antes de iniciar la partida."
		lbl_mj_estado.modulate = Color(1.0, 0.5, 0.4)
		return
	var mapa = biblioteca_mapas[indice_mapa_sel]
	var dif = mapa["dificultades"][indice_dif_sel]
	var hash_mapa := _calcular_hash_dificultad(str(mapa["ruta"]), str(dif["archivo"]))
	if hash_mapa == "":
		lbl_mj_estado.text = "No se pudo verificar el archivo de la dificultad seleccionada."
		lbl_mj_estado.modulate = Color(1.0, 0.5, 0.4)
		return
	red.seleccionar_mapa({
		"titulo": mapa["titulo"],
		"artista": mapa["artista"],
		"version": dif["version"],
		"archivo": dif["archivo"],
		"hash_sha256": hash_mapa,
		"beatmapset_id": int(dif.get("beatmapset_id", 0)),
		"mods": _lista_mods_activos()
	})
	if not _preparar_mapa_sin_iniciar():
		lbl_mj_estado.text = "No se pudo preparar el mapa: %s" % error_carga_mapa
		lbl_mj_estado.modulate = Color(1.0, 0.5, 0.4)
		return
	lbl_mj_estado.text = "Preparando el mapa en todos los jugadores..."
	lbl_mj_estado.modulate = Color(1.0, 0.85, 0.35)
	red.iniciar_partida()
	_refrescar_panel_multijugador()

## El host avisa que va a empezar: el cliente carga el mapa y confirma "listo".
func _on_red_partida_preparar(mapa: Dictionary):
	panel_menu_principal.visible = false
	panel_selector.visible = false
	panel_multijugador.visible = true
	if not _mj_mapa_pendiente.is_empty():
		_mj_mapa_pendiente.clear()
		if ventana_osu != null:
			ventana_osu.cancelar_descarga_automatica()
	if red.es_host:
		return
	if not _aplicar_mods_sala(mapa.get("mods", [])):
		red.marcar_no_listo("Los mods de la sala no son válidos.")
		return
	if not _seleccionar_mapa_de_red(mapa):
		return
	if not _preparar_mapa_sin_iniciar():
		red.marcar_no_listo(error_carga_mapa)
		return
	lbl_mj_estado.text = "Mapa cargado. Esperando al anfitrión..."
	lbl_mj_estado.modulate = Color(0.4, 1.0, 0.6)
	red.marcar_listo()

func _on_red_partida_iniciada(_mapa: Dictionary, tiempo_inicio_ms: int):
	if not _mj_mapa_ya_cargado:
		red.marcar_no_listo("El mapa no quedó preparado antes del inicio.")
		return
	_mj_tiempo_inicio_ms = tiempo_inicio_ms
	_mj_esperando_inicio = true
	panel_menu_principal.visible = false
	panel_selector.visible = false
	panel_multijugador.visible = false
	_on_jugar_presionado()


func _on_red_partida_cancelada(motivo: String):
	_mj_esperando_inicio = false
	_mj_mapa_ya_cargado = false
	_mj_mapa_pendiente.clear()
	if ventana_osu != null:
		ventana_osu.cancelar_descarga_automatica()
	jugando = false
	musica_iniciada = false
	$AudioStreamPlayer.stop()
	detener_video()
	limpiar_partida()
	btn_volver.visible = false
	lbl_preparate.visible = false
	panel_pausa.visible = false
	panel_menu_principal.visible = false
	panel_selector.visible = false
	panel_multijugador.visible = true
	_refrescar_panel_multijugador()
	if lbl_mj_estado != null:
		lbl_mj_estado.text = "Partida cancelada: %s" % motivo
		lbl_mj_estado.modulate = Color(1.0, 0.5, 0.4)

## Devuelve true si el mapa existe localmente y quedo seleccionado.
func _seleccionar_mapa_de_red(mapa: Dictionary, descargar_si_falta: bool = true) -> bool:
	var titulo := str(mapa.get("titulo", ""))
	var artista := str(mapa.get("artista", ""))
	var version := str(mapa.get("version", ""))
	var archivo := str(mapa.get("archivo", ""))
	var hash_esperado := str(mapa.get("hash_sha256", "")).to_lower()
	_mj_error_mapa = ""
	if hash_esperado.length() != 64:
		_mj_error_mapa = "El anfitrión no envió una huella válida para la dificultad."
		if lbl_mj_estado != null:
			lbl_mj_estado.text = _mj_error_mapa
			lbl_mj_estado.modulate = Color(1.0, 0.5, 0.4)
		if red != null and red.partida_en_curso:
			red.marcar_no_listo(_mj_error_mapa)
		return false

	var hash_distinto := false
	for idx_mapa in range(biblioteca_mapas.size()):
		var info_mapa: Dictionary = biblioteca_mapas[idx_mapa]
		var mismo_titulo := str(info_mapa["titulo"]) == titulo and str(info_mapa["artista"]) == artista
		var dificultades: Array = info_mapa["dificultades"]
		for idx_dificultad in range(dificultades.size()):
			var dificultad: Dictionary = dificultades[idx_dificultad]
			var mismo_archivo := str(dificultad["archivo"]).get_file().to_lower() == archivo.get_file().to_lower()
			if not mismo_archivo and not (mismo_titulo and str(dificultad["version"]) == version):
				continue
			var hash_local := _calcular_hash_dificultad(str(info_mapa["ruta"]), str(dificultad["archivo"]))
			if hash_local == hash_esperado:
				seleccionar_cancion(idx_mapa, idx_dificultad)
				return true
			hash_distinto = true

	if not descargar_si_falta:
		if hash_distinto:
			_mj_error_mapa = "La dificultad instalada no coincide con la del anfitrión."
			if red != null and red.partida_en_curso:
				red.marcar_no_listo(_mj_error_mapa)
		return false
	# El cliente no tiene la dificultad exacta: descargarla desde osu.direct.
	_mj_esperando_inicio = false
	_mj_mapa_pendiente = mapa.duplicate(true)
	if lbl_mj_estado != null:
		lbl_mj_estado.text = "Te falta el mapa: %s - %s [%s]. Descargando desde osu.direct..." % [artista, titulo, version]
		lbl_mj_estado.modulate = Color(1.0, 0.85, 0.4)
	_iniciar_descarga_mapa_pendiente()
	return false


func _calcular_hash_dificultad(ruta_zip: String, archivo_osu: String) -> String:
	return _calcular_hash_archivo_osu(ruta_zip, archivo_osu, HashingContext.HASH_SHA256)

func _calcular_hash_archivo_osu(ruta_zip: String, archivo_osu: String, algoritmo: HashingContext.HashType) -> String:
	var zip := ZIPReader.new()
	if zip.open(ruta_zip) != OK:
		return ""
	if not zip.get_files().has(archivo_osu):
		zip.close()
		return ""
	var contenido := zip.read_file(archivo_osu)
	zip.close()
	if contenido.is_empty():
		return ""
	var contexto := HashingContext.new()
	if contexto.start(algoritmo) != OK or contexto.update(contenido) != OK:
		return ""
	return contexto.finish().hex_encode()


## Carga el mapa y deja todo listo, pero sin arrancar la musica ni la partida.
func _preparar_mapa_sin_iniciar() -> bool:
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		error_carga_mapa = "No hay una canción seleccionada."
		return false
	var mapa = biblioteca_mapas[indice_mapa_sel]
	var dif = mapa["dificultades"][indice_dif_sel]
	$AudioStreamPlayer.stop()
	calcular_area_4_3()
	limpiar_partida()
	cargar_fondo_desde_osz(mapa["ruta"], dif["archivo"])
	if not cargar_mapa_desde_osz(mapa["ruta"], dif["archivo"]):
		_mj_mapa_ya_cargado = false
		return false
	panel_selector.visible = false
	btn_volver.visible = false
	musica_iniciada = false
	retomar_preview = false
	jugando = false
	_mj_mapa_ya_cargado = true
	return true


func _iniciar_descarga_mapa_pendiente() -> void:
	if _mj_mapa_pendiente.is_empty():
		return
	if ventana_osu == null:
		var mensaje := "No se puede descargar el mapa: falta el módulo de descargas."
		if lbl_mj_estado != null:
			lbl_mj_estado.text = mensaje
			lbl_mj_estado.modulate = Color(1.0, 0.5, 0.4)
		if red != null and red.partida_en_curso:
			red.marcar_no_listo(mensaje)
		return
	if not ventana_osu.descarga_automatica_terminada.is_connected(_on_descarga_mapa_pendiente):
		ventana_osu.descarga_automatica_terminada.connect(_on_descarga_mapa_pendiente)
	ventana_osu.descargar_automatico(
		str(_mj_mapa_pendiente.get("artista", "")),
		str(_mj_mapa_pendiente.get("titulo", "")),
		str(_mj_mapa_pendiente.get("version", "")),
		int(_mj_mapa_pendiente.get("beatmapset_id", 0)),
		str(_mj_mapa_pendiente.get("hash_sha256", ""))
	)


func _on_descarga_mapa_pendiente(exito: bool, ruta: String, mensaje: String) -> void:
	if red == null or not red.partida_en_curso:
		_mj_mapa_pendiente.clear()
		return
	if lbl_mj_estado != null:
		lbl_mj_estado.text = mensaje
		lbl_mj_estado.modulate = Color(0.6, 1.0, 0.6) if exito else Color(1.0, 0.5, 0.4)
	if not exito:
		_mj_mapa_pendiente.clear()
		red.marcar_no_listo(mensaje)
		return
	escanear_biblioteca(ruta)
	var mapa := _mj_mapa_pendiente.duplicate(true)
	_mj_mapa_pendiente.clear()
	var seleccionada := false
	for idx_mapa in range(biblioteca_mapas.size()):
		var info_mapa: Dictionary = biblioteca_mapas[idx_mapa]
		if str(info_mapa["ruta"]) != ruta:
			continue
		var dificultades: Array = info_mapa["dificultades"]
		for idx_dificultad in range(dificultades.size()):
			if _calcular_hash_dificultad(ruta, str(dificultades[idx_dificultad]["archivo"])) == str(mapa.get("hash_sha256", "")).to_lower():
				seleccionar_cancion(idx_mapa, idx_dificultad)
				seleccionada = true
				break
		break
	if not seleccionada and not _seleccionar_mapa_de_red(mapa, false):
		if _mj_error_mapa != "":
			return
		red.marcar_no_listo("La descarga terminó, pero no se encontró la dificultad exacta.")
		return
	if not _preparar_mapa_sin_iniciar():
		red.marcar_no_listo(error_carga_mapa)
		return
	lbl_mj_estado.text = "Mapa descargado y cargado. Esperando al anfitrión..."
	lbl_mj_estado.modulate = Color(0.4, 1.0, 0.6)
	red.marcar_listo()

func _on_red_partida_terminada():
	_refrescar_hud_multijugador()
	_actualizar_resultados_multijugador()

func _refrescar_hud_multijugador():
	if panel_hud_mj == null or lista_hud_mj == null:
		return
	if red == null or not red.activo():
		panel_hud_mj.visible = false
		return
	panel_hud_mj.visible = jugando
	if not jugando:
		return
	
	var ordenados = red.lista_ordenada()
	var mi_id := int(red._mi_id)
	
	# Reutiliza las filas existentes para evitar parpadeo al refrescar.
	while lista_hud_mj.get_child_count() > ordenados.size():
		var sobra = lista_hud_mj.get_child(lista_hud_mj.get_child_count() - 1)
		lista_hud_mj.remove_child(sobra)
		sobra.queue_free()
	while lista_hud_mj.get_child_count() < ordenados.size():
		lista_hud_mj.add_child(_crear_fila_hud_mj())
	
	for i in range(ordenados.size()):
		var j: Dictionary = ordenados[i]
		var fila = lista_hud_mj.get_child(i)
		var es_yo := int(j.get("id", 0)) == mi_id
		var lider := i == 0
		
		var lbl_pos: Label = fila.get_child(0)
		lbl_pos.text = "%d." % (i + 1)
		lbl_pos.modulate = Color(1.0, 0.85, 0.3) if lider else Color(0.75, 0.8, 0.9)
		
		var avatar: TextureRect = fila.get_child(1)
		var tex = _textura_jugador_red(j)
		if tex != null:
			avatar.texture = tex
		
		var lbl_nombre: Label = fila.get_child(2)
		var etiqueta = " (host)" if int(j.get("id", 0)) == 1 else ""
		lbl_nombre.text = "%s%s" % [str(j.get("nombre", "Jugador")), etiqueta]
		lbl_nombre.modulate = Color(0.55, 0.85, 1.0) if es_yo else Color(1, 1, 1)
		
		var lbl_score: Label = fila.get_child(3)
		lbl_score.text = RankingMgr.formatear_score(int(j.get("score", 0)))
		lbl_score.modulate = Color(1.0, 0.9, 0.45) if lider else Color(1, 1, 1)
		
		var lbl_combo: Label = fila.get_child(4)
		lbl_combo.text = "%dx" % int(j.get("combo", 0))
		
		var lbl_acc: Label = fila.get_child(5)
		lbl_acc.text = "%.1f%%" % (float(j.get("acc", 0.0)) * 100.0)

func _crear_fila_hud_mj() -> HBoxContainer:
	var fila = HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var lbl_pos = Label.new()
	lbl_pos.custom_minimum_size = Vector2(20, 0)
	lbl_pos.add_theme_font_size_override("font_size", 14)
	lbl_pos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.add_child(lbl_pos)
	
	var avatar = TextureRect.new()
	avatar.custom_minimum_size = Vector2(22, 22)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.add_child(avatar)
	
	var lbl_nombre = Label.new()
	lbl_nombre.add_theme_font_size_override("font_size", 14)
	lbl_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_nombre.clip_text = true
	lbl_nombre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.add_child(lbl_nombre)
	
	var lbl_score = Label.new()
	lbl_score.add_theme_font_size_override("font_size", 14)
	lbl_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_score.custom_minimum_size = Vector2(78, 0)
	lbl_score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.add_child(lbl_score)
	
	var lbl_combo = Label.new()
	lbl_combo.add_theme_font_size_override("font_size", 13)
	lbl_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_combo.custom_minimum_size = Vector2(44, 0)
	lbl_combo.modulate = Color(0.6, 0.9, 1.0)
	lbl_combo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.add_child(lbl_combo)
	
	var lbl_acc = Label.new()
	lbl_acc.add_theme_font_size_override("font_size", 13)
	lbl_acc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_acc.custom_minimum_size = Vector2(52, 0)
	lbl_acc.modulate = Color(0.7, 0.95, 0.75)
	lbl_acc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.add_child(lbl_acc)
	
	return fila

func mostrar_ranking(desde_menu: bool):
	_juego_esperando_video = false
	if panel_ranking == null:
		return
	rank_ver_todos = desde_menu
	panel_ranking.visible = true
	_refrescar_panel_ranking()
	_limpiar_filas(lista_ranking_servidor)
	lbl_estado_ranking_servidor.text = "Consultando ranking comunitario..."
	if red != null and perfil_manager != null:
		red.solicitar_ranking_general(perfil_manager.id_activo)
	else:
		lbl_estado_ranking_servidor.text = "Ranking comunitario no disponible."


func _fila_perfil_online(nombre: String, foto: String, detalle: String, adicional: String = "") -> HBoxContainer:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	fila.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var avatar := _avatar_online(foto, 38)
	avatar.name = "Foto"
	fila.add_child(avatar)
	var textos := VBoxContainer.new()
	textos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(textos)
	var titulo := Label.new()
	titulo.name = "Nombre"
	titulo.text = nombre
	titulo.clip_text = true
	titulo.add_theme_font_size_override("font_size", 14)
	textos.add_child(titulo)
	var subtitulo := Label.new()
	subtitulo.name = "Detalle"
	subtitulo.text = detalle
	subtitulo.add_theme_font_size_override("font_size", 11)
	subtitulo.modulate = color_texto_inactivo_selector
	textos.add_child(subtitulo)
	if not adicional.is_empty():
		var valor := Label.new()
		valor.name = "Valor"
		valor.text = adicional
		valor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		valor.add_theme_font_size_override("font_size", 14)
		fila.add_child(valor)
	return fila


func _on_presencia_cambiada(usuarios: Array) -> void:
	if lista_usuarios_online_mj == null or lbl_estado_usuarios_online_mj == null:
		return
	_limpiar_filas(lista_usuarios_online_mj)
	for usuario in usuarios:
		if not usuario is Dictionary:
			continue
		var estado := str(usuario.get("status", "menu"))
		var detalle: String = {"menu": "En menú", "sala": "En sala", "jugando": "Jugando"}.get(estado, "En línea")
		lista_usuarios_online_mj.add_child(_fila_perfil_online(
			str(usuario.get("name", "Jugador")), str(usuario.get("photo", "")), detalle
		))
	var cantidad := lista_usuarios_online_mj.get_child_count()
	if cantidad > 0:
		lbl_estado_usuarios_online_mj.text = "%d usuarios en línea" % cantidad
	elif red != null and not red.error_lobby.is_empty():
		lbl_estado_usuarios_online_mj.text = "Sin conexión. Reintentando..."
		if panel_ranking != null and panel_ranking.visible:
			_on_error_ranking_general("Sin conexión con el servidor.")
	else:
		lbl_estado_usuarios_online_mj.text = "No hay usuarios en línea."


func _on_error_presencia(mensaje: String) -> void:
	_limpiar_filas(lista_usuarios_online_mj)
	if lbl_estado_usuarios_online_mj != null:
		lbl_estado_usuarios_online_mj.text = "Presencia no disponible: %s" % mensaje


func _on_ranking_general_recibido(entradas: Array, puesto_local: int, puntuacion_local: int, mapas_locales: int) -> void:
	if lista_ranking_servidor == null or lbl_estado_ranking_servidor == null:
		return
	_limpiar_filas(lista_ranking_servidor)
	for entrada_global in entradas:
		if not entrada_global is Dictionary:
			continue
		var nombre := "#%d  %s" % [int(entrada_global.get("rank", 0)), str(entrada_global.get("name", "Jugador"))]
		if perfil_manager != null and str(entrada_global.get("player_id", "")) == perfil_manager.id_activo:
			nombre += " (tú)"
		var detalle := "%d dificultades" % int(entrada_global.get("maps_played", 0))
		lista_ranking_servidor.add_child(_fila_perfil_online(
			nombre, str(entrada_global.get("photo", "")), detalle,
			RankingMgr.formatear_score(int(entrada_global.get("score", 0)))
		))
	if puesto_local > 0:
		lbl_estado_ranking_servidor.text = "Tu puesto: #%d · %s · %d dificultades" % [
			puesto_local, RankingMgr.formatear_score(puntuacion_local), mapas_locales
		]
	elif lista_ranking_servidor.get_child_count() == 0:
		lbl_estado_ranking_servidor.text = "Aún no hay puntuaciones comunitarias."
	else:
		lbl_estado_ranking_servidor.text = "Sin puntuación general todavía."


func _on_error_ranking_general(mensaje: String) -> void:
	_limpiar_filas(lista_ranking_servidor)
	if lbl_estado_ranking_servidor != null:
		lbl_estado_ranking_servidor.text = "Ranking no disponible: %s" % mensaje

func _refrescar_panel_ranking():
	if lista_rank_vbox == null or ranking_manager == null:
		return
	for hijo in lista_rank_vbox.get_children():
		hijo.queue_free()
	
	btn_rank_modo_mapa.disabled = rank_ver_todos
	btn_rank_modo_todos.disabled = not rank_ver_todos
	
	var est = ranking_manager.obtener_estadisticas()
	lbl_rank_stats.text = "Partidas: %d   |   Tiempo jugado: %s   |   Score total: %s   |   Mejor combo: %dx\n300: %d   100: %d   50: %d   Miss: %d" % [
		int(est.get("partidas_jugadas", 0)),
		RankingMgr.formatear_tiempo(float(est.get("tiempo_total_seg", 0.0))),
		RankingMgr.formatear_score(int(est.get("score_total", 0))),
		int(est.get("mejor_combo_global", 0)),
		int(est.get("total_300", 0)),
		int(est.get("total_100", 0)),
		int(est.get("total_50", 0)),
		int(est.get("total_miss", 0))
	]
	
	var entradas = []
	if rank_ver_todos:
		entradas = ranking_manager.obtener_todos_mejores()
	else:
		if indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
			var mapa = biblioteca_mapas[indice_mapa_sel]
			var dif = mapa["dificultades"][indice_dif_sel]
			entradas = ranking_manager.obtener_ranking_mapa(mapa["titulo"], mapa["artista"], dif["version"])
	
	if entradas.is_empty():
		var lbl_vacio = Label.new()
		lbl_vacio.text = "Todavía no hay puntajes registrados."
		lbl_vacio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_vacio.modulate = Color(0.7, 0.75, 0.85)
		lista_rank_vbox.add_child(lbl_vacio)
		return
	
	var pos = 1
	for e in entradas:
		var fila = PanelContainer.new()
		var col_rango = RankingMgr.color_rango(str(e.get("rango", "D")))
		fila.add_theme_stylebox_override("panel", crear_estilo_tarjeta(Color(0.10, 0.11, 0.17, 0.9), Color(col_rango.r, col_rango.g, col_rango.b, 0.55)))
		lista_rank_vbox.add_child(fila)
		
		var hb = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		fila.add_child(hb)
		
		var lbl_pos = Label.new()
		lbl_pos.text = "#%d" % pos
		lbl_pos.custom_minimum_size = Vector2(42, 0)
		lbl_pos.add_theme_font_size_override("font_size", 15)
		lbl_pos.modulate = Color(0.75, 0.82, 0.92)
		hb.add_child(lbl_pos)
		
		var lbl_r = Label.new()
		lbl_r.text = str(e.get("rango", "D"))
		lbl_r.custom_minimum_size = Vector2(34, 0)
		lbl_r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_r.add_theme_font_size_override("font_size", 20)
		lbl_r.modulate = col_rango
		hb.add_child(lbl_r)
		
		var vinfo = VBoxContainer.new()
		vinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vinfo.add_theme_constant_override("separation", 0)
		hb.add_child(vinfo)
		
		var lbl_nombre = Label.new()
		if rank_ver_todos:
			lbl_nombre.text = "%s - %s [%s]" % [str(e.get("titulo", "?")), str(e.get("artista", "?")), str(e.get("version", "?"))]
		else:
			lbl_nombre.text = "%s  |  %s" % [str(e.get("fecha", "")), RankingMgr.formatear_tiempo(float(e.get("duracion_seg", 0.0)))]
		lbl_nombre.add_theme_font_size_override("font_size", 13)
		lbl_nombre.modulate = Color(0.78, 0.84, 0.94)
		lbl_nombre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vinfo.add_child(lbl_nombre)
		
		var lbl_det = Label.new()
		lbl_det.text = "%.2f%%   |   %dx   |   300:%d 100:%d 50:%d Miss:%d" % [
			float(e.get("accuracy", 0.0)) * 100.0,
			int(e.get("max_combo", 0)),
			int(e.get("c300", 0)), int(e.get("c100", 0)), int(e.get("c50", 0)), int(e.get("cmiss", 0))
		]
		lbl_det.add_theme_font_size_override("font_size", 12)
		lbl_det.modulate = Color(0.62, 0.70, 0.82)
		vinfo.add_child(lbl_det)
		
		var lbl_sc = Label.new()
		lbl_sc.text = RankingMgr.formatear_score(int(e.get("score", 0)))
		lbl_sc.custom_minimum_size = Vector2(110, 0)
		lbl_sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lbl_sc.add_theme_font_size_override("font_size", 18)
		hb.add_child(lbl_sc)
		
		pos += 1

func _on_jugar_presionado():
	if reproductor_derrota != null:
		reproductor_derrota.stop()
	$AudioStreamPlayer.pitch_scale = 1.0
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		return
	var mapa_seleccionado: Dictionary = biblioteca_mapas[indice_mapa_sel]
	if (
		not video_pendiente.is_empty()
		and video_pendiente.get("ruta", "") == mapa_seleccionado.get("ruta", "")
		and not (red != null and red.activo() and red.partida_en_curso)
	):
		_juego_esperando_video = true
		mostrar_aviso_video("Preparando video antes de iniciar la partida...")
		return
	if red != null and red.partida_en_curso and not _mj_mapa_ya_cargado:
		red.marcar_no_listo("El mapa no está preparado en este cliente.")
		return
	_reanimacion_online_usada = false
	var mapa = biblioteca_mapas[indice_mapa_sel]
	var dif = mapa["dificultades"][indice_dif_sel]
	offset_mapa_actual_ms = skin_manager.obtener_offset_mapa(str(dif.get("offset_id", "")))
	pausa_activa = false
	pausa_por_foco = false
	panel_pausa.visible = false
	$AudioStreamPlayer.stream_paused = false
	preview_menu_pausado = false
	_actualizar_reproductor_menu()
	if cursor_osu != null:
		cursor_osu.establecer_pausado(false)
	
	# En multijugador el mapa ya se cargo durante la fase de "preparar";
	# recargarlo aqui perderia segundos y desincronizaria el arranque.
	if not _mj_mapa_ya_cargado:
		$AudioStreamPlayer.stop()
		calcular_area_4_3()
		limpiar_partida()
		cargar_fondo_desde_osz(mapa["ruta"], dif["archivo"])
		if not cargar_mapa_desde_osz(mapa["ruta"], dif["archivo"]):
			lbl_info_sel.text = "No se pudo cargar el mapa: %s" % error_carga_mapa
			return
		if not video_pendiente.is_empty() and not (red != null and red.activo() and red.partida_en_curso):
			_juego_esperando_video = true
			mostrar_aviso_video("Preparando video antes de iniciar la partida...")
			return
	_configurar_finalizacion_mapa()
	
	panel_menu_principal.visible = false
	panel_selector.visible = false
	panel_multijugador.visible = false
	btn_volver.visible = true
	musica_iniciada = false
	retomar_preview = false
	tiempo_espera = max(2.0, lead_in_mapa)
	if _mj_esperando_inicio and _mj_tiempo_inicio_ms > 0:
		# El host envia su reloj; se convierte al reloj local para que ambos
		# jugadores empiecen exactamente en el mismo instante real.
		var inicio_local := _mj_tiempo_inicio_ms
		if red != null and not red.es_host:
			inicio_local = red.reloj_local_desde_host(_mj_tiempo_inicio_ms)
		var restante = (float(inicio_local) - float(Time.get_ticks_msec())) / 1000.0
		# Si el reloj aun no esta sincronizado se espera un poco mas para no
		# arrancar desfasado; el bucle de _process corrige la deriva despues.
		if red != null and not red.es_host and not red.reloj_sincronizado():
			restante = maxf(restante, 1.5)
		tiempo_espera = clampf(restante, 0.0, 20.0)
		_mj_esperando_inicio = false
	$AudioStreamPlayer.pitch_scale = _velocidad_mapa()
	_tiempo_entrada_ultimo_frame = -tiempo_espera * _velocidad_mapa()
	_tiempo_entrada_ultimo_usec = Time.get_ticks_usec()
	if not replay_pendiente.is_empty():
		replay_actual = replay_pendiente
		replay_pendiente = {}
		entrada.reproduciendo_replay = true
		entrada.botones_replay = 0
		indice_fotograma_replay = 0
		botones_anteriores_replay = 0
	elif not OS.has_feature("mobile"):
		grabacion_replay = ReplayMgr.new()
		botones_grabacion_replay = _botones_fisicos_replay()
		replay_rompio_combo = false
		_grabar_fotograma_replay(_tiempo_entrada_ultimo_frame, entrada.posicion(0))
	lbl_preparate.visible = true
	lbl_preparate.modulate.a = 1.0
	jugando = true
	btn_saltar_intro.visible = _puede_saltar_intro()
	_reiniciar_video_para_juego()

func _reiniciar_video_para_juego() -> void:
	_video_espera_audio = false
	if not video_activo:
		return
	var vp_rep = _reproductor_video_actual()
	if vp_rep == null or vp_rep.stream == null:
		return
	if video_es_android:
		vp_rep.stream_position = 0.0
		vp_rep.play()
	else:
		vp_rep.stop()
		vp_rep.play()
	vp_rep.paused = true
	_video_espera_audio = true

func volver_al_menu():
	if pausa_activa:
		reanudar_juego()
	if red != null and red.activo() and red.partida_en_curso and not partida_terminada:
		if red.es_host:
			red.cancelar_partida_host()
			return
		red.reportar_final_jugador()
	var volver_desde_resultados_completados = (
		panel_resultados != null
		and panel_resultados.visible
		and partida_terminada
		and not partida_perdida
	)
	var desde = tiempo_preview_seg if volver_desde_resultados_completados else tiempo_jugado_seg
	if volver_desde_resultados_completados:
		$AudioStreamPlayer.stop()
	elif musica_iniciada and $AudioStreamPlayer.stream != null:
		desde = max(desde, $AudioStreamPlayer.get_playback_position())
	
	jugando = false
	musica_iniciada = false
	preview_menu_pausado = false
	$AudioStreamPlayer.stream_paused = false
	pausa_activa = false
	entrada.establecer_bloqueada(false)
	btn_saltar_intro.visible = false
	_mj_mapa_ya_cargado = false
	detener_video()
	tiempo_espera = 0.0
	lbl_preparate.visible = false
	limpiar_partida()
	if red != null and red.activo():
		panel_selector.visible = false
		panel_menu_principal.visible = false
		panel_multijugador.visible = true
		_refrescar_panel_multijugador()
	else:
		panel_selector.visible = true
		panel_menu_principal.visible = false
	btn_volver.visible = false
	if $AudioStreamPlayer.stream != null:
		var largo = $AudioStreamPlayer.stream.get_length()
		if desde <= 0.0 or desde >= largo - 0.5:
			desde = tiempo_preview_seg
		$AudioStreamPlayer.play(clampf(desde, 0.0, max(0.0, largo - 0.5)))
		retomar_preview = true

func limpiar_partida():
	entrada.cursor_automatico_activo = false
	autopilot_objetivo_id = 0
	autopilot_duracion = 0.0
	if capa_flashlight != null:
		capa_flashlight.visible = false
	tiempos_nightcore.clear()
	ultimo_pulso_nightcore = Vector2i(-1, -1)
	for reproductor in reproductores_nightcore.values():
		reproductor.stop()
	if not replay_actual.is_empty():
		entrada.reproduciendo_replay = false
		entrada.botones_replay = 0
		_aplicar_mods_sala(mods_antes_replay)
		mods_antes_replay.clear()
		replay_actual = {}
	grabacion_replay = null
	procesando_fotograma_replay = false
	if reproductor_derrota != null:
		reproductor_derrota.stop()
	notas_pendientes.clear()
	indice_nota_pendiente = 0
	if follow_points != null:
		follow_points.limpiar()
	periodos_descanso.clear()
	indice_proximo_evento_descanso = 0
	inicio_evento_descanso_actual = -1.0
	fin_evento_descanso_actual = -1.0
	ultimo_tiempo_evento_descanso = -1.0
	_ocultar_evento_descanso()
	periodos_sin_drenaje.clear()
	drenaje_hp_por_segundo = 0.0
	tiempo_primer_objeto = 0.0
	vida_actual = 100.0
	vida_hud_mostrada = vida_actual
	_actualizar_barra_vida()
	if btn_saltar_intro != null:
		btn_saltar_intro.visible = false
	combo_actual = 0
	max_combo = 0
	puntuacion = 0
	conteo_300 = 0
	conteo_100 = 0
	conteo_50 = 0
	conteo_miss = 0
	conteo_geki = 0
	conteo_katu_300 = 0
	conteo_katu_100 = 0
	resultados_por_combo_set.clear()
	errores_timing.clear()
	pulsaciones_tecla_1 = 0
	pulsaciones_tecla_2 = 0
	pulsaciones_mouse_izq = 0
	pulsaciones_mouse_der = 0
	indicador_tecla_1_hasta_ms = 0
	indicador_tecla_2_hasta_ms = 0
	indicador_mouse_izq_hasta_ms = 0
	indicador_mouse_der_hasta_ms = 0
	total_objetos_mapa = 0
	objetos_resueltos = 0
	tiempo_fin_ultima_nota = 0.0
	tiempo_fin_audio_mapa = 0.0
	tiempo_fin_mapa = 0.0
	esperar_fin_medios_natural = false
	continuar_media_en_resultados = false
	tiempo_jugado_seg = 0.0
	$AudioStreamPlayer.pitch_scale = 1.0
	$AudioStreamPlayer.volume_db = volumen_musica_base_db
	partida_terminada = false
	partida_perdida = false
	derrota_pendiente = false
	if panel_derrota != null:
		panel_derrota.visible = false
	_hud_score_prev = -1
	_hud_acc_prev = -1.0
	_hud_seg_prev = -1
	_hud_combo_prev = -1
	if hud_juego != null:
		hud_juego.visible = false
	if panel_resultados != null:
		panel_resultados.visible = false
	for hijo in contenedor_notas.get_children():
		hijo.queue_free()

func terminar_partida():
	if partida_terminada:
		return
	partida_terminada = true
	partida_perdida = false
	derrota_pendiente = false
	var mantener_media = continuar_media_en_resultados and $AudioStreamPlayer.playing
	if continuar_media_en_resultados and video_activo:
		var reproductor_video = _reproductor_video_actual()
		mantener_media = mantener_media or (reproductor_video != null and reproductor_video.is_playing())
	_detener_partida_para_resultados(mantener_media)
	_mostrar_resultados(false)
	_enviar_puntaje_final(false)

func _iniciar_derrota():
	if vida_actual <= 0.0 and _intentar_reanimacion_online():
		derrota_pendiente = false
		return
	derrota_pendiente = false
	if vida_actual > 0.0 or not jugando or partida_terminada:
		return
	partida_terminada = true
	partida_perdida = true
	_detener_partida_para_resultados(true, true)
	detener_video()
	_ocultar_evento_descanso()
	if reproductor_derrota != null:
		reproductor_derrota.stop()
		reproductor_derrota.play()
	if panel_derrota != null:
		panel_derrota.visible = false

	var reproductor_musica: AudioStreamPlayer = $AudioStreamPlayer
	if reproductor_musica.playing:
		var tween_audio := create_tween().set_parallel(true)
		tween_audio.tween_property(
			reproductor_musica,
			"pitch_scale",
			VELOCIDAD_AUDIO_DERROTA,
			DURACION_TRANSICION_DERROTA
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween_audio.tween_property(
			reproductor_musica,
			"volume_db",
			volumen_musica_base_db - 8.0,
			DURACION_TRANSICION_DERROTA
		)

	var distancia_caida := maxf(rect_campo.size.y * 0.55, 240.0)
	for nota in contenedor_notas.get_children():
		if not nota is Node2D:
			continue
		var tween_nota := create_tween().set_parallel(true)
		tween_nota.tween_property(
			nota,
			"position:y",
			nota.position.y + distancia_caida,
			DURACION_TRANSICION_DERROTA
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween_nota.tween_property(
			nota,
			"modulate:a",
			0.0,
			DURACION_TRANSICION_DERROTA
		)

	var tween_fin := create_tween()
	tween_fin.tween_interval(DURACION_TRANSICION_DERROTA)
	tween_fin.tween_callback(_terminar_animacion_derrota)

func _terminar_animacion_derrota():
	if panel_derrota != null:
		panel_derrota.visible = false
		panel_derrota.modulate = Color.WHITE
	_detener_partida_para_resultados()
	_mostrar_resultados(true)
	_enviar_puntaje_final(true)

func _detener_partida_para_resultados(
	mantener_media: bool = false,
	conservar_notas: bool = false
):
	jugando = false
	capa_flashlight.visible = false
	entrada.cursor_automatico_activo = false
	musica_iniciada = false
	if not mantener_media:
		$AudioStreamPlayer.stop()
		$AudioStreamPlayer.pitch_scale = 1.0
		$AudioStreamPlayer.volume_db = volumen_musica_base_db
		detener_video()
	pausa_activa = false
	if panel_pausa != null:
		panel_pausa.visible = false
	if hud_juego != null:
		hud_juego.visible = false
	if lbl_preparate != null:
		lbl_preparate.visible = false
	if btn_saltar_intro != null:
		btn_saltar_intro.visible = false
	if btn_volver != null:
		btn_volver.visible = false
	for reproductor in pool_hitsounds:
		reproductor.stop()
	if not conservar_notas:
		for hijo in contenedor_notas.get_children():
			hijo.queue_free()

func _mostrar_resultados(es_derrota: bool):
	_clave_envio_resultado = ""
	if lbl_res_envio_global != null:
		lbl_res_envio_global.text = ""
	var acc = calcular_accuracy()
	var rango = RankingMgr.calcular_rango(conteo_300, conteo_100, conteo_50, conteo_miss)
	var titulo = "?"
	var artista = "?"
	var version = "?"
	if indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
		var mapa = biblioteca_mapas[indice_mapa_sel]
		titulo = mapa["titulo"]
		artista = mapa["artista"]
		version = mapa["dificultades"][indice_dif_sel]["version"]
	
	if ranking_manager != null and not es_derrota and replay_actual.is_empty() and not _es_partida_practica():
		ranking_manager.registrar_partida(titulo, artista, version, puntuacion, acc, max_combo,
			conteo_300, conteo_100, conteo_50, conteo_miss, tiempo_jugado_seg, _lista_mods_activos())
	
	if perfil_manager != null and replay_actual.is_empty() and not _es_partida_practica():
		perfil_manager.sumar_estadisticas(perfil_manager.id_activo, puntuacion, max_combo,
			conteo_300, conteo_100, conteo_50, conteo_miss, tiempo_jugado_seg)
	if lista_canciones_vbox != null:
		construir_lista_visual()
	if indice_mapa_sel >= 0 and indice_mapa_sel < biblioteca_mapas.size():
		var mapa_actual = biblioteca_mapas[indice_mapa_sel]
		if indice_dif_sel >= 0 and indice_dif_sel < mapa_actual["dificultades"].size():
			_actualizar_resumen_mejor_dificultad(mapa_actual, mapa_actual["dificultades"][indice_dif_sel])
	
	if lbl_res_titulo != null:
		var encabezado = "¡DERROTA! — " if es_derrota else ""
		lbl_res_titulo.text = "%s%s - %s [%s]" % [encabezado, titulo, artista, version]
		lbl_res_titulo.modulate = Color(1.0, 0.72, 0.68) if es_derrota else Color.WHITE
		lbl_res_subtitulo.text = (
			"REPLAY · RESULTADO REPRODUCIDO"
			if not replay_actual.is_empty()
			else "PRÁCTICA · SIN RANKING" if _es_partida_practica()
			else "PARTIDA TERMINADA" if es_derrota else "NIVEL COMPLETADO"
		)
		lbl_res_subtitulo.modulate = Color(1.0, 0.38, 0.35) if es_derrota else Color(0.35, 0.82, 1.0)
		lbl_res_rango.text = rango
		lbl_res_rango.modulate = RankingMgr.color_rango(rango)
		lbl_res_score.text = RankingMgr.formatear_score(puntuacion)
		lbl_res_acc.text = "%.2f%%" % (acc * 100.0)
		barra_res_precision.value = clampf(acc * 100.0, 0.0, 100.0)
		lbl_res_combo.text = "%dx" % max_combo
		lbl_res_tiempo.text = RankingMgr.formatear_tiempo(tiempo_jugado_seg)
		var conteos_golpe = [
			maxi(0, conteo_300 - conteo_geki - conteo_katu_300),
			maxi(0, conteo_100 - conteo_katu_100),
			conteo_50,
			conteo_geki,
			conteo_katu_300 + conteo_katu_100,
			conteo_miss
		]
		var total_golpes = conteo_300 + conteo_100 + conteo_50 + conteo_miss
		for i in range(lbl_res_hit_values.size()):
			var cantidad = int(conteos_golpe[i])
			lbl_res_hit_values[i].text = str(cantidad)
			var porcentaje = float(cantidad) / float(total_golpes) * 100.0 if total_golpes > 0 else 0.0
			lbl_res_hit_percentages[i].text = "%.1f%%" % porcentaje
		lbl_res_conteos.text = "GOLPES CONTABILIZADOS: %d" % total_golpes
	_actualizar_resultados_timing()
	
	if lista_res_ranking != null and ranking_manager != null:
		for hijo in lista_res_ranking.get_children():
			hijo.queue_free()
		var entradas = ranking_manager.obtener_ranking_mapa(titulo, artista, version)
		var pos = 1
		for e in entradas:
			var lbl_e = Label.new()
			lbl_e.text = "#%d   %s   %s   %.2f%%   %dx" % [
				pos, str(e.get("rango", "D")), RankingMgr.formatear_score(int(e.get("score", 0))),
				float(e.get("accuracy", 0.0)) * 100.0, int(e.get("max_combo", 0))
			]
			lbl_e.add_theme_font_size_override("font_size", 13)
			lbl_e.modulate = RankingMgr.color_rango(str(e.get("rango", "D")))
			lista_res_ranking.add_child(lbl_e)
			pos += 1
	
	if panel_resultados != null:
		_aplicar_skin_panel_resultados(es_derrota)
		panel_resultados.modulate.a = 0.0
		panel_resultados.visible = true
		var tween = create_tween()
		tween.tween_property(panel_resultados, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_actualizar_resultados_multijugador()


func _registrar_desfase_golpe(milisegundos: float) -> void:
	errores_timing.append(milisegundos / _velocidad_mapa())


func _promedio_timing() -> float:
	if errores_timing.is_empty():
		return 0.0
	var suma := 0.0
	for error in errores_timing:
		suma += error
	return suma / errores_timing.size()


func _actualizar_resultados_timing() -> void:
	if grafico_timing == null or lbl_timing_resultados == null:
		return
	grafico_timing.establecer_errores(errores_timing)
	if errores_timing.is_empty():
		lbl_timing_resultados.text = "Sin golpes para analizar"
	else:
		lbl_timing_resultados.text = "Error medio: %+.1f ms · %d golpes" % [_promedio_timing(), errores_timing.size()]
	btn_calibrar_timing.disabled = errores_timing.size() < 10


func _calibrar_offset_desde_timing() -> void:
	if skin_manager == null or errores_timing.size() < 10:
		return
	var nuevo_offset := clampf(roundf(skin_manager.offset_global_ms - _promedio_timing()), -500.0, 500.0)
	skin_manager.offset_global_ms = nuevo_offset
	if slider_offset_global != null:
		slider_offset_global.value = nuevo_offset
	_actualizar_labels_offset()
	skin_manager.guardar_config()
	btn_calibrar_timing.disabled = true
	lbl_timing_resultados.text = "Offset ajustado a %+.0f ms · error medio %+.1f ms" % [nuevo_offset, _promedio_timing()]


func _actualizar_resultados_multijugador() -> void:
	if seccion_resultados_online == null or lista_resultados_online == null:
		return
	var online: bool = red != null and red.activo() and red.jugadores.size() > 1
	seccion_resultados_online.visible = online
	if not online:
		return
	for hijo in lista_resultados_online.get_children():
		hijo.queue_free()
	var finalizada: bool = not red.partida_en_curso
	lbl_resultados_online_estado.text = (
		"Comparación final de puntajes"
		if finalizada
		else "Esperando a que los demás terminen..."
	)
	lbl_resultados_online_estado.modulate = (
		Color(0.4, 1.0, 0.6)
		if finalizada
		else Color(1.0, 0.82, 0.35)
	)
	var ordenados: Array = red.lista_ordenada()
	for indice in range(ordenados.size()):
		var jugador: Dictionary = ordenados[indice]
		var es_ganador: bool = finalizada and indice == 0
		var nombre := str(jugador.get("nombre", "Jugador"))
		if int(jugador.get("id", -1)) == int(red._mi_id):
			nombre += " (tú)"
		var fila := Label.new()
		fila.text = "%s  %s  %s" % [
			"🏆" if es_ganador else "%d." % (indice + 1),
			nombre,
			RankingMgr.formatear_score(int(jugador.get("score", 0)))
		]
		fila.add_theme_font_size_override("font_size", 13)
		fila.modulate = Color(1.0, 0.82, 0.3) if es_ganador else Color(0.85, 0.9, 1.0)
		lista_resultados_online.add_child(fila)

func _enviar_puntaje_final(es_derrota: bool):
	if not replay_actual.is_empty():
		return
	if red != null and red.activo():
		red.enviar_puntaje(puntuacion, max_combo, calcular_accuracy())
		red.reportar_final_jugador()
	if es_derrota:
		if lbl_res_envio_global != null:
			lbl_res_envio_global.text = "Partida no completada: no se guarda en el ranking."
		return
	if _es_partida_practica():
		if lbl_res_envio_global != null:
			lbl_res_envio_global.text = "Partida de práctica: no se envía al ranking."
		return
	if perfil_manager == null or red == null:
		return
	if indice_mapa_sel < 0 or indice_mapa_sel >= biblioteca_mapas.size():
		return
	var mapa: Dictionary = biblioteca_mapas[indice_mapa_sel]
	var dificultades: Array = mapa.get("dificultades", [])
	if indice_dif_sel < 0 or indice_dif_sel >= dificultades.size():
		return
	var clave := _clave_global_dificultad(mapa, dificultades[indice_dif_sel])
	if clave.length() == 64:
		var replay_bytes := PackedByteArray()
		if grabacion_replay != null:
			if not grabacion_replay.error.is_empty():
				lbl_res_envio_global.text = "No se guardó la replay: %s" % grabacion_replay.error
				return
			var md5 := _calcular_hash_archivo_osu(
				str(mapa.get("ruta", "")), str(dificultades[indice_dif_sel].get("archivo", "")),
				HashingContext.HASH_MD5
			)
			var datos := {
				"format": 1, "map_sha256": clave, "map_md5": md5,
				"player": red.cuenta_nombre, "frames": grabacion_replay.fotogramas,
				"counts": [
					maxi(0, conteo_300 - conteo_geki - conteo_katu_300),
					maxi(0, conteo_100 - conteo_katu_100),
					conteo_50, conteo_geki, conteo_katu_300 + conteo_katu_100, conteo_miss
				],
				"score": puntuacion, "combo": max_combo,
				"perfect": conteo_miss == 0 and not replay_rompio_combo,
				"mods": _lista_mods_activos()
			}
			replay_bytes = ReplayMgr.codificar(datos)
			if md5.length() != 32 or replay_bytes.is_empty():
				lbl_res_envio_global.text = "No se pudo guardar la replay; puntuación no enviada."
				return
		else:
			lbl_res_envio_global.text = "No se grabó la replay; puntuación no enviada."
			return
		_clave_envio_resultado = clave
		lbl_res_envio_global.text = "Enviando puntuación y replay…"
		red.enviar_puntaje_global(
			clave,
			perfil_manager.id_activo,
			perfil_manager.nombre_activo(),
			puntuacion,
			calcular_accuracy(),
			max_combo,
			NetMgr.ENDPOINT_SALAS_PUBLICAS,
			_lista_mods_activos(),
			replay_bytes,
			es_derrota
		)

func _botones_fisicos_replay() -> int:
	var botones := 0
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		botones |= 1
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		botones |= 2
	if Input.is_key_pressed(skin_manager.tecla_juego_1):
		botones |= 4
	if Input.is_key_pressed(skin_manager.tecla_juego_2):
		botones |= 8
	return botones

func _grabar_fotograma_replay(tiempo: float, posicion_pantalla: Vector2) -> void:
	if grabacion_replay == null:
		return
	var posicion_canvas := get_viewport().get_canvas_transform().affine_inverse() * posicion_pantalla
	var posicion_mapa := (posicion_canvas - margen_campo) / escala_campo
	grabacion_replay.registrar(roundi(tiempo * 1000.0), posicion_mapa, botones_grabacion_replay)

func _grabar_evento_replay(event: InputEvent) -> void:
	if not jugando or grabacion_replay == null or pausa_activa or event.has_meta(META_EVENTO_GRABADO_REPLAY):
		return
	var posicion: Vector2 = entrada.posicion(0)
	if event is InputEventMouseMotion:
		if not entrada.cursor_automatico_activo:
			posicion = event.position
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if not entrada.cursor_automatico_activo:
			posicion = event.position
		var bit := 1 if event.button_index == MOUSE_BUTTON_LEFT else 2
		if event.pressed:
			botones_grabacion_replay |= bit
		else:
			botones_grabacion_replay &= ~bit
	elif event is InputEventKey and not event.echo:
		var tecla := EntradaMgr.codigo_tecla_evento(event)
		var bit := 0
		if tecla == skin_manager.tecla_juego_1:
			bit = 4
		elif tecla == skin_manager.tecla_juego_2:
			bit = 8
		if bit == 0:
			return
		if event.pressed:
			botones_grabacion_replay |= bit
		else:
			botones_grabacion_replay &= ~bit
	else:
		return
	event.set_meta(META_EVENTO_GRABADO_REPLAY, true)
	_grabar_fotograma_replay(_tiempo_juego_para_entrada(), posicion)

func _procesar_replay_hasta(tiempo: float) -> void:
	var frames: Array = replay_actual.get("frames", [])
	while indice_fotograma_replay < frames.size() and float(frames[indice_fotograma_replay][0]) <= tiempo * 1000.0:
		var frame: Array = frames[indice_fotograma_replay]
		indice_fotograma_replay += 1
		var tiempo_frame := float(frame[0]) / 1000.0
		var posicion_canvas := margen_campo + Vector2(float(frame[1]), float(frame[2])) * escala_campo
		var posicion_pantalla := get_viewport().get_canvas_transform() * posicion_canvas
		var botones := int(frame[3])
		entrada.posicion_replay = posicion_pantalla
		entrada.botones_replay = botones
		procesando_fotograma_replay = true
		tiempo_fotograma_replay = tiempo_frame
		_actualizar_notas(tiempo_frame)
		for bit in [1, 2, 4, 8]:
			if (botones & bit) == 0 or (botones_anteriores_replay & bit) != 0:
				continue
			var evento: InputEvent
			if bit <= 2:
				var clic := InputEventMouseButton.new()
				clic.button_index = MOUSE_BUTTON_LEFT if bit == 1 else MOUSE_BUTTON_RIGHT
				clic.position = posicion_pantalla
				clic.pressed = true
				evento = clic
			else:
				var tecla := InputEventKey.new()
				tecla.keycode = skin_manager.tecla_juego_1 if bit == 4 else skin_manager.tecla_juego_2
				tecla.pressed = true
				evento = tecla
			evento.set_meta(EntradaMgr.META_EVENTO_REPLAY, true)
			for indice in range(contenedor_notas.get_child_count() - 1, -1, -1):
				var nota = contenedor_notas.get_child(indice)
				if not nota.is_queued_for_deletion():
					nota._input(evento)
		botones_anteriores_replay = botones
		procesando_fotograma_replay = false
	_actualizar_notas(tiempo)

func _input(event):
	if jugando and grabacion_replay != null:
		_grabar_evento_replay(event)
	if entrada != null:
		entrada.registrar_evento_visual(event)
	if indice_tecla_captura < 0:
		return
	if panel_opciones == null or not panel_opciones.visible:
		_cancelar_captura_tecla()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var tecla = EntradaMgr.codigo_tecla_evento(event)
	if tecla == KEY_ESCAPE:
		_cancelar_captura_tecla()
		get_viewport().set_input_as_handled()
		return
	if tecla == KEY_NONE:
		return
	var otra_tecla = skin_manager.tecla_juego_2 if indice_tecla_captura == 0 else skin_manager.tecla_juego_1
	if tecla == otra_tecla or OS.get_keycode_string(tecla) == OS.get_keycode_string(otra_tecla):
		if lbl_estado_teclas != null:
			lbl_estado_teclas.text = "Esa tecla ya está asignada."
			lbl_estado_teclas.modulate = Color(1.0, 0.55, 0.4)
		get_viewport().set_input_as_handled()
		return
	_guardar_tecla_capturada(tecla)
	get_viewport().set_input_as_handled()

func _unhandled_input(event):
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_SPACE and _puede_saltar_intro():
		_saltar_intro()
		get_viewport().set_input_as_handled()
	elif (
		not es_movil() and event.keycode == KEY_F1
		and panel_selector != null and panel_selector.visible
		and not panel_opciones.visible and not ventana_osu.visible
		and not get_viewport().gui_get_focus_owner() is LineEdit
	):
		_alternar_panel_mods()
		get_viewport().set_input_as_handled()
	elif (
		not es_movil() and event.keycode in [KEY_ENTER, KEY_KP_ENTER]
		and panel_selector != null and panel_selector.visible
		and not _seleccionando_mapa_mj and not boton_jugar.disabled
		and not panel_opciones.visible and not panel_mods_selector.visible
		and not ventana_osu.visible and not get_viewport().gui_get_focus_owner() is LineEdit
	):
		_on_jugar_presionado()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		_manejar_atras()
		get_viewport().set_input_as_handled()

func _notification(que: int):
	if que == NOTIFICATION_WM_GO_BACK_REQUEST:
		_manejar_atras()
	elif que == NOTIFICATION_APPLICATION_FOCUS_OUT or que == NOTIFICATION_APPLICATION_PAUSED:
		if jugando and not pausa_activa and not derrota_pendiente and vida_actual > 0.0:
			_pausar_juego(true)
	elif que == NOTIFICATION_APPLICATION_FOCUS_IN or que == NOTIFICATION_APPLICATION_RESUMED:
		forzar_horizontal()
		call_deferred("_actualizar_estado_almacenamiento")
		if pausa_activa and pausa_por_foco:
			reanudar_juego()
		elif cursor_osu != null and not pausa_activa:
			cursor_osu.establecer_pausado(false)

func _manejar_atras():
	if jugando:
		alternar_pausa()
	elif panel_opciones != null and panel_opciones.visible:
		panel_opciones.visible = false
	elif panel_multijugador != null and panel_multijugador.visible:
		mostrar_menu_principal()
	elif panel_perfiles != null and panel_perfiles.visible:
		panel_perfiles.visible = false
	elif ventana_osu != null and ventana_osu.visible:
		ventana_osu.visible = false
	elif panel_mods_selector != null and panel_mods_selector.visible:
		panel_mods_selector.visible = false
	elif panel_selector != null and panel_selector.visible:
		_volver_desde_selector()

func calcular_area_4_3():
	var tam_pantalla = get_viewport_rect().size
	var alto_juego = tam_pantalla.y * 0.82
	var ancho_juego = alto_juego * (4.0 / 3.0)
	if ancho_juego > tam_pantalla.x * 0.90:
		ancho_juego = tam_pantalla.x * 0.90
		alto_juego = ancho_juego * (3.0 / 4.0)
	escala_campo = ancho_juego / 512.0
	margen_campo = (tam_pantalla - Vector2(ancho_juego, alto_juego)) / 2.0
	rect_campo = Rect2(margen_campo, Vector2(ancho_juego, alto_juego))
	ajustar_fondo_a_pantalla()
	ajustar_video_a_pantalla()
	queue_redraw()

func _draw():
	if jugando and (skin_manager == null or skin_manager.mostrar_borde_campo):
		draw_rect(rect_campo, Color(1, 1, 1, 0.18), false, 2.0)

func cargar_mapa_desde_osz(ruta: String, archivo_osu_interno: String) -> bool:
	tiempo_primer_objeto = 0.0
	error_carga_mapa = ""
	notas_pendientes.clear()
	tiempos_nightcore.clear()
	ultimo_pulso_nightcore = Vector2i(-1, -1)
	indice_nota_pendiente = 0
	periodos_descanso.clear()
	indice_proximo_evento_descanso = 0
	inicio_evento_descanso_actual = -1.0
	fin_evento_descanso_actual = -1.0
	ultimo_tiempo_evento_descanso = -1.0
	_ocultar_evento_descanso()
	periodos_sin_drenaje.clear()
	drenaje_hp_por_segundo = 0.0
	var zip = ZIPReader.new()
	if zip.open(ruta) != OK:
		error_carga_mapa = "No se pudo abrir el archivo .osz."
		return false
	if not zip.get_files().has(archivo_osu_interno):
		zip.close()
		error_carga_mapa = "El archivo de dificultad no está dentro del .osz."
		return false
	var texto_osu = zip.read_file(archivo_osu_interno).get_string_from_utf8()
	if texto_osu.is_empty():
		zip.close()
		error_carga_mapa = "El archivo de dificultad está vacío o dañado."
		return false
	var seccion = ""
	var cs: float = 4.0
	var ar: float = 5.0
	var tiene_ar := false
	var od: float = 5.0
	var hp: float = 5.0
	var slider_mult: float = 1.4
	var slider_tick_rate: float = 1.0
	var timing_points = []
	var num_combo: int = 0
	var idx_color: int = 0
	var combo_set_id: int = 0
	tiempo_primer_objeto = -1.0
	lead_in_mapa = 2.0
	
	for linea_cruda in texto_osu.split("\n"):
		var linea = linea_cruda.strip_edges()
		if linea == "" or linea.begins_with("//"):
			continue
		if linea.begins_with("[") and linea.ends_with("]"):
			seccion = linea
			continue
		if seccion == "[General]" and linea.begins_with("AudioLeadIn:"):
			lead_in_mapa = max(2.0, float(linea.split(":", true, 1)[1].strip_edges()) / 1000.0)
		elif seccion == "[Difficulty]":
			if linea.begins_with("CircleSize:"):
				cs = float(linea.split(":", true, 1)[1])
			elif linea.begins_with("ApproachRate:"):
				ar = float(linea.split(":", true, 1)[1])
				tiene_ar = true
			elif linea.begins_with("OverallDifficulty:"):
				od = float(linea.split(":", true, 1)[1])
			elif linea.begins_with("HPDrainRate:"):
				hp = float(linea.split(":", true, 1)[1])
			elif linea.begins_with("SliderMultiplier:"):
				slider_mult = float(linea.split(":", true, 1)[1])
			elif linea.begins_with("SliderTickRate:"):
				slider_tick_rate = clampf(float(linea.split(":", true, 1)[1]), 0.1, 10.0)
		elif seccion == "[TimingPoints]":
			var tp = linea.split(",")
			if tp.size() >= 2:
				var beat_len = float(tp[1])
				if beat_len != 0.0:
					timing_points.append([float(tp[0]) / 1000.0, beat_len])
					if beat_len > 0.0:
						tiempos_nightcore.append({
							"inicio": float(tp[0]) / 1000.0,
							"duracion": beat_len / 1000.0,
							"compas": clampi(int(tp[2]) if tp.size() > 2 else 4, 1, 16)
						})
		elif seccion == "[Events]":
			var evento = linea.split(",")
			if evento.size() >= 3 and evento[0] == "2":
				var inicio_descanso = evento[1].to_float() / 1000.0
				var fin_descanso = evento[2].to_float() / 1000.0
				if fin_descanso > inicio_descanso:
					periodos_descanso.append(Vector2(inicio_descanso, fin_descanso))
		elif seccion == "[HitObjects]":
			var partes = linea.split(",")
			if partes.size() >= 4:
				var x = float(partes[0])
				var y = float(partes[1])
				if mods_activos.has("HR"):
					y = 384.0 - y
				var tiempo_seg = float(partes[2]) / 1000.0
				if tiempo_primer_objeto < 0.0 or tiempo_seg < tiempo_primer_objeto:
					tiempo_primer_objeto = tiempo_seg
				var tipo = int(partes[3])
				if notas_pendientes.is_empty():
					num_combo = 1
				elif (tipo & 4) != 0:
					combo_set_id += 1
					num_combo = 1
					idx_color = (idx_color + 1 + ((tipo >> 4) & 7)) % colores_combo.size()
				else:
					num_combo += 1
				var es_slider = (tipo & 2) != 0
				var es_spinner = (tipo & 8) != 0 and not es_slider and (tipo & 1) == 0
				var dur_spinner = 1.0
				var pos_inicio = margen_campo + Vector2(x, y) * escala_campo
				if es_spinner:
					pos_inicio = margen_campo + Vector2(256.0, 192.0) * escala_campo
					if partes.size() >= 6:
						dur_spinner = max(0.25, (float(partes[5]) / 1000.0) - tiempo_seg)
				var puntos_locales = PackedVector2Array()
				var puntos_visuales = PackedVector2Array()
				var duracion = 0.0
				var reps = 1
				var tiempos_ticks = PackedFloat32Array()
				if es_slider and partes.size() >= 8:
					var puntos_crudos = [Vector2.ZERO]
					var curva_datos = partes[5].split("|")
					var tipo_curva = curva_datos[0]
					for i in range(1, curva_datos.size()):
						var coords = curva_datos[i].split(":")
						if coords.size() == 2:
							var punto_y := float(coords[1])
							if mods_activos.has("HR"):
								punto_y = 384.0 - punto_y
							var p_glob = margen_campo + Vector2(float(coords[0]), punto_y) * escala_campo
							puntos_crudos.append(p_glob - pos_inicio)
					reps = max(1, int(partes[6]))
					var largo_pixeles = float(partes[7]) * escala_campo
					var curva = construir_curva_slider(tipo_curva, puntos_crudos)
					puntos_locales = recortar_puntos_slider(curva, largo_pixeles)
					var curva_visual = construir_curva_slider_visual(tipo_curva, puntos_crudos)
					puntos_visuales = recortar_puntos_slider(curva_visual, largo_pixeles)
					var datos_tp = obtener_datos_timing(timing_points, tiempo_seg)
					duracion = max(0.05, (float(partes[7]) / (slider_mult * 100.0 * datos_tp[1])) * (datos_tp[0] / 1000.0) * reps)
					var beat_seg = max(0.05, (datos_tp[0] / 1000.0))
					var intervalo_tick = beat_seg / slider_tick_rate
					var duracion_tramo = duracion / float(reps)
					var ticks_tramo: Array[float] = []
					var tick_idx = 1
					while float(tick_idx) * intervalo_tick < duracion_tramo - 0.01:
						ticks_tramo.append(float(tick_idx) * intervalo_tick)
						tick_idx += 1
					for rep in range(reps):
						for indice_tick in range(ticks_tramo.size()):
							var tiempo_en_tramo := ticks_tramo[indice_tick]
							if rep % 2 == 1:
								tiempo_en_tramo = duracion_tramo - ticks_tramo[ticks_tramo.size() - 1 - indice_tick]
							var tiempo_tick = float(rep) * duracion_tramo + tiempo_en_tramo
							tiempos_ticks.append(tiempo_tick / duracion)
				notas_pendientes.append({
					"tiempo": tiempo_seg, "pos": pos_inicio, "combo": num_combo,
					"color": colores_combo[idx_color], "es_slider": es_slider,
					"puntos": puntos_locales, "puntos_visuales": puntos_visuales,
					"duracion": duracion, "repeticiones": reps,
					"velocidad_slider_osu": float(partes[7]) / (duracion / float(reps) * 1000.0) if es_slider and partes.size() >= 8 else 0.0,
					"ticks": tiempos_ticks.size(), "tiempos_ticks": tiempos_ticks,
					"es_spinner": es_spinner, "dur_spinner": dur_spinner,
					"combo_set_id": combo_set_id, "es_ultimo_objeto_combo": false
				})
	zip.close()
	tiempos_nightcore.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["inicio"]) < float(b["inicio"]))
	if tiempo_primer_objeto < 0.0:
		tiempo_primer_objeto = 0.0
	if notas_pendientes.is_empty():
		error_carga_mapa = "La dificultad no contiene objetos de juego."
		return false
	if not tiene_ar:
		ar = od
	if mods_activos.has("EZ"):
		cs *= 0.5
		ar *= 0.5
		od *= 0.5
		hp *= 0.5
	elif mods_activos.has("HR"):
		cs = minf(cs * 1.3, 10.0)
		ar = minf(ar * 1.4, 10.0)
		od = minf(od * 1.4, 10.0)
		hp = minf(hp * 1.4, 10.0)
	marcar_fin_combo_sets(notas_pendientes)
	radio_escalado = (54.4 - 4.48 * cs) * escala_campo
	total_objetos_mapa = notas_pendientes.size()
	tiempo_fin_ultima_nota = 0.0
	for n in notas_pendientes:
		var fin_n = float(n["tiempo"])
		if n["es_slider"]:
			fin_n += float(n["duracion"])
		elif n["es_spinner"]:
			fin_n += float(n["dur_spinner"])
		tiempo_fin_ultima_nota = maxf(tiempo_fin_ultima_nota, fin_n)
	_configurar_finalizacion_mapa()
	overall_difficulty = clampf(od, 0.0, 10.0)
	hp_drain_rate = clampf(hp, 0.0, 10.0)
	periodos_descanso.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	_preparar_drenaje_mapa()
	var drain_time = maxf(1.0, tiempo_fin_ultima_nota - tiempo_primer_objeto)
	var densidad = clampf(float(total_objetos_mapa) / drain_time * 8.0, 0.0, 16.0)
	multiplicador_dificultad = int(round((
		clampf(hp, 0.0, 10.0) + clampf(cs, 0.0, 10.0) + overall_difficulty + densidad
	) / 38.0 * 5.0))
	if ar < 5.0:
		tiempo_preempt = (1200.0 + 600.0 * (5.0 - ar) / 5.0) / 1000.0
	elif ar > 5.0:
		tiempo_preempt = (1200.0 - 750.0 * (ar - 5.0) / 5.0) / 1000.0
	else:
		tiempo_preempt = 1.2
	if follow_points != null:
		follow_points.configurar(notas_pendientes, tiempo_preempt, radio_escalado, escala_campo, skin_manager)
	return true

static func marcar_fin_combo_sets(notas: Array) -> void:
	var cantidades_por_combo: Dictionary = {}
	var indices_por_combo: Dictionary = {}
	for i in range(notas.size()):
		var combo_set_id = int(notas[i].get("combo_set_id", -1))
		var indice = int(indices_por_combo.get(combo_set_id, 0))
		notas[i]["combo_set_object_index"] = indice
		indices_por_combo[combo_set_id] = indice + 1
		cantidades_por_combo[combo_set_id] = int(cantidades_por_combo.get(combo_set_id, 0)) + 1
	for nota in notas:
		var combo_set_id = int(nota.get("combo_set_id", -1))
		nota["combo_set_size"] = int(cantidades_por_combo[combo_set_id])
		nota["es_ultimo_objeto_combo"] = (
			int(nota["combo_set_object_index"]) == int(nota["combo_set_size"]) - 1
		)

func construir_curva_slider(tipo: String, puntos: Array) -> PackedVector2Array:
	if puntos.size() < 2:
		return PackedVector2Array(puntos)
	if tipo == "L":
		return _limpiar_puntos_slider(PackedVector2Array(puntos))
	if tipo == "P" and puntos.size() == 3:
		var puntos_arco = evaluar_arco_circular(puntos[0], puntos[1], puntos[2], 0)
		return _limpiar_puntos_slider(puntos_arco)
	if tipo == "C":
		return _limpiar_puntos_slider(_construir_curva_catmull(puntos))
	var resultado = PackedVector2Array()
	var tramo = [puntos[0]]
	for i in range(1, puntos.size()):
		if puntos[i].distance_to(puntos[i - 1]) < 0.5:
			resultado.append_array(evaluar_bezier(tramo, _pasos_bezier_adaptativos(tramo)))
			tramo = [puntos[i]]
		else:
			tramo.append(puntos[i])
	resultado.append_array(evaluar_bezier(tramo, _pasos_bezier_adaptativos(tramo)))
	return _limpiar_puntos_slider(resultado)

func construir_curva_slider_visual(tipo: String, puntos: Array) -> PackedVector2Array:
	if puntos.size() < 2:
		return PackedVector2Array(puntos)
	if tipo == "L":
		return _compactar_puntos_slider_visual(PackedVector2Array(puntos))
	if tipo == "P" and puntos.size() == 3:
		return _compactar_puntos_slider_visual(
			_evaluar_arco_circular_visual(puntos[0], puntos[1], puntos[2])
		)
	if tipo == "C":
		return _compactar_puntos_slider_visual(_construir_curva_catmull(puntos))
	var resultado = PackedVector2Array()
	var tramo = [puntos[0]]
	for i in range(1, puntos.size()):
		if puntos[i].distance_to(puntos[i - 1]) < 0.5:
			resultado.append_array(_evaluar_bezier_visual(tramo))
			tramo = [puntos[i]]
		else:
			tramo.append(puntos[i])
	resultado.append_array(_evaluar_bezier_visual(tramo))
	return _compactar_puntos_slider_visual(resultado)

func _construir_curva_catmull(puntos: Array) -> PackedVector2Array:
	var resultado = PackedVector2Array()
	var tramo = [puntos[0]]
	for i in range(1, puntos.size()):
		if puntos[i].distance_to(puntos[i - 1]) < 0.5:
			if tramo.size() >= 2:
				resultado.append_array(_evaluar_catmull(tramo))
			tramo = [puntos[i]]
		else:
			tramo.append(puntos[i])
	if tramo.size() >= 2:
		resultado.append_array(_evaluar_catmull(tramo))
	return _compactar_puntos_slider_visual(resultado)

func _evaluar_catmull(ctrl: Array, detalle: int = 50) -> PackedVector2Array:
	if ctrl.size() < 2:
		return PackedVector2Array(ctrl)
	var resultado = PackedVector2Array()
	for i in range(ctrl.size() - 1):
		var v1: Vector2 = ctrl[i - 1] if i > 0 else ctrl[i]
		var v2: Vector2 = ctrl[i]
		var v3: Vector2 = ctrl[i + 1]
		var v4: Vector2 = ctrl[i + 2] if i < ctrl.size() - 2 else v3 + v3 - v2
		for paso in range(detalle + 1):
			if i > 0 and paso == 0:
				continue
			var t = float(paso) / float(detalle)
			var t2 = t * t
			var t3 = t2 * t
			resultado.append(0.5 * (
				2.0 * v2
				+ (-v1 + v3) * t
				+ (2.0 * v1 - 5.0 * v2 + 4.0 * v3 - v4) * t2
				+ (-v1 + 3.0 * v2 - 3.0 * v3 + v4) * t3
			))
	return resultado

func _compactar_puntos_slider_visual(puntos: PackedVector2Array) -> PackedVector2Array:
	if puntos.size() < 2:
		return puntos
	var resultado = PackedVector2Array([puntos[0]])
	for i in range(1, puntos.size()):
		if puntos[i].distance_squared_to(resultado[-1]) > 0.000001:
			resultado.append(puntos[i])
	return resultado

func _evaluar_bezier_visual(ctrl: Array) -> PackedVector2Array:
	if ctrl.size() < 3:
		return PackedVector2Array(ctrl)
	var resultado = PackedVector2Array()
	var pendientes: Array[Dictionary] = [{"puntos": ctrl.duplicate(), "profundidad": 0}]
	while not pendientes.is_empty():
		var tramo: Dictionary = pendientes.pop_back()
		var puntos_tramo: Array = tramo["puntos"]
		var profundidad: int = tramo["profundidad"]
		if profundidad >= 16 or not _bezier_visual_requiere_subdivision(puntos_tramo, 0.25):
			if resultado.is_empty():
				resultado.append(puntos_tramo[0])
			resultado.append(puntos_tramo[-1])
			continue
		var mitades = _subdividir_bezier(puntos_tramo)
		pendientes.append({"puntos": mitades[1], "profundidad": profundidad + 1})
		pendientes.append({"puntos": mitades[0], "profundidad": profundidad + 1})
	return resultado

func _bezier_visual_requiere_subdivision(ctrl: Array, tolerancia: float) -> bool:
	var inicio: Vector2 = ctrl[0]
	var final: Vector2 = ctrl[-1]
	var direccion = final - inicio
	var largo_cuadrado = direccion.length_squared()
	var tolerancia_cuadrado = tolerancia * tolerancia
	for i in range(1, ctrl.size() - 1):
		var progreso = 0.0
		if largo_cuadrado > 0.000001:
			progreso = clampf((ctrl[i] - inicio).dot(direccion) / largo_cuadrado, 0.0, 1.0)
		var proyeccion = inicio + direccion * progreso
		if ctrl[i].distance_squared_to(proyeccion) > tolerancia_cuadrado:
			return true
	return false

func _subdividir_bezier(ctrl: Array) -> Array:
	var niveles: Array = [ctrl.duplicate()]
	while niveles[-1].size() > 1:
		var anterior: Array = niveles[-1]
		var siguiente: Array = []
		for i in range(anterior.size() - 1):
			siguiente.append(anterior[i].lerp(anterior[i + 1], 0.5))
		niveles.append(siguiente)
	var izquierda: Array = []
	var derecha: Array = []
	for i in range(niveles.size()):
		izquierda.append(niveles[i][0])
		derecha.append(niveles[niveles.size() - i - 1][i])
	return [izquierda, derecha]

func _evaluar_arco_circular_visual(p0: Vector2, p1: Vector2, p2: Vector2) -> PackedVector2Array:
	var d = 2.0 * (p0.x * (p1.y - p2.y) + p1.x * (p2.y - p0.y) + p2.x * (p0.y - p1.y))
	if absf(d) < 0.001:
		return _evaluar_bezier_visual([p0, p1, p2])
	var p0_sq = p0.length_squared()
	var p1_sq = p1.length_squared()
	var p2_sq = p2.length_squared()
	var centro = Vector2(
		(p0_sq * (p1.y - p2.y) + p1_sq * (p2.y - p0.y) + p2_sq * (p0.y - p1.y)) / d,
		(p0_sq * (p2.x - p1.x) + p1_sq * (p0.x - p2.x) + p2_sq * (p1.x - p0.x)) / d
	)
	var radio_arco = centro.distance_to(p0)
	if radio_arco > 8000.0:
		return _evaluar_bezier_visual([p0, p1, p2])
	if radio_arco < 0.001:
		return PackedVector2Array([p0, p2])
	var angulo_inicio = (p0 - centro).angle()
	var angulo_final = (p2 - centro).angle()
	var cruz = (p1 - p0).cross(p2 - p0)
	var barrido = (
		fposmod(angulo_final - angulo_inicio, TAU)
		if cruz > 0.0
		else -fposmod(angulo_inicio - angulo_final, TAU)
	)
	var angulo_maximo = 2.0 * acos(clampf(1.0 - 0.1 / radio_arco, -1.0, 1.0))
	var pasos = clampi(ceili(absf(barrido) / maxf(angulo_maximo, 0.001)), 1, 2048)
	var resultado = PackedVector2Array()
	for paso in range(pasos + 1):
		var angulo = angulo_inicio + barrido * (float(paso) / float(pasos))
		resultado.append(centro + Vector2(cos(angulo), sin(angulo)) * radio_arco)
	return resultado

func _pasos_bezier_adaptativos(ctrl: Array) -> int:
	var largo = 0.0
	for i in range(1, ctrl.size()):
		largo += ctrl[i - 1].distance_to(ctrl[i])
	return clampi(int(largo / 5.0), 16, 64)

func _limpiar_puntos_slider(puntos: PackedVector2Array, distancia_minima: float = 2.0) -> PackedVector2Array:
	if puntos.size() <= 2:
		return puntos
	var limpio = PackedVector2Array()
	limpio.append(puntos[0])
	for i in range(1, puntos.size() - 1):
		if puntos[i].distance_to(limpio[limpio.size() - 1]) >= distancia_minima:
			limpio.append(puntos[i])
	var ultimo = puntos[puntos.size() - 1]
	if ultimo.distance_to(limpio[limpio.size() - 1]) >= minf(distancia_minima, 0.5) or limpio.size() == 1:
		limpio.append(ultimo)
	return limpio

func evaluar_arco_circular(p0: Vector2, p1: Vector2, p2: Vector2, pasos: int) -> PackedVector2Array:
	var d = 2.0 * (p0.x * (p1.y - p2.y) + p1.x * (p2.y - p0.y) + p2.x * (p0.y - p1.y))
	if abs(d) < 0.001:
		return evaluar_bezier([p0, p1, p2], _pasos_bezier_adaptativos([p0, p1, p2]))
	var p0_sq = p0.length_squared()
	var p1_sq = p1.length_squared()
	var p2_sq = p2.length_squared()
	var ux = (p0_sq * (p1.y - p2.y) + p1_sq * (p2.y - p0.y) + p2_sq * (p0.y - p1.y)) / d
	var uy = (p0_sq * (p2.x - p1.x) + p1_sq * (p0.x - p2.x) + p2_sq * (p1.x - p0.x)) / d
	var centro = Vector2(ux, uy)
	var rad = centro.distance_to(p0)
	if rad > 8000.0:
		return evaluar_bezier([p0, p1, p2], _pasos_bezier_adaptativos([p0, p1, p2]))
	var a0 = (p0 - centro).angle()
	var a2 = (p2 - centro).angle()
	var cruz = (p1 - p0).cross(p2 - p0)
	var barrido = fposmod(a2 - a0, TAU) if cruz > 0.0 else -fposmod(a0 - a2, TAU)
	var pasos_reales = pasos
	if pasos_reales <= 0:
		pasos_reales = clampi(int(abs(barrido) * rad / 4.0), 20, 72)
	var salida = PackedVector2Array()
	for s in range(pasos_reales + 1):
		var ang = a0 + barrido * (float(s) / float(pasos_reales))
		salida.append(centro + Vector2(cos(ang), sin(ang)) * rad)
	return salida

func evaluar_bezier(ctrl: Array, pasos: int) -> PackedVector2Array:
	var salida = PackedVector2Array()
	if ctrl.size() == 1:
		salida.append(ctrl[0])
		return salida
	for s in range(pasos + 1):
		var t = float(s) / float(pasos)
		var temp = ctrl.duplicate()
		var n = temp.size()
		for r in range(1, n):
			for i in range(n - r):
				temp[i] = temp[i].lerp(temp[i + 1], t)
		salida.append(temp[0])
	return salida

func obtener_datos_timing(tps: Array, t_seg: float) -> Array:
	var beat_actual = 500.0
	var sv_actual = 1.0
	for tp in tps:
		if tp[0] <= t_seg:
			if tp[1] > 0.0:
				beat_actual = tp[1]
				sv_actual = 1.0
			else:
				sv_actual = clamp(-100.0 / tp[1], 0.1, 10.0)
		else:
			break
	return [beat_actual, sv_actual]

func recortar_puntos_slider(puntos: PackedVector2Array, largo_max: float) -> PackedVector2Array:
	var resultado = PackedVector2Array()
	if puntos.is_empty():
		return resultado
	resultado.append(puntos[0])
	if largo_max <= 0.0:
		return resultado
	var acumulado = 0.0
	for i in range(1, puntos.size()):
		var seg = puntos[i - 1].distance_to(puntos[i])
		if acumulado + seg >= largo_max:
			var resto = largo_max - acumulado
			var f = resto / max(seg, 0.001)
			resultado.append(puntos[i - 1].lerp(puntos[i], f))
			return resultado
		resultado.append(puntos[i])
		acumulado += seg
	var faltante = largo_max - acumulado
	if faltante > 0.001:
		var tangente = Vector2.RIGHT
		if resultado.size() >= 2:
			var ultimo_segmento = resultado[resultado.size() - 1] - resultado[resultado.size() - 2]
			if ultimo_segmento.length_squared() > 0.0001:
				tangente = ultimo_segmento.normalized()
		resultado.append(resultado[resultado.size() - 1] + tangente * faltante)
	return resultado

func sincronizar_video(tiempo: float):
	if not video_activo:
		return
	var vp = _reproductor_video_actual()
	if vp == null or vp.stream == null:
		return
	if not vp.is_playing():
		return
	var pos_video = vp.stream_position
	if absf(pos_video - tiempo) > 0.35:
		vp.stream_position = clampf(tiempo, 0.0, vp.get_stream_length())

func calcular_accuracy() -> float:
	var total = conteo_300 + conteo_100 + conteo_50 + conteo_miss
	if total <= 0:
		return 0.0
	return float(300 * conteo_300 + 100 * conteo_100 + 50 * conteo_50) / float(300 * total)

static func calcular_score_hit_v1(valor_hit: int, combo_antes: int, dificultad: float) -> int:
	if valor_hit <= 0:
		return 0
	var multiplicador_combo = maxi(combo_antes - 1, 0)
	return int(round(float(valor_hit) * (1.0 + float(multiplicador_combo) * dificultad / 25.0)))

func _enviar_puntaje_red(delta: float):
	if red == null or not red.activo():
		return
	_mj_ultimo_envio += delta
	if _mj_ultimo_envio < 0.25:
		return
	_mj_ultimo_envio = 0.0
	var acc = calcular_accuracy()
	if puntuacion == _mj_ultimo_score and max_combo == _mj_ultimo_combo and is_equal_approx(acc, _mj_ultima_acc):
		return
	_mj_ultimo_score = puntuacion
	_mj_ultimo_combo = max_combo
	_mj_ultima_acc = acc
	red.enviar_puntaje(puntuacion, max_combo, acc)

func _on_slider_tick(_pos: Vector2, nota: Node2D, es_cabeza: bool, es_bono: bool):
	if es_cabeza:
		nota.set("combo_antes_slider", combo_actual)
	combo_actual += 1
	max_combo = maxi(max_combo, combo_actual)
	_cambiar_vida(3.0 if es_cabeza else (2.0 if es_bono else 1.5))
	reproducir_hitsound()

func _on_spinner_bonus(puntos: int):
	_agregar_puntuacion(puntos)
	_cambiar_vida(1.0 if puntos >= 1000 else 0.85)

func _on_slider_bonus(puntos: int):
	_agregar_puntuacion(puntos)

func _agregar_puntuacion(puntos: int):
	puntuacion += int(round(float(maxi(0, puntos)) * _multiplicador_mods()))

func _on_slider_combo_break(es_cabeza: bool, es_cola: bool):
	if not es_cola and reproductor_miss != null:
		reproductor_miss.play()
	replay_rompio_combo = true
	combo_actual = 0
	if mods_activos.has("PF") and jugando:
		_fallar_por_perfect()
		return
	if es_cola:
		return
	if mods_activos.has("SD") and jugando:
		_cambiar_vida(-1000.0)
		return
	var perdida = _valor_segun_hp(3.0, 12.5, 20.0) if es_cabeza else _valor_segun_hp(2.0, 7.5, 14.0)
	_cambiar_vida(-perdida)

func _on_spinner_iniciado(nota: Node2D):
	nota.set("combo_antes_spinner", combo_actual)

func _on_spinner_limpiado():
	_cambiar_vida(5.0)

func _cambiar_vida(cambio: float):
	vida_actual = clampf(vida_actual + cambio, 0.0, 100.0)
	if (mods_activos.has("NF") or _es_partida_practica()) and jugando:
		vida_actual = maxf(1.0, vida_actual)
	if vida_actual <= 0.0 and _intentar_reanimacion_online():
		return
	_actualizar_barra_vida()
	if vida_actual <= 0.0 and jugando and not partida_terminada and not derrota_pendiente:
		derrota_pendiente = true
		call_deferred("_iniciar_derrota")


func _intentar_reanimacion_online() -> bool:
	if (
		vida_actual > 0.0
		or not jugando
		or red == null
		or not red.activo()
		or _reanimacion_online_usada
		or mods_activos.has("SD") or mods_activos.has("PF")
	):
		return false
	_reanimacion_online_usada = true
	vida_actual = 100.0
	_actualizar_barra_vida()
	_mostrar_aviso_revivir()
	return true


func _mostrar_aviso_revivir() -> void:
	var aviso := Label.new()
	aviso.name = "AvisoRevivirOnline"
	aviso.text = "¡REANIMADO!  ·  VIDA RESTAURADA"
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aviso.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	aviso.set_anchors_preset(Control.PRESET_CENTER_TOP)
	aviso.offset_left = -260
	aviso.offset_top = 72
	aviso.offset_right = 260
	aviso.offset_bottom = 116
	aviso.add_theme_font_size_override("font_size", 22)
	aviso.modulate = Color(0.45, 1.0, 0.72)
	aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa_ui.add_child(aviso)
	var tween := create_tween().bind_node(aviso)
	tween.tween_interval(1.0)
	tween.tween_property(aviso, "modulate:a", 0.0, 0.5)
	tween.tween_callback(aviso.queue_free)

func _valor_segun_hp(hp_0: float, hp_5: float, hp_10: float) -> float:
	var hp = clampf(hp_drain_rate, 0.0, 10.0)
	if hp <= 5.0:
		return lerpf(hp_0, hp_5, hp / 5.0)
	return lerpf(hp_5, hp_10, (hp - 5.0) / 5.0)

func _preparar_drenaje_mapa():
	periodos_sin_drenaje.clear()
	for descanso in periodos_descanso:
		var inicio_sin_drenaje = 0.0
		var fin_sin_drenaje = tiempo_fin_ultima_nota
		for nota in notas_pendientes:
			var inicio_nota = float(nota["tiempo"])
			var fin_nota = inicio_nota
			if nota["es_slider"]:
				fin_nota += float(nota["duracion"])
			elif nota["es_spinner"]:
				fin_nota += float(nota["dur_spinner"])
			if fin_nota <= descanso.x:
				inicio_sin_drenaje = maxf(inicio_sin_drenaje, fin_nota)
			if inicio_nota >= descanso.y:
				fin_sin_drenaje = minf(fin_sin_drenaje, inicio_nota)
		if fin_sin_drenaje > inicio_sin_drenaje:
			periodos_sin_drenaje.append(Vector2(inicio_sin_drenaje, fin_sin_drenaje))
	periodos_sin_drenaje.sort_custom(func(a, b): return a.x < b.x)
	drenaje_hp_por_segundo = _calcular_drenaje_hp_por_segundo(_crear_eventos_salud_perfecta())

func _crear_eventos_salud_perfecta() -> Array[Dictionary]:
	var eventos: Array[Dictionary] = []
	for nota in notas_pendientes:
		var inicio = float(nota["tiempo"])
		if nota["es_slider"]:
			var duracion = float(nota["duracion"])
			_agregar_evento_salud(eventos, inicio, 3.0)
			for progreso_tick in nota["tiempos_ticks"]:
				_agregar_evento_salud(eventos, inicio + duracion * float(progreso_tick), 1.5)
			var repeticiones = int(nota["repeticiones"])
			for repeticion in range(maxi(0, repeticiones - 1)):
				var progreso_repeticion = float(repeticion + 1) / float(repeticiones)
				_agregar_evento_salud(eventos, inicio + duracion * progreso_repeticion, 2.0)
			_agregar_evento_salud(eventos, inicio + duracion, 2.0)
		elif nota["es_spinner"]:
			var duracion = float(nota["dur_spinner"])
			# Spinner tick bonuses are optional and excluded from osu!'s drain-rate simulation.
			_agregar_evento_salud(eventos, inicio + duracion, 8.0)
		else:
			_agregar_evento_salud(eventos, inicio, 3.0)
	eventos.sort_custom(func(a, b): return float(a["tiempo"]) < float(b["tiempo"]))
	return eventos

func _agregar_evento_salud(eventos: Array[Dictionary], tiempo: float, cambio: float):
	eventos.append({"tiempo": tiempo, "cambio": cambio})

func _calcular_drenaje_hp_por_segundo(eventos: Array[Dictionary]) -> float:
	if eventos.size() <= 1:
		return 0.0
	var salud_minima_objetivo = _valor_segun_hp(99.0, 90.0, 40.0)
	var inferior = 0.0
	var superior = 1.0
	while superior < 100000.0 and _simular_salud_minima(eventos, superior) > salud_minima_objetivo:
		superior *= 2.0
	if _simular_salud_minima(eventos, superior) > salud_minima_objetivo:
		return 0.0
	for _iteracion in range(36):
		var medio = (inferior + superior) * 0.5
		if _simular_salud_minima(eventos, medio) > salud_minima_objetivo:
			inferior = medio
		else:
			superior = medio
	return (inferior + superior) * 0.5

func _simular_salud_minima(eventos: Array[Dictionary], drenaje: float) -> float:
	var salud = 100.0
	var salud_minima = 100.0
	var tiempo_anterior = float(eventos[0]["tiempo"]) if not eventos.is_empty() else 0.0
	for evento in eventos:
		var tiempo_evento = float(evento["tiempo"])
		salud -= _duracion_con_drenaje(tiempo_anterior, tiempo_evento) * drenaje
		salud_minima = minf(salud_minima, salud)
		salud = minf(100.0, salud + float(evento["cambio"]))
		tiempo_anterior = tiempo_evento
	return salud_minima

func _duracion_con_drenaje(inicio: float, fin: float) -> float:
	var cursor := inicio
	var duracion := 0.0
	for periodo in periodos_sin_drenaje:
		if periodo.y <= cursor:
			continue
		if periodo.x >= fin:
			break
		duracion += maxf(0.0, minf(periodo.x, fin) - cursor)
		cursor = maxf(cursor, periodo.y)
		if cursor >= fin:
			return duracion
	return duracion + maxf(0.0, fin - cursor)

func _aplicar_drenaje_pasivo(delta: float, tiempo: float):
	if (
		not jugando
		or not musica_iniciada
		or pausa_activa
		or partida_terminada
		or tiempo <= tiempo_primer_objeto
	):
		return
	var inicio := maxf(tiempo - delta, tiempo_primer_objeto)
	var fin := minf(tiempo, tiempo_fin_ultima_nota)
	if fin > inicio:
		_cambiar_vida(-drenaje_hp_por_segundo * _duracion_con_drenaje(inicio, fin))

func _esta_en_break(tiempo: float) -> bool:
	if not periodos_sin_drenaje.is_empty():
		for periodo in periodos_sin_drenaje:
			if tiempo >= periodo.x and tiempo < periodo.y:
				return true
		return false
	for periodo in periodos_descanso:
		if tiempo >= periodo.x and tiempo < periodo.y:
			return true
	return false

func _actualizar_evento_descanso(tiempo: float):
	if (
		ultimo_tiempo_evento_descanso >= 0.0
		and tiempo < ultimo_tiempo_evento_descanso - 0.5
	):
		_ocultar_evento_descanso()
		indice_proximo_evento_descanso = 0
		while (
			indice_proximo_evento_descanso < periodos_descanso.size()
			and periodos_descanso[indice_proximo_evento_descanso].y <= tiempo
		):
			indice_proximo_evento_descanso += 1
	ultimo_tiempo_evento_descanso = tiempo

	if tipo_evento_descanso != "":
		if tiempo < fin_evento_descanso_actual:
			_actualizar_opacidad_evento_descanso(
				maxf(0.0, tiempo - inicio_evento_descanso_actual)
			)
			return
		_ocultar_evento_descanso()

	while indice_proximo_evento_descanso < periodos_descanso.size():
		var periodo := periodos_descanso[indice_proximo_evento_descanso]
		if tiempo < periodo.x:
			break
		indice_proximo_evento_descanso += 1
		if (
			periodo.y - periodo.x < DURACION_MINIMA_BREAK_SELECTION
			or tiempo >= periodo.y
			or tiempo >= periodo.x + DURACION_EVENTO_BREAK_SELECTION
		):
			continue
		var tipo := "pass" if vida_actual > 50.0 else "fail" if vida_actual < 50.0 else ""
		if tipo.is_empty():
			continue
		inicio_evento_descanso_actual = periodo.x
		fin_evento_descanso_actual = periodo.x + DURACION_EVENTO_BREAK_SELECTION
		_mostrar_evento_descanso(tipo)
		_actualizar_opacidad_evento_descanso(tiempo - periodo.x)
		return

	_ocultar_evento_descanso()

func _actualizar_opacidad_evento_descanso(tiempo_desde_inicio: float):
	if contenedor_evento_descanso == null or not contenedor_evento_descanso.visible:
		return
	var inicio_fade := DURACION_EVENTO_BREAK_SELECTION - DURACION_FADE_EVENTO_BREAK_SELECTION
	contenedor_evento_descanso.modulate.a = (
		1.0
		if tiempo_desde_inicio <= inicio_fade
		else 1.0 - (
			(tiempo_desde_inicio - inicio_fade) / DURACION_FADE_EVENTO_BREAK_SELECTION
		)
	)

func _mostrar_evento_descanso(tipo: String):
	if contenedor_evento_descanso == null or img_evento_descanso == null:
		return
	if tipo.is_empty():
		_ocultar_evento_descanso()
		return
	tipo_evento_descanso = tipo
	var datos_textura := _obtener_datos_textura_skin("section-" + tipo)
	if datos_textura.get("tex") == null:
		datos_textura = _obtener_datos_textura_skin("selection-" + tipo)
	var textura_skin := datos_textura.get("tex") as Texture2D
	var textura_default := TEXTURA_SELECTION_PASS_DEFAULT if tipo == "pass" else TEXTURA_SELECTION_FAIL_DEFAULT
	var textura := textura_skin if textura_skin != null else textura_default
	img_evento_descanso.texture = textura
	var escala_hd := 0.5 if textura_skin != null and datos_textura.get("hd", false) else 1.0
	var tamano := textura.get_size() * escala_hd
	var tamano_maximo := Vector2(280.0, 200.0) if textura_skin != null else Vector2(160.0, 135.0)
	var escala_ajuste := minf(
		1.0,
		minf(tamano_maximo.x / maxf(tamano.x, 1.0), tamano_maximo.y / maxf(tamano.y, 1.0))
	)
	tamano *= escala_ajuste
	img_evento_descanso.offset_left = -tamano.x * 0.5
	img_evento_descanso.offset_right = tamano.x * 0.5
	img_evento_descanso.offset_top = 0.0
	img_evento_descanso.offset_bottom = tamano.y
	img_evento_descanso.visible = true
	lbl_estado_evento_descanso.text = "PASSED" if tipo == "pass" else "FAILED"
	var color_estado := Color(1.0, 0.28, 0.46) if tipo == "pass" else Color(1.0, 0.34, 0.38)
	lbl_estado_evento_descanso.add_theme_color_override("font_color", color_estado)
	for marca in marcas_evento_descanso:
		marca.text = "✓" if tipo == "pass" else "×"
		marca.add_theme_color_override(
			"font_color",
			Color(0.26, 0.82, 0.35) if tipo == "pass" else Color(1.0, 0.32, 0.38)
		)
	contenedor_evento_descanso.modulate.a = 1.0
	panel_evento_descanso.visible = textura_skin == null
	contenedor_evento_descanso.visible = true

func _ocultar_evento_descanso():
	tipo_evento_descanso = ""
	inicio_evento_descanso_actual = -1.0
	fin_evento_descanso_actual = -1.0
	if contenedor_evento_descanso != null:
		contenedor_evento_descanso.visible = false
		contenedor_evento_descanso.modulate.a = 1.0

func _actualizar_barra_vida():
	if barra_vida == null:
		return
	barra_vida.value = vida_hud_mostrada
	if _obtener_textura_skin("scorebar-colour") == null:
		barra_vida.modulate = _color_default_barra_vida(vida_hud_mostrada)
	elif vida_hud_mostrada <= 20.0:
		barra_vida.modulate = Color(1.0, 0.42, 0.42)
	elif vida_hud_mostrada < 40.0:
		var intensidad = 1.0 - (vida_hud_mostrada - 20.0) / 20.0
		barra_vida.modulate = Color.WHITE.lerp(Color(0.52, 0.52, 0.52), intensidad)
	else:
		barra_vida.modulate = Color.WHITE
	_actualizar_posicion_marcador_vida()

func _animar_barra_vida(delta: float):
	if barra_vida == null or is_equal_approx(vida_hud_mostrada, vida_actual):
		return
	var factor = 1.0 - exp(-SUAVIZADO_VIDA_HUD * maxf(delta, 0.0))
	vida_hud_mostrada = lerpf(vida_hud_mostrada, vida_actual, factor)
	if absf(vida_hud_mostrada - vida_actual) < 0.01:
		vida_hud_mostrada = vida_actual
	_actualizar_barra_vida()

func _aplicar_skin_barra_vida():
	if barra_vida == null or fondo_barra_vida == null or skin_manager == null:
		return
	var datos_fondo = _obtener_datos_textura_skin("scorebar-bg")
	var datos_relleno = _obtener_datos_textura_skin("scorebar-colour")
	var datos_marcador = _datos_marcador_barra_vida()
	var textura_fondo := datos_fondo.get("tex") as Texture2D
	var textura_relleno := datos_relleno.get("tex") as Texture2D
	var textura_marcador := datos_marcador.get("tex") as Texture2D
	var escala_relleno := 0.5 if datos_relleno.get("hd", false) else 1.0
	var textura_marcador_principal := _obtener_textura_skin("scorebar-marker")
	var tiene_marcador_principal = _textura_scorebar_valida(textura_marcador_principal)
	var tiene_fondo = _textura_scorebar_valida(textura_fondo)
	var margen_x := 12.0 if tiene_marcador_principal else 5.0
	var margen_y := 12.0 if tiene_marcador_principal else 16.0
	var ancho_maximo := maxf(1.0, minf(420.0, get_viewport_rect().size.x * 0.38))

	if textura_relleno != null:
		var tamano_fuente = textura_relleno.get_size() * escala_relleno
		var tamano_relleno = Vector2(
			ancho_maximo,
			clampf(tamano_fuente.y, 8.0, 20.0)
		)
		ancho_relleno_vida = tamano_relleno.x
		barra_vida.texture_progress = _ajustar_textura_scorebar(textura_relleno, tamano_relleno)
		barra_vida.size = tamano_relleno
	else:
		ancho_relleno_vida = minf(300.0, ancho_maximo)
		var tamano_relleno = Vector2(ancho_relleno_vida, 8.0)
		barra_vida.texture_progress = _ajustar_textura_scorebar(
			textura_solida_hud,
			tamano_relleno
		)
		barra_vida.size = tamano_relleno

	offset_relleno_vida = Vector2(margen_x, margen_y)
	barra_vida.position = offset_relleno_vida
	barra_vida.texture_under = null

	if pista_barra_vida != null:
		pista_barra_vida.position = Vector2(
			maxf(0.0, offset_relleno_vida.x - 4.0),
			maxf(0.0, offset_relleno_vida.y - 4.0)
		)
		pista_barra_vida.size = Vector2(
			ancho_relleno_vida + 8.0,
			barra_vida.size.y + 8.0
		)
		var estilo_pista := StyleBoxFlat.new()
		estilo_pista.bg_color = Color(0.035, 0.055, 0.08, 0.34)
		estilo_pista.border_color = Color(
			skin_manager.color_menu_glow.r,
			skin_manager.color_menu_glow.g,
			skin_manager.color_menu_glow.b,
			0.34
		)
		estilo_pista.set_border_width_all(1)
		estilo_pista.set_corner_radius_all(8)
		estilo_pista.shadow_color = Color(0.0, 0.0, 0.0, 0.16)
		estilo_pista.shadow_size = 3
		pista_barra_vida.add_theme_stylebox_override("panel", estilo_pista)
		pista_barra_vida.visible = not tiene_fondo

	if tiene_fondo:
		fondo_barra_vida.texture = textura_fondo
		fondo_barra_vida.modulate = Color.WHITE
		fondo_barra_vida.visible = true
		fondo_barra_vida.size = Vector2(
			offset_relleno_vida.x + ancho_relleno_vida + 5.0,
			offset_relleno_vida.y + barra_vida.size.y + 5.0
		)
	else:
		fondo_barra_vida.texture = null
		fondo_barra_vida.visible = false
		fondo_barra_vida.size = Vector2.ZERO

	if marcador_barra_vida != null:
		marcador_barra_vida.texture = textura_marcador
		if _textura_scorebar_valida(textura_marcador):
			var escala_marcador := 0.5 if datos_marcador.get("hd", false) else 1.0
			var tamano_marcador = textura_marcador.get_size() * escala_marcador
			var factor_marcador = minf(1.0, minf(32.0 / tamano_marcador.x, 32.0 / tamano_marcador.y))
			marcador_barra_vida.size = tamano_marcador * factor_marcador
		marcador_barra_vida.visible = _textura_scorebar_valida(textura_marcador)
	_actualizar_barra_vida()

func _textura_scorebar_valida(textura: Texture2D) -> bool:
	return textura != null and textura.get_width() > 1 and textura.get_height() > 1

func _ajustar_textura_scorebar(textura: Texture2D, tamano: Vector2) -> Texture2D:
	var tamano_entero = Vector2i(maxi(1, roundi(tamano.x)), maxi(1, roundi(tamano.y)))
	if textura.get_size() == Vector2(tamano_entero):
		return textura
	var imagen = textura.get_image()
	if imagen == null:
		push_error("No se pudo ajustar la textura scorebar-colour al tamaño compacto")
		return textura_solida_hud
	imagen.resize(tamano_entero.x, tamano_entero.y, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(imagen)

func _color_default_barra_vida(vida: float) -> Color:
	var proporcion = clampf(vida / 100.0, 0.0, 1.0)
	if proporcion <= 0.5:
		return Color(1.0, 0.22, 0.18).lerp(Color(1.0, 0.78, 0.15), proporcion * 2.0)
	return Color(1.0, 0.78, 0.15).lerp(Color(0.36, 0.95, 0.48), (proporcion - 0.5) * 2.0)

func _actualizar_posicion_marcador_vida():
	if marcador_barra_vida == null:
		return
	var datos_marcador = _datos_marcador_barra_vida()
	var textura_marcador := datos_marcador.get("tex") as Texture2D
	if not _textura_scorebar_valida(textura_marcador):
		marcador_barra_vida.visible = false
		return
	if marcador_barra_vida.texture != textura_marcador:
		marcador_barra_vida.texture = textura_marcador
		var escala = 0.5 if datos_marcador.get("hd", false) else 1.0
		var tamano_marcador = textura_marcador.get_size() * escala
		var factor_marcador = minf(1.0, minf(32.0 / tamano_marcador.x, 32.0 / tamano_marcador.y))
		marcador_barra_vida.size = tamano_marcador * factor_marcador
	marcador_barra_vida.visible = true
	var fraccion = clampf(vida_hud_mostrada / 100.0, 0.0, 1.0)
	marcador_barra_vida.position = Vector2(
		offset_relleno_vida.x + ancho_relleno_vida * fraccion - marcador_barra_vida.size.x * 0.5,
		offset_relleno_vida.y + (barra_vida.size.y - marcador_barra_vida.size.y) * 0.5
	)
	if _textura_scorebar_valida(_obtener_textura_skin("scorebar-marker")):
		marcador_barra_vida.modulate.a = 0.0 if vida_hud_mostrada <= 20.0 else 1.0
	else:
		marcador_barra_vida.modulate = Color.WHITE

func _datos_marcador_barra_vida() -> Dictionary:
	var marcador = _obtener_datos_textura_skin("scorebar-marker")
	if _textura_scorebar_valida(marcador.get("tex") as Texture2D):
		return marcador
	if vida_hud_mostrada <= 20.0:
		marcador = _obtener_datos_textura_skin("scorebar-kidanger2")
		if _textura_scorebar_valida(marcador.get("tex") as Texture2D):
			return marcador
	if vida_hud_mostrada <= 50.0:
		marcador = _obtener_datos_textura_skin("scorebar-kidanger")
		if _textura_scorebar_valida(marcador.get("tex") as Texture2D):
			return marcador
	marcador = _obtener_datos_textura_skin("scorebar-ki")
	return marcador if _textura_scorebar_valida(marcador.get("tex") as Texture2D) else {}

func _aplicar_skin_panel_pausa():
	if skin_manager == null or panel_pausa == null:
		return
	var textura_fondo = _obtener_textura_skin("pause-overlay")
	var datos_continuar = _obtener_datos_textura_skin("pause-continue")
	var datos_reintentar = _obtener_datos_textura_skin("pause-retry")
	var datos_salir = _obtener_datos_textura_skin("pause-back")
	var textura_continuar = datos_continuar.get("tex") as Texture2D
	var textura_reintentar = datos_reintentar.get("tex") as Texture2D
	var textura_salir = datos_salir.get("tex") as Texture2D
	skin_pausa_activa = (
		textura_continuar != null
		and textura_reintentar != null
		and textura_salir != null
	)
	var mostrar_fondo_skin = skin_pausa_activa and textura_fondo != null
	fondo_pausa_skin.texture = textura_fondo
	fondo_pausa_skin.visible = mostrar_fondo_skin
	fondo_pausa_respaldo.visible = not mostrar_fondo_skin
	titulo_pausa.visible = not skin_pausa_activa
	lbl_mapa_pausa.visible = not skin_pausa_activa
	panel_visual_pausa.custom_minimum_size = Vector2(450, 390) if not skin_pausa_activa else Vector2(0, 0)
	panel_visual_pausa.add_theme_stylebox_override(
		"panel",
		estilo_panel_pausa_respaldo if not skin_pausa_activa else StyleBoxEmpty.new()
	)
	var margen_pausa = contenido_pausa.get_parent() as MarginContainer
	if margen_pausa != null:
		var margen_horizontal = 0 if skin_pausa_activa else 24
		var margen_vertical = 0 if skin_pausa_activa else 22
		margen_pausa.add_theme_constant_override("margin_left", margen_horizontal)
		margen_pausa.add_theme_constant_override("margin_right", margen_horizontal)
		margen_pausa.add_theme_constant_override("margin_top", margen_vertical)
		margen_pausa.add_theme_constant_override("margin_bottom", margen_vertical)
	contenido_pausa.alignment = BoxContainer.ALIGNMENT_BEGIN if not skin_pausa_activa else BoxContainer.ALIGNMENT_CENTER
	_aplicar_textura_boton_pausa(btn_pausa_reanudar, datos_continuar, "Reanudar (Esc)")
	_aplicar_textura_boton_pausa(btn_pausa_reintentar, datos_reintentar, "Reintentar")
	_aplicar_textura_boton_pausa(btn_pausa_salir, datos_salir, "Salir a selección de mapas")

func _aplicar_textura_boton_pausa(boton: Button, datos: Dictionary, texto_respaldo: String):
	if boton == null:
		return
	var textura = datos.get("tex") as Texture2D
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		if not skin_pausa_activa or textura == null:
			boton.remove_theme_stylebox_override(estado)
		else:
			var estilo = StyleBoxTexture.new()
			estilo.texture = textura
			boton.add_theme_stylebox_override(estado, estilo)
	boton.text = "" if skin_pausa_activa else texto_respaldo
	boton.tooltip_text = texto_respaldo if skin_pausa_activa else ""
	if skin_pausa_activa and textura != null:
		var escala_hd = 0.5 if datos.get("hd", false) else 1.0
		var tamano = textura.get_size() * escala_hd
		if _textura_boton_es_franja_horizontal(textura):
			var ancho = get_viewport_rect().size.x
			var escala = ancho / tamano.x
			boton.custom_minimum_size = Vector2(ancho, tamano.y * escala)
			boton.size_flags_horizontal = Control.SIZE_FILL
		else:
			var escala = minf(1.0, minf(320.0 / tamano.x, 80.0 / tamano.y))
			boton.custom_minimum_size = tamano * escala
			boton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	else:
		boton.custom_minimum_size = Vector2(0, 42)
		boton.size_flags_horizontal = Control.SIZE_FILL

func _aplicar_skin_panel_resultados(es_derrota: bool):
	if skin_manager == null or fondo_resultados_skin == null:
		return
	var textura_fondo := _obtener_textura_skin("fail-background") if es_derrota else null
	var usar_fondo_skin = textura_fondo != null
	if panel_visual_resultados != null:
		panel_visual_resultados.add_theme_stylebox_override(
			"panel",
			crear_estilo_tarjeta(Color(0.055, 0.065, 0.095, 0.97), Color(0.35, 0.78, 1.0, 0.72))
		)
	fondo_resultados_skin.texture = textura_fondo
	fondo_resultados_skin.visible = usar_fondo_skin
	fondo_resultados_sombra.visible = not usar_fondo_skin
	if img_res_titulo_skin != null:
		img_res_titulo_skin.texture = _obtener_textura_skin("ranking-title")
		img_res_titulo_skin.visible = img_res_titulo_skin.texture != null
	if lbl_res_etiqueta != null:
		lbl_res_etiqueta.visible = img_res_titulo_skin == null or not img_res_titulo_skin.visible
	if img_res_rango != null and lbl_res_rango != null:
		var rango_actual = lbl_res_rango.text.to_upper()
		var clave_rango = "ranking-x" if rango_actual == "SS" else "ranking-" + rango_actual.to_lower()
		img_res_rango.texture = _obtener_textura_skin(clave_rango)
		img_res_rango.visible = img_res_rango.texture != null
		lbl_res_rango.visible = not img_res_rango.visible
	if img_res_accuracy_skin != null:
		img_res_accuracy_skin.texture = _obtener_textura_skin("ranking-accuracy")
		img_res_accuracy_skin.visible = img_res_accuracy_skin.texture != null
		if lbl_res_accuracy_titulo != null:
			lbl_res_accuracy_titulo.visible = not img_res_accuracy_skin.visible
	if img_res_combo_skin != null:
		img_res_combo_skin.texture = _obtener_textura_skin("ranking-maxcombo")
		img_res_combo_skin.visible = img_res_combo_skin.texture != null
		if lbl_res_combo_titulo != null:
			lbl_res_combo_titulo.visible = not img_res_combo_skin.visible
	var claves_hits = ["ranking-300", "ranking-100", "ranking-50", "ranking-300g", "ranking-100k", "ranking-miss"]
	var claves_hits_respaldo = ["hit300", "hit100", "hit50", "hit300g", "hit100k", "hit0"]
	for i in range(img_res_hits.size()):
		var textura_hit = _obtener_textura_skin(claves_hits[i])
		if textura_hit == null and i == 4:
			textura_hit = _obtener_textura_skin("ranking-300k")
		if textura_hit == null:
			textura_hit = _obtener_textura_skin(claves_hits_respaldo[i])
		if textura_hit == null and i == 4:
			textura_hit = _obtener_textura_skin("hit300k")
		img_res_hits[i].texture = textura_hit
		img_res_hits[i].visible = textura_hit != null
		img_res_hits[i].modulate = (
			Color(0.35, 0.85, 1.0) if i == 3
			else Color(0.4, 1.0, 0.65) if i == 4
			else Color.WHITE
		)
	if seccion_ranking_resultados != null:
		seccion_ranking_resultados.visible = not es_derrota
	if btn_res_ranking != null:
		btn_res_ranking.visible = not es_derrota
	if centro_resultados != null:
		centro_resultados.visible = not usar_fondo_skin
	if acciones_fallo_skin != null:
		acciones_fallo_skin.visible = usar_fondo_skin
	_configurar_boton_resultados(
		btn_res_reintentar,
		"REINTENTAR",
		Color(0.12, 0.39, 0.63)
	)
	_configurar_boton_resultados(
		btn_res_ranking,
		"RANKING",
		Color(0.16, 0.22, 0.33)
	)
	_configurar_boton_resultados(
		btn_res_volver,
		"ATRÁS",
		Color(0.16, 0.22, 0.33)
	)
	if usar_fondo_skin:
		_aplicar_textura_boton_resultados(
			btn_fallo_skin_reintentar,
			_obtener_datos_textura_skin("pause-retry"),
			"↻  Reintentar"
		)
		_aplicar_textura_boton_resultados(
			btn_fallo_skin_volver,
			_obtener_datos_textura_skin("pause-back"),
			"←  Volver"
		)
		_posicionar_boton_fallo_skin(btn_fallo_skin_reintentar, 0.52)
		_posicionar_boton_fallo_skin(btn_fallo_skin_volver, 0.64)

func _configurar_boton_resultados(boton: Button, texto: String, color_fondo: Color):
	if boton == null:
		return
	boton.text = texto
	boton.tooltip_text = ""
	boton.custom_minimum_size = Vector2(0, 46)
	boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boton.add_theme_font_size_override("font_size", 15)
	boton.add_theme_color_override("font_color", Color.WHITE)
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		var estilo = StyleBoxFlat.new()
		estilo.bg_color = color_fondo
		if estado == "hover":
			estilo.bg_color = color_fondo.lightened(0.16)
		elif estado == "pressed":
			estilo.bg_color = color_fondo.darkened(0.18)
		elif estado == "disabled":
			estilo.bg_color = color_fondo.darkened(0.4)
		estilo.border_color = color_fondo.lightened(0.28)
		estilo.set_border_width_all(1)
		estilo.set_corner_radius_all(4)
		estilo.set_content_margin_all(8)
		boton.add_theme_stylebox_override(estado, estilo)

func _posicionar_boton_fallo_skin(boton: Button, ancla_y: float):
	if boton == null:
		return
	var estilo = boton.get_theme_stylebox("normal") as StyleBoxTexture
	var textura = estilo.texture if estilo != null else null
	if _textura_boton_es_franja_horizontal(textura):
		var ancho = get_viewport_rect().size.x
		var escala = ancho / float(textura.get_width())
		var alto = textura.get_height() * escala
		boton.anchor_left = 0.0
		boton.anchor_right = 1.0
		boton.anchor_top = ancla_y
		boton.anchor_bottom = ancla_y
		boton.offset_left = 0.0
		boton.offset_right = 0.0
		boton.offset_top = -alto * 0.5
		boton.offset_bottom = alto * 0.5
		boton.custom_minimum_size = Vector2(0.0, alto)
		return
	var tamano = boton.custom_minimum_size
	if tamano.x <= 0.0 or tamano.y <= 0.0:
		tamano = Vector2(220.0, 42.0)
	boton.anchor_left = 0.5
	boton.anchor_right = 0.5
	boton.anchor_top = ancla_y
	boton.anchor_bottom = ancla_y
	boton.offset_left = -tamano.x * 0.5
	boton.offset_right = tamano.x * 0.5
	boton.offset_top = -tamano.y * 0.5
	boton.offset_bottom = tamano.y * 0.5

func _textura_boton_es_franja_horizontal(textura: Texture2D) -> bool:
	return (
		textura != null
		and textura.get_width() > 640
		and textura.get_width() / float(textura.get_height()) > 8.0
	)

func _aplicar_textura_boton_resultados(boton: Button, datos: Dictionary, texto_respaldo: String):
	if boton == null:
		return
	var textura = datos.get("tex") as Texture2D
	for estado in ["normal", "hover", "pressed", "disabled", "focus"]:
		if textura == null:
			boton.remove_theme_stylebox_override(estado)
		else:
			var estilo = StyleBoxTexture.new()
			estilo.texture = textura
			boton.add_theme_stylebox_override(estado, estilo)
	boton.text = "" if textura != null else texto_respaldo
	boton.tooltip_text = texto_respaldo if textura != null else ""
	if textura != null:
		var escala = 0.5 if datos.get("hd", false) else 1.0
		var tamano = textura.get_size() * escala
		var factor = minf(240.0 / tamano.x, 62.0 / tamano.y)
		boton.custom_minimum_size = tamano * factor
		boton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	else:
		boton.custom_minimum_size = Vector2(0, 42)
		boton.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _obtener_textura_skin(clave: String) -> Texture2D:
	return _obtener_datos_textura_skin(clave).get("tex") as Texture2D

func _obtener_datos_textura_skin(clave: String) -> Dictionary:
	var datos = skin_manager.obtener_textura(clave) if skin_manager != null else null
	if datos is Dictionary:
		return datos
	return {}

func _actualizar_vida_por_resultado(texto: String):
	match texto:
		"300": _cambiar_vida(3.0)
		"100": _cambiar_vida(1.1)
		"50": _cambiar_vida(0.2)
		_: _cambiar_vida(-_valor_segun_hp(3.0, 12.5, 20.0))

func _on_nota_resuelta(
	puntos: int,
	texto: String,
	pos: Vector2,
	combo_antes: int,
	es_slider: bool,
	nota: Node2D = null
):
	if puntos < 300 and mods_activos.has("PF") and jugando:
		_fallar_por_perfect()
	elif puntos <= 0 and mods_activos.has("SD") and jugando:
		_cambiar_vida(-1000.0)
	elif not es_slider:
		_actualizar_vida_por_resultado(texto)
	var variante_combo = ""
	if nota != null and nota.combo_set_id >= 0:
		var combo_set_id = nota.combo_set_id
		var estado_combo: Dictionary = resultados_por_combo_set.get(combo_set_id, {})
		var resultados: Dictionary = estado_combo.get("resultados", {})
		resultados[nota.combo_set_object_index] = puntos
		estado_combo["resultados"] = resultados
		var tamano_combo = maxi(1, nota.combo_set_size)
		if resultados.size() >= tamano_combo:
			var resultados_ordenados: Array = []
			for i in range(tamano_combo):
				resultados_ordenados.append(int(resultados.get(i, 0)))
			variante_combo = RankingMgr.calcular_variante_combo(resultados_ordenados, true)
			resultados_por_combo_set.erase(combo_set_id)
		else:
			resultados_por_combo_set[combo_set_id] = estado_combo
	var combo_score = combo_antes if combo_antes >= 0 else combo_actual
	if puntos > 0:
		_agregar_puntuacion(
			calcular_score_hit_v1(puntos, combo_score, multiplicador_dificultad)
		)
		if not es_slider:
			combo_actual += 1
			max_combo = maxi(max_combo, combo_actual)
		if not es_slider:
			reproducir_hitsound()
	else:
		combo_actual = 0
		if reproductor_miss != null:
			reproductor_miss.play()
	
	match texto:
		"300": conteo_300 += 1
		"100": conteo_100 += 1
		"50": conteo_50 += 1
		_: conteo_miss += 1
	match variante_combo:
		"GEKI": conteo_geki += 1
		"KATU_300": conteo_katu_300 += 1
		"KATU_100": conteo_katu_100 += 1
	var variante_visual = variante_combo if nota != null and nota.es_ultimo_objeto_combo else ""
	var texto_visual = texto
	var clave_hit = "hit" + ("0" if texto == "MISS" else texto)
	var claves_hit_alternas: Array[String] = []
	match variante_visual:
		"GEKI":
			texto_visual = "激"
			clave_hit = "hit300g"
			claves_hit_alternas = ["ranking-300g"]
		"KATU_300":
			texto_visual = "喝"
			clave_hit = "hit300k"
			claves_hit_alternas = ["hit100k", "ranking-300k", "ranking-100k"]
		"KATU_100":
			texto_visual = "喝"
			clave_hit = "hit100k"
			claves_hit_alternas = ["hit300k", "ranking-100k", "ranking-300k"]
	var tex_hit = skin_manager.obtener_textura(clave_hit) if skin_manager != null else null
	if skin_manager != null:
		for clave_alterna in claves_hit_alternas:
			if tex_hit != null:
				break
			tex_hit = skin_manager.obtener_textura(clave_alterna)
	var color_indicador = Color.WHITE
	var es_textura_indicador_fallback = false
	if variante_visual == "GEKI":
		color_indicador = Color(0.35, 0.85, 1.0)
	elif variante_visual.begins_with("KATU"):
		color_indicador = Color(0.4, 1.0, 0.65)
	if tex_hit == null and variante_visual == "GEKI":
		tex_hit = {"tex": TEXTURA_INDICADOR_GEKI, "hd": false}
		es_textura_indicador_fallback = true
	elif tex_hit == null and variante_visual.begins_with("KATU"):
		tex_hit = {"tex": TEXTURA_INDICADOR_KATU, "hd": false}
		es_textura_indicador_fallback = true
	if tex_hit != null:
		var sp = Sprite2D.new()
		sp.name = "IndicadorMiss" if texto == "MISS" else "IndicadorAcierto"
		sp.z_index = 10
		sp.texture = tex_hit["tex"]
		sp.position = pos
		sp.modulate = color_indicador
		var mult_hd = 0.5 if tex_hit["hd"] else 1.0
		var factor_escala = 0.24 if es_textura_indicador_fallback else (1.6 if texto == "MISS" else 0.85)
		var esc_base = (radio_escalado / 59.0) * mult_hd * factor_escala
		sp.scale = Vector2(esc_base * 0.7, esc_base * 0.7)
		add_child(sp)
		var tw_sp = create_tween()
		tw_sp.tween_property(sp, "scale", Vector2(esc_base * 1.1, esc_base * 1.1), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_sp.tween_property(sp, "modulate:a", 0.0, 0.6 if texto == "MISS" else 0.28)
		tw_sp.tween_callback(sp.queue_free)
		return
		
	var lbl = Label.new()
	lbl.name = "IndicadorMiss" if texto == "MISS" else "IndicadorAcierto"
	lbl.z_index = 10
	lbl.text = texto_visual
	lbl.position = pos - Vector2(15, 15)
	if variante_visual == "GEKI":
		lbl.modulate = Color(0.35, 0.85, 1.0)
		lbl.add_theme_font_size_override("font_size", 16)
	elif variante_visual.begins_with("KATU"):
		lbl.modulate = Color(0.4, 1.0, 0.65)
		lbl.add_theme_font_size_override("font_size", 16)
	elif texto == "300":
		lbl.modulate = Color(0.3, 0.9, 1.0)
	elif texto == "100":
		lbl.modulate = Color(0.3, 1.0, 0.4)
	elif texto == "50":
		lbl.modulate = Color(1.0, 0.8, 0.2)
	else:
		lbl.modulate = Color(1.0, 0.25, 0.25)
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_constant_override("outline_size", 3)
		lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(lbl)
	var tween = create_tween()
	var duracion_indicador := 0.7 if texto == "MISS" else 0.4
	tween.tween_property(lbl, "position:y", lbl.position.y - 25.0, duracion_indicador)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, duracion_indicador)
	tween.tween_callback(lbl.queue_free)

func _configurar_finalizacion_mapa():
	tiempo_fin_audio_mapa = 0.0
	esperar_fin_medios_natural = false
	continuar_media_en_resultados = false
	var stream: AudioStream = $AudioStreamPlayer.stream
	if stream != null:
		var duracion_audio = stream.get_length()
		if duracion_audio > 0.0:
			tiempo_fin_audio_mapa = _tiempo_mapa_desde_audio(duracion_audio)
			var fin_medios_mapa = tiempo_fin_audio_mapa
			var duracion_medios = duracion_audio
			var reproductor_video = _reproductor_video_actual()
			if video_activo and reproductor_video != null and reproductor_video.stream != null:
				var duracion_video = reproductor_video.get_stream_length()
				if duracion_video > 0.0:
					fin_medios_mapa = maxf(fin_medios_mapa, duracion_video)
					duracion_medios = maxf(duracion_medios, duracion_video)
			var tiempo_restante = fin_medios_mapa - tiempo_fin_ultima_nota
			var umbral_medios_cercano = minf(
				duracion_medios * FRACCION_AUDIO_CERCANA_AL_FINAL,
				UMBRAL_MAXIMO_AUDIO_CERCANO_AL_FINAL
			)
			if tiempo_restante >= 0.0 and tiempo_restante <= umbral_medios_cercano:
				esperar_fin_medios_natural = true
				tiempo_fin_mapa = fin_medios_mapa
				return
			if tiempo_restante > umbral_medios_cercano:
				continuar_media_en_resultados = true
				tiempo_fin_mapa = tiempo_fin_ultima_nota + ESPERA_RESULTADOS_TRAS_ULTIMA_NOTA
				return
	tiempo_fin_mapa = tiempo_fin_ultima_nota + ESPERA_RESULTADOS_TRAS_ULTIMA_NOTA

func _debe_finalizar_mapa(
	tiempo: float,
	audio_terminado: bool = false,
	video_terminado: bool = true
) -> bool:
	var sin_notas = (
		contenedor_notas.get_child_count() == 0
		and indice_nota_pendiente >= notas_pendientes.size()
	)
	if not sin_notas:
		return false
	var tiempo_actual = maxf(tiempo_jugado_seg, tiempo)
	if esperar_fin_medios_natural:
		return audio_terminado and video_terminado and tiempo_actual >= tiempo_fin_mapa - 0.1
	return tiempo_actual >= tiempo_fin_mapa

var _fps_mostrado: int = -1
var _hud_score_prev: int = -1
var _hud_acc_prev: float = -1.0
var _hud_seg_prev: int = -1
var _hud_combo_prev: int = -1

func _process(delta):
	if _aspecto_video_nativo_pendiente and video_activo:
		_tiempo_reintento_aspecto_video += delta
		if _tiempo_reintento_aspecto_video >= 0.1:
			_tiempo_reintento_aspecto_video = 0.0
			_aplicar_modo_aspecto_video()
	if lbl_fps != null and lbl_fps.visible:
		_tiempo_actualizacion_fps_ui += delta
		if _tiempo_actualizacion_fps_ui >= INTERVALO_ACTUALIZACION_FPS_UI:
			_tiempo_actualizacion_fps_ui = 0.0
			var fps = Engine.get_frames_per_second()
			if fps != _fps_mostrado:
				_fps_mostrado = fps
				lbl_fps.text = "%d FPS" % fps
				lbl_fps.modulate = Color(0.4, 1.0, 0.5) if fps >= 55 else Color(1.0, 0.8, 0.2)

	_animar_barra_vida(delta)
	if pausa_activa:
		_ocultar_evento_descanso()
		if hud_juego != null:
			_actualizar_indicadores_entrada()
		return
	
	if not jugando:
		_ocultar_evento_descanso()
		if btn_saltar_intro != null:
			btn_saltar_intro.visible = false
		if panel_menu_principal != null and panel_menu_principal.visible and lbl_logo_titulo != null:
			var pulso = 0.88 + 0.12 * sin(Time.get_ticks_msec() * 0.004)
			lbl_logo_titulo.modulate = color_acento_selector.lightened(0.18 + (1.0 - pulso) * 0.12)
		var mostrando_resultados = panel_resultados != null and panel_resultados.visible
		var mostrando_derrota = panel_derrota != null and panel_derrota.visible
		if (
			not preview_menu_pausado
			and $AudioStreamPlayer.stream != null
			and not $AudioStreamPlayer.playing
			and not mostrando_resultados
			and not mostrando_derrota
			and not partida_terminada
		):
			if retomar_preview:
				retomar_preview = false
			else:
				$AudioStreamPlayer.play(tiempo_preview_seg)
		return
		
	var tiempo: float = 0.0
	btn_saltar_intro.visible = _puede_saltar_intro()
	if not musica_iniciada:
		tiempo_espera -= delta
		lbl_preparate.visible = true
		if tiempo_espera > 0.0:
			lbl_preparate.text = "%d" % int(ceil(tiempo_espera))
		else:
			lbl_preparate.text = "¡YA!"
		lbl_preparate.modulate.a = clamp(tiempo_espera / 0.4, 0.0, 1.0)
		if tiempo_espera <= 0.0:
			musica_iniciada = true
			lbl_preparate.visible = false
			$AudioStreamPlayer.play(0.0)
			if _video_espera_audio:
				var reproductor_video = _reproductor_video_actual()
				if reproductor_video != null:
					reproductor_video.paused = false
				_video_espera_audio = false
			tiempo = 0.0
		else:
			tiempo = -tiempo_espera * _velocidad_mapa()
	else:
		if $AudioStreamPlayer.playing:
			tiempo = $AudioStreamPlayer.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * _velocidad_mapa()
			tiempo = max(0.0, tiempo)
			# En multijugador se corrige la deriva contra el reloj compartido para
			# que los golpes y sliders coincidan en ambos lados.
			if red != null and red.activo() and _mj_tiempo_inicio_ms > 0:
				var inicio_local := _mj_tiempo_inicio_ms
				if not red.es_host:
					inicio_local = red.reloj_local_desde_host(_mj_tiempo_inicio_ms)
				var esperado = (float(Time.get_ticks_msec()) - float(inicio_local)) / 1000.0 * _velocidad_mapa()
				if esperado > 0.0:
					var deriva = esperado - tiempo
					if abs(deriva) > 0.12:
						tiempo = esperado
						$AudioStreamPlayer.seek(esperado)
			tiempo = _tiempo_mapa_desde_audio(tiempo)
		else:
			tiempo = tiempo_jugado_seg + delta * _velocidad_mapa()
			if red != null and red.activo() and _mj_tiempo_inicio_ms > 0:
				var inicio_local := _mj_tiempo_inicio_ms
				if not red.es_host:
					inicio_local = red.reloj_local_desde_host(_mj_tiempo_inicio_ms)
				var esperado = (float(Time.get_ticks_msec()) - float(inicio_local)) / 1000.0 * _velocidad_mapa()
				if esperado > 0.0:
					tiempo = maxf(tiempo, _tiempo_mapa_desde_audio(esperado))

	_tiempo_entrada_ultimo_frame = tiempo
	_tiempo_entrada_ultimo_usec = Time.get_ticks_usec()
	if follow_points != null:
		follow_points.actualizar(tiempo)
	_actualizar_nightcore(tiempo)
	_aplicar_drenaje_pasivo(delta * _velocidad_mapa(), tiempo)
	_actualizar_evento_descanso(tiempo)
	if vida_actual <= 0.0:
		_iniciar_derrota()
		return
		
	if hud_juego != null:
		hud_juego.visible = true
		_actualizar_indicadores_entrada()
		if puntuacion != _hud_score_prev:
			_hud_score_prev = puntuacion
			lbl_hud_score.text = RankingMgr.formatear_score(puntuacion)
		var acc_actual = calcular_accuracy()
		if not is_equal_approx(acc_actual, _hud_acc_prev):
			_hud_acc_prev = acc_actual
			lbl_hud_acc.text = "%.2f%%" % (acc_actual * 100.0)
		var seg_actual = int(max(0.0, tiempo))
		if seg_actual != _hud_seg_prev:
			_hud_seg_prev = seg_actual
			lbl_hud_tiempo.text = "%s / %s" % [RankingMgr.formatear_tiempo(max(0.0, tiempo)), RankingMgr.formatear_tiempo(tiempo_fin_mapa)]
		if combo_actual != _hud_combo_prev:
			_hud_combo_prev = combo_actual
			if combo_actual >= 2:
				lbl_hud_combo.text = "%dx" % combo_actual
				lbl_hud_combo.modulate = colores_combo[mini((combo_actual / 25) % colores_combo.size(), colores_combo.size() - 1)]
			else:
				lbl_hud_combo.text = ""
	
	if musica_iniciada:
		tiempo_jugado_seg = max(tiempo_jugado_seg, tiempo)
		sincronizar_video(tiempo)
		_enviar_puntaje_red(delta)
	
	if red != null and red.activo():
		_mj_ultimo_refresco_hud += delta
		if _mj_ultimo_refresco_hud >= 0.2:
			_mj_ultimo_refresco_hud = 0.0
			_refrescar_hud_multijugador()

	if not replay_actual.is_empty():
		_procesar_replay_hasta(tiempo)
	else:
		_actualizar_posicion_autopilot(tiempo)
		if grabacion_replay != null:
			_grabar_fotograma_replay(tiempo, entrada.posicion(0))
	
	if musica_iniciada and not partida_terminada:
		var audio_terminado = not $AudioStreamPlayer.playing and not $AudioStreamPlayer.stream_paused
		var video_terminado = true
		if esperar_fin_medios_natural and video_activo:
			var reproductor_video = _reproductor_video_actual()
			video_terminado = (
				reproductor_video == null
				or reproductor_video.stream == null
				or not reproductor_video.is_playing()
			)
		if _debe_finalizar_mapa(tiempo, audio_terminado, video_terminado):
			terminar_partida()
			return
	if replay_actual.is_empty():
		_actualizar_notas(tiempo)
	_actualizar_flashlight()

func _actualizar_notas(tiempo: float) -> void:
	while (
		indice_nota_pendiente < notas_pendientes.size()
		and tiempo >= notas_pendientes[indice_nota_pendiente]["tiempo"] - tiempo_preempt
	):
		var datos = notas_pendientes[indice_nota_pendiente]
		notas_pendientes[indice_nota_pendiente] = {}
		indice_nota_pendiente += 1
		var nueva_nota = escena_nota.instantiate()
		nueva_nota.proveedor_tiempo_entrada = Callable(self, "_tiempo_juego_para_entrada")
		if grabacion_replay != null:
			nueva_nota.registrar_entrada_replay = Callable(self, "_grabar_evento_replay")
		nueva_nota.tiempo_objetivo = datos["tiempo"]
		nueva_nota.tiempo_aparicion = tiempo_preempt
		nueva_nota.position = datos["pos"]
		nueva_nota.radio = radio_escalado
		nueva_nota.numero_combo = datos["combo"]
		nueva_nota.color_combo = datos["color"]
		nueva_nota.es_slider = datos["es_slider"]
		nueva_nota.puntos_slider = datos["puntos"]
		nueva_nota.puntos_slider_visual = datos.get("puntos_visuales", PackedVector2Array())
		nueva_nota.duracion_slider = datos["duracion"]
		nueva_nota.velocidad_slider_osu = float(datos.get("velocidad_slider_osu", 0.0))
		nueva_nota.repeticiones = datos["repeticiones"]
		nueva_nota.total_ticks_slider = int(datos.get("ticks", 1))
		nueva_nota.tiempos_ticks_slider = datos.get("tiempos_ticks", PackedFloat32Array())
		nueva_nota.es_spinner = datos["es_spinner"]
		nueva_nota.duracion_spinner = datos["dur_spinner"]
		nueva_nota.combo_set_id = int(datos.get("combo_set_id", -1))
		nueva_nota.combo_set_object_index = int(datos.get("combo_set_object_index", 0))
		nueva_nota.combo_set_size = int(datos.get("combo_set_size", 1))
		nueva_nota.es_ultimo_objeto_combo = bool(datos.get("es_ultimo_objeto_combo", false))
		nueva_nota.overall_difficulty = overall_difficulty
		nueva_nota.velocidad_mapa = _velocidad_mapa()
		nueva_nota.mod_hidden = mod_hidden_activo
		nueva_nota.mod_relax = mods_activos.has("RX")
		nueva_nota.mod_spinner_automatico = mods_activos.has("SO") or mods_activos.has("AP")
		nueva_nota.rotaciones_spinner_requeridas = NotaScript.calcular_rotaciones_spinner(
			nueva_nota.duracion_spinner / _velocidad_mapa(), overall_difficulty)
		nueva_nota.nota_resuelta.connect(_on_nota_resuelta.bind(nueva_nota))
		nueva_nota.desfase_golpe.connect(_registrar_desfase_golpe)
		nueva_nota.slider_tick.connect(_on_slider_tick)
		nueva_nota.spinner_bonus.connect(_on_spinner_bonus)
		nueva_nota.slider_bonus.connect(_on_slider_bonus)
		nueva_nota.slider_combo_break.connect(_on_slider_combo_break)
		nueva_nota.spinner_iniciado.connect(_on_spinner_iniciado)
		nueva_nota.spinner_limpiado.connect(_on_spinner_limpiado)
		contenedor_notas.add_child(nueva_nota)
		contenedor_notas.move_child(nueva_nota, 0)
		
	for indice_nota in range(contenedor_notas.get_child_count()):
		contenedor_notas.get_child(indice_nota).actualizar(tiempo)
	if mods_activos.has("RX"):
		for indice_nota in range(contenedor_notas.get_child_count() - 1, -1, -1):
			contenedor_notas.get_child(indice_nota).intentar_golpe_relax(tiempo)

func _es_partida_practica() -> bool:
	return mods_activos.has("RX") or mods_activos.has("AP")

func _fallar_por_perfect() -> void:
	if derrota_pendiente:
		return
	if (red != null and red.activo()) or not replay_actual.is_empty():
		_cambiar_vida(-1000.0)
		return
	derrota_pendiente = true
	jugando = false
	$AudioStreamPlayer.stop()
	call_deferred("_on_jugar_presionado")

func _actualizar_posicion_autopilot(tiempo: float) -> void:
	entrada.cursor_automatico_activo = mods_activos.has("AP")
	if not entrada.cursor_automatico_activo:
		return
	var objetivo: Node2D
	for nota in contenedor_notas.get_children():
		if nota.finalizado:
			continue
		if nota.es_slider and nota.cabeza_resuelta and tiempo <= nota.tiempo_objetivo + nota.duracion_slider:
			objetivo = nota
			break
		if not nota.cabeza_resuelta and (objetivo == null or nota.tiempo_objetivo < objetivo.tiempo_objetivo):
			objetivo = nota
	var posicion := margen_campo + Vector2(256.0, 192.0) * escala_campo
	var id_objetivo := 0
	var tiempo_objetivo := tiempo
	var siguiendo := false
	if objetivo != null:
		id_objetivo = objetivo.get_instance_id()
		tiempo_objetivo = objetivo.tiempo_objetivo
		posicion = objetivo.global_position
		if objetivo.es_slider and objetivo.cabeza_resuelta and objetivo.duracion_slider > 0.0:
			var progreso: float = clampf((tiempo - objetivo.tiempo_objetivo) / objetivo.duracion_slider, 0.0, 1.0)
			posicion += objetivo.obtener_posicion_slider_progreso(progreso)
			siguiendo = true
		elif objetivo.es_spinner and tiempo >= objetivo.tiempo_objetivo and tiempo <= objetivo.tiempo_objetivo + objetivo.duracion_spinner:
			var angulo: float = (tiempo - objetivo.tiempo_objetivo) / _velocidad_mapa() * TAU * 286.48 / 60.0
			posicion += Vector2.from_angle(angulo) * 80.0 * escala_campo
			siguiendo = true
	elif indice_nota_pendiente < notas_pendientes.size():
		posicion = notas_pendientes[indice_nota_pendiente]["pos"]
		tiempo_objetivo = float(notas_pendientes[indice_nota_pendiente]["tiempo"])
		id_objetivo = -indice_nota_pendiente - 1
	if autopilot_objetivo_id == 0:
		autopilot_posicion = posicion
		autopilot_objetivo_id = id_objetivo
	elif id_objetivo != autopilot_objetivo_id:
		autopilot_inicio = autopilot_posicion
		autopilot_tiempo_inicio = tiempo
		var ventana_50 := maxf(0.0, (200.0 - 10.0 * overall_difficulty) / 1000.0)
		autopilot_duracion = minf(0.18 * _velocidad_mapa(), maxf(0.0, tiempo_objetivo - ventana_50 - tiempo))
		autopilot_objetivo_id = id_objetivo
	if siguiendo or autopilot_duracion <= 0.0:
		autopilot_posicion = posicion
	else:
		var progreso := clampf((tiempo - autopilot_tiempo_inicio) / autopilot_duracion, 0.0, 1.0)
		autopilot_posicion = autopilot_inicio.lerp(posicion, smoothstep(0.0, 1.0, progreso))
	entrada.posicion_cursor_automatico = get_viewport().get_canvas_transform() * autopilot_posicion

func _actualizar_flashlight() -> void:
	if capa_flashlight == null:
		return
	capa_flashlight.visible = jugando and mods_activos.has("FL")
	if not capa_flashlight.visible:
		return
	var tamano := get_viewport().get_visible_rect().size
	if tamano.x <= 0.0 or tamano.y <= 0.0:
		return
	var posicion: Vector2 = entrada.posicion_ultimo_puntero()
	var material := capa_flashlight.material as ShaderMaterial
	material.set_shader_parameter("centro", posicion / tamano)
	var radio := 150.0 if combo_actual < 100 else (110.0 if combo_actual < 200 else 80.0)
	material.set_shader_parameter("radio", radio * escala_campo)
	var siguiendo := false
	for nota in contenedor_notas.get_children():
		if nota.es_slider and nota.siguiendo_slider:
			siguiendo = true
			break
	material.set_shader_parameter("oscuridad_centro", 0.15 if siguiendo else 0.0)
