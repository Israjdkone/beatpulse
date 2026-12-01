extends TextureRect

signal video_error(message: String)

const PLUGIN_NAME := "BeatpulseVideo"
const FRAME_HEADER_SIZE := 8

var stream: Variant
var paused: bool = false:
	set(value):
		paused = value
		if _plugin == null:
			return
		if paused:
			_plugin.pauseVideo()
		else:
			_plugin.resumeVideo()

var stream_position: float:
	get:
		return float(_plugin.getVideoPositionMs()) / 1000.0 if _plugin != null else 0.0
	set(value):
		if _plugin != null:
			_plugin.seekVideo(int(maxf(value, 0.0) * 1000.0))

var _plugin: Variant
var _last_frame_serial: int = -1
var _texture: ImageTexture
var _reported_error: String = ""

func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -8
	visible = false
	if Engine.has_singleton(PLUGIN_NAME):
		_plugin = Engine.get_singleton(PLUGIN_NAME)
		_last_frame_serial = int(_plugin.getFrameSerial())
	set_process(_plugin != null)

func open_video(path: String) -> bool:
	if _plugin == null:
		_emit_error("El decodificador BeatpulseVideo no está incluido en esta exportación Android.")
		return false
	var ruta_absoluta := ProjectSettings.globalize_path(path)
	if not bool(_plugin.openVideo(ruta_absoluta)):
		_emit_error(_mensaje_error_plugin("No se pudo abrir el video."))
		return false
	stream = path
	_reported_error = ""
	_last_frame_serial = int(_plugin.getFrameSerial())
	_texture = null
	texture = null
	visible = true
	_plugin.playVideo()
	return true

func play(from_position: float = 0.0) -> void:
	if _plugin == null or stream == null:
		return
	if from_position > 0.0:
		stream_position = from_position
	_plugin.playVideo()

func stop() -> void:
	if _plugin != null:
		_plugin.stopVideo()

func is_playing() -> bool:
	return _plugin != null and bool(_plugin.isVideoPlaying())

func get_stream_length() -> float:
	return float(_plugin.getVideoDurationMs()) / 1000.0 if _plugin != null else 0.0

func _process(_delta: float) -> void:
	var error := str(_plugin.getErrorMessage())
	if not error.is_empty() and error != _reported_error:
		_emit_error(error)
	var serial := int(_plugin.getFrameSerial())
	if serial == _last_frame_serial:
		return
	_aplicar_snapshot(serial, _plugin.getFrameData())

func _aplicar_snapshot(serial: int, snapshot: PackedByteArray) -> void:
	if snapshot.size() < FRAME_HEADER_SIZE:
		_emit_error("El decodificador Android aún no entregó un frame válido.")
		_last_frame_serial = serial
		return
	var width := int(snapshot.decode_u32(0))
	var height := int(snapshot.decode_u32(4))
	var pixel_bytes := width * height * 4
	if width <= 0 or height <= 0 or snapshot.size() != FRAME_HEADER_SIZE + pixel_bytes:
		_emit_error(
			"Frame Android inválido: %dx%d, %d bytes recibidos." %
			[width, height, snapshot.size() - FRAME_HEADER_SIZE]
		)
		_last_frame_serial = serial
		return
	var rgba := snapshot.slice(FRAME_HEADER_SIZE)
	var image := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba)
	if image.is_empty():
		_emit_error("Godot no pudo crear la textura del frame Android.")
		_last_frame_serial = serial
		return
	if _texture == null or _texture.get_width() != width or _texture.get_height() != height:
		_texture = ImageTexture.create_from_image(image)
		texture = _texture
	else:
		_texture.update(image)
	_last_frame_serial = serial

func _mensaje_error_plugin(alternativa: String) -> String:
	var error := str(_plugin.getErrorMessage())
	return error if not error.is_empty() else alternativa

func _emit_error(message: String) -> void:
	if message == _reported_error:
		return
	_reported_error = message
	video_error.emit(message)
