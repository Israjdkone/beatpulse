package com.beatpulse.androidvideo

import android.media.Image
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaCodecList
import android.media.MediaFormat
import android.app.Activity
import android.content.ActivityNotFoundException
import android.os.Build
import android.os.Environment
import android.content.Intent
import android.database.Cursor
import android.net.Uri
import android.provider.OpenableColumns
import android.provider.Settings
import android.util.Log
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.io.Closeable
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.max
import kotlin.math.min
import org.json.JSONArray

class BeatpulseVideoPlugin(godot: Godot) : GodotPlugin(godot) {
	private val stateLock = Any()

	@Volatile private var sourcePath = ""
	@Volatile private var decoderThread: Thread? = null
	@Volatile private var stopRequested = false
	@Volatile private var paused = false
	@Volatile private var seekRequestUs = -1L
	@Volatile private var durationMs = 0L
	@Volatile private var positionMs = 0L
	@Volatile private var frameWidth = 0
	@Volatile private var frameHeight = 0
	@Volatile private var frameSnapshot: ByteArray? = null
	private var yPlaneScratch = ByteArray(0)
	private var uPlaneScratch = ByteArray(0)
	private var vPlaneScratch = ByteArray(0)
	@Volatile private var errorMessage = ""
	private val frameSerial = AtomicLong(0)
	@Volatile private var pickerExtension = ""
	@Volatile private var pickerDestination = ""

	override fun getPluginSignals() = setOf(
		SignalInfo("file_picker_completed", String::class.java, String::class.java),
		SignalInfo("file_picker_error", String::class.java)
	)

	override fun getPluginName() = "BeatpulseVideo"

	@UsedByGodot
	fun setHighRefreshRate(enabled: Boolean): Boolean {
		if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
		val activity = getActivity() ?: return false
		runOnUiThread {
			try {
				val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
					activity.display
				} else {
					activity.windowManager.defaultDisplay
				}
				val currentMode = display?.mode
				val preferredMode = display?.supportedModes
					?.filter {
						currentMode == null
							|| (it.physicalWidth == currentMode.physicalWidth
							&& it.physicalHeight == currentMode.physicalHeight)
					}
					?.maxByOrNull { it.refreshRate }
				if (enabled && preferredMode == null) {
					Log.w(TAG, "No se encontró un modo de pantalla de alta frecuencia compatible.")
					return@runOnUiThread
				}
				val attributes = activity.window.attributes
				attributes.preferredDisplayModeId = if (enabled) preferredMode!!.modeId else 0
				activity.window.attributes = attributes
			} catch (error: Exception) {
				Log.w(TAG, "No se pudo solicitar la frecuencia máxima de pantalla.", error)
			}
		}
		return true
	}

	@UsedByGodot
	@Synchronized
	fun openVideo(path: String): Boolean {
		stopVideo()
		if (decoderThread?.isAlive == true) {
			errorMessage = "El decodificador anterior todavía está liberando recursos."
			return false
		}
		if (!File(path).isFile) {
			errorMessage = "No se encontró el archivo de video."
			return false
		}
		return try {
			durationMs = readDurationMs(path)
			sourcePath = path
			positionMs = 0
			errorMessage = ""
			stopRequested = false
			paused = false
			startDecoder(0)
			true
		} catch (error: Exception) {
			errorMessage = "No se pudo preparar el video: ${error.message ?: error.javaClass.simpleName}"
			Log.e(TAG, errorMessage, error)
			false
		}
	}

	@UsedByGodot
	@Synchronized
	fun playVideo() {
		val current = decoderThread
		if (current != null && current.isAlive) {
			paused = false
			return
		}
		if (sourcePath.isEmpty()) return
		val startMs = if (positionMs >= durationMs) 0 else positionMs
		stopRequested = false
		paused = false
		startDecoder(startMs)
	}

	@UsedByGodot
	fun pauseVideo() {
		paused = true
	}

	@UsedByGodot
	fun resumeVideo() {
		paused = false
	}

	@UsedByGodot
	fun seekVideo(milliseconds: Long) {
		val targetMs = milliseconds.coerceIn(0, durationMs.coerceAtLeast(0))
		positionMs = targetMs
		seekRequestUs = targetMs * 1000
	}

	@UsedByGodot
	@Synchronized
	fun stopVideo() {
		stopRequested = true
		paused = false
		decoderThread?.interrupt()
		val current = decoderThread
		if (current != null && current !== Thread.currentThread()) {
			try {
				current.join(STOP_JOIN_TIMEOUT_MS)
			} catch (error: InterruptedException) {
				Thread.currentThread().interrupt()
			}
			if (current.isAlive) {
				errorMessage = "El decodificador no se detuvo a tiempo."
			} else {
				decoderThread = null
			}
		}
		positionMs = 0
		seekRequestUs = -1
	}

	@UsedByGodot
	fun isVideoPlaying(): Boolean {
		return decoderThread?.isAlive == true && !paused && !stopRequested
	}

	@UsedByGodot
	fun getVideoPositionMs(): Long = positionMs

	@UsedByGodot
	fun getVideoDurationMs(): Long = durationMs

	@UsedByGodot
	fun getFrameSerial(): Long = frameSerial.get()

	@UsedByGodot
	fun getFrameWidth(): Int = frameWidth

	@UsedByGodot
	fun getFrameHeight(): Int = frameHeight

	@UsedByGodot
	fun getFrameData(): ByteArray = synchronized(stateLock) {
		frameSnapshot ?: byteArrayOf()
	}

	@UsedByGodot
	fun getErrorMessage(): String = errorMessage

	@UsedByGodot
	fun requestHighestDisplayRefreshRate() {
		if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
		runOnUiThread {
			try {
				val activity = getActivity() ?: return@runOnUiThread
				val display = activity.windowManager.defaultDisplay
				val mode = display.supportedModes.maxByOrNull { it.refreshRate } ?: return@runOnUiThread
				val attributes = activity.window.attributes
				attributes.preferredDisplayModeId = mode.modeId
				activity.window.attributes = attributes
			} catch (error: Exception) {
				Log.w(TAG, "No se pudo solicitar la frecuencia máxima de pantalla.", error)
			}
		}
	}

	@UsedByGodot
	fun supportsPublicStorage(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R

	@UsedByGodot
	fun hasPublicStorageAccess(): Boolean =
		supportsPublicStorage() && Environment.isExternalStorageManager()

	@UsedByGodot
	fun getPublicDataDirectory(): String =
		File(Environment.getExternalStorageDirectory(), "Beatpulse").absolutePath

	@UsedByGodot
	fun requestPublicStorageAccess(): Boolean {
		if (!supportsPublicStorage()) return false
		if (hasPublicStorageAccess()) return true
		runOnUiThread {
			try {
				val activity = getActivity()
					?: throw IllegalStateException("La actividad Android no está disponible.")
				val appSettings = Intent(
					Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
					Uri.parse("package:${activity.packageName}")
				)
				try {
					activity.startActivity(appSettings)
				} catch (_: ActivityNotFoundException) {
					activity.startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
				}
			} catch (error: Exception) {
				emitPickerError(
					"No se pudo abrir el permiso de almacenamiento: ${error.message ?: error.javaClass.simpleName}"
				)
			}
		}
		return true
	}

	@UsedByGodot
	fun openDocumentPicker(destination: String, extension: String, allowMultiple: Boolean): Boolean {
		if (pickerDestination.isNotEmpty()) return false
		pickerDestination = destination
		pickerExtension = extension.trim().trimStart('.').lowercase()
		runOnUiThread {
			try {
				val activity = getActivity() ?: throw IllegalStateException("La actividad Android no está disponible.")
				val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
					addCategory(Intent.CATEGORY_OPENABLE)
					type = if (pickerExtension == "image") "image/*" else "*/*"
					putExtra(Intent.EXTRA_ALLOW_MULTIPLE, allowMultiple)
					addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
				}
				activity.startActivityForResult(intent, FILE_PICKER_REQUEST)
			} catch (error: Exception) {
				pickerDestination = ""
				emitPickerError("No se pudo abrir el selector del sistema: ${error.message ?: error.javaClass.simpleName}")
			}
		}
		return true
	}

	override fun onMainActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
		if (requestCode != FILE_PICKER_REQUEST) return
		val destination = pickerDestination
		val extension = pickerExtension
		pickerDestination = ""
		pickerExtension = ""
		if (resultCode != Activity.RESULT_OK || data == null) {
			emitPickerCompleted(extension, JSONArray().toString())
			return
		}

		try {
			val activity = getActivity()
				?: throw IllegalStateException("La actividad Android ya no está disponible.")
			val uris = mutableListOf<Uri>()
			val clip = data.clipData
			if (clip != null) {
				for (index in 0 until clip.itemCount) uris.add(clip.getItemAt(index).uri)
			} else {
				data.data?.let(uris::add)
			}
			val imported = JSONArray()
			for (uri in uris) {
				val name = displayName(activity, uri) ?: continue
				val selectedExtension = File(name).extension.lowercase()
				val extensionMatches = if (extension == "image") {
					selectedExtension in setOf("png", "jpg", "jpeg", "webp", "bmp")
				} else {
					selectedExtension == extension
				}
				if (!extensionMatches) continue
				val target = uniqueFile(File(destination), safeFileName(name))
				val input = activity.contentResolver.openInputStream(uri)
					?: throw IllegalStateException("El proveedor no permitió leer $name.")
				input.use { source ->
					FileOutputStream(target).use { output -> source.copyTo(output) }
				}
				imported.put(target.absolutePath)
			}
			emitPickerCompleted(extension, imported.toString())
		} catch (error: Exception) {
			emitPickerError("No se pudieron importar los archivos: ${error.message ?: error.javaClass.simpleName}")
		}
	}

	private fun displayName(activity: Activity, uri: Uri): String? {
		var cursor: Cursor? = null
		try {
			cursor = activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
			if (cursor != null && cursor.moveToFirst()) {
				val column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
				if (column >= 0) return cursor.getString(column)
			}
		} finally {
			cursor?.close()
		}
		return uri.lastPathSegment?.substringAfterLast('/')?.takeIf { it.isNotBlank() }
	}

	private fun safeFileName(name: String): String {
		val leaf = name.substringAfterLast('/').substringAfterLast('\\').trim()
		return leaf.replace(Regex("[\\p{Cntrl}]"), "_").ifBlank { "import.$pickerExtension" }
	}

	private fun uniqueFile(directory: File, fileName: String): File {
		if (!directory.exists() && !directory.mkdirs()) {
			throw IllegalStateException("No se pudo crear ${directory.absolutePath}.")
		}
		val original = File(directory, fileName)
		if (!original.exists()) return original
		val base = original.nameWithoutExtension
		val extension = original.extension
		var suffix = 1
		while (true) {
			val candidate = File(directory, "$base ($suffix).$extension")
			if (!candidate.exists()) return candidate
			suffix++
		}
	}

	private fun emitPickerCompleted(extension: String, pathsJson: String) {
		runOnHostThread { emitSignal("file_picker_completed", extension, pathsJson) }
	}

	private fun emitPickerError(message: String) {
		runOnHostThread { emitSignal("file_picker_error", message) }
	}

	private fun startDecoder(startMs: Long) {
		val thread = Thread({ decode(sourcePath, startMs) }, "BeatpulseMediaCodec")
		decoderThread = thread
		thread.start()
	}

	private fun readDurationMs(path: String): Long =
		openVideoSource(path).use { it.durationUs / 1000 }

	private fun openVideoSource(path: String): VideoSource {
		if (!path.endsWith(".avi", ignoreCase = true)) {
			return ExtractorVideoSource(path)
		}
		return try {
			AviH264VideoSource(path)
		} catch (aviError: Exception) {
			try {
				ExtractorVideoSource(path)
			} catch (extractorError: Exception) {
				aviError.addSuppressed(extractorError)
				throw aviError
			}
		}
	}

	private fun decode(path: String, startMs: Long) {
		var source: VideoSource? = null
		var codec: MediaCodec? = null
		try {
			source = openVideoSource(path)
			val format = source.format
			val mime = format.getString(MediaFormat.KEY_MIME)
				?: throw IllegalArgumentException("La pista de video no declara un códec.")
			val codecName = MediaCodecList(MediaCodecList.REGULAR_CODECS)
				.findDecoderForFormat(format)
				?: throw IllegalArgumentException(
					"Android no encontró un decodificador para $mime " +
						"${format.getInteger(MediaFormat.KEY_WIDTH)}x" +
						"${format.getInteger(MediaFormat.KEY_HEIGHT)}."
				)
			Log.i(
				TAG,
				"Decoder $codecName ($mime), ${format.getInteger(MediaFormat.KEY_WIDTH)}x" +
					"${format.getInteger(MediaFormat.KEY_HEIGHT)}"
			)
			codec = MediaCodec.createByCodecName(codecName)
			codec.configure(format, null, null, 0)
			codec.start()

			var currentSeekUs = startMs * 1000
			if (currentSeekUs > 0) {
				source.seekTo(currentSeekUs)
			}
			var inputDone = false
			var playbackStartNs = System.nanoTime() - currentSeekUs * 1000
			var pausedAtNs = 0L
			var metricStartNs = System.nanoTime()
			var metricFrameCount = 0
			var metricConversionNs = 0L
			val bufferInfo = MediaCodec.BufferInfo()

			while (!stopRequested) {
				val requestedSeek = seekRequestUs
				if (requestedSeek >= 0) {
					seekRequestUs = -1
					currentSeekUs = requestedSeek
					source.seekTo(currentSeekUs)
					codec.flush()
					inputDone = false
					playbackStartNs = System.nanoTime() - currentSeekUs * 1000
					positionMs = currentSeekUs / 1000
				}

				if (paused) {
					if (pausedAtNs == 0L) pausedAtNs = System.nanoTime()
					Thread.sleep(PAUSE_POLL_MS)
					continue
				} else if (pausedAtNs != 0L) {
					playbackStartNs += System.nanoTime() - pausedAtNs
					pausedAtNs = 0L
				}

				if (!inputDone) {
					val inputIndex = codec.dequeueInputBuffer(DEQUEUE_TIMEOUT_US)
					if (inputIndex >= 0) {
						val inputBuffer = codec.getInputBuffer(inputIndex)
							?: throw IllegalStateException("El decodificador no entregó un buffer de entrada.")
						inputBuffer.clear()
						val sampleSize = source.readSampleData(inputBuffer)
						if (sampleSize < 0) {
							codec.queueInputBuffer(
								inputIndex,
								0,
								0,
								0,
								MediaCodec.BUFFER_FLAG_END_OF_STREAM
							)
							inputDone = true
						} else {
							codec.queueInputBuffer(
								inputIndex,
								0,
								sampleSize,
								source.sampleTimeUs,
								source.sampleFlags
							)
							source.advance()
						}
					}
				}

				val outputIndex = codec.dequeueOutputBuffer(bufferInfo, DEQUEUE_TIMEOUT_US)
				if (outputIndex >= 0) {
					if (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
						codec.releaseOutputBuffer(outputIndex, false)
						break
					}
					if (bufferInfo.size > 0) {
						waitForPresentation(bufferInfo.presentationTimeUs, playbackStartNs)
						positionMs = bufferInfo.presentationTimeUs / 1000
						val image = codec.getOutputImage(outputIndex)
							?: throw IllegalStateException("El códec no entregó un frame YUV.")
						try {
							val conversionStartNs = System.nanoTime()
							publishFrame(image)
							metricConversionNs += System.nanoTime() - conversionStartNs
							metricFrameCount++
							if (metricFrameCount == METRIC_FRAME_COUNT) {
								val elapsedNs = System.nanoTime() - metricStartNs
								val fps = metricFrameCount * 1_000_000_000.0 / elapsedNs
								val avgConversionMs =
									metricConversionNs / metricFrameCount / 1_000_000.0
								Log.i(
									TAG,
									"video_perf fps=${"%.1f".format(Locale.US, fps)} " +
										"conversion_ms=${"%.1f".format(Locale.US, avgConversionMs)} " +
										"size=${frameWidth}x${frameHeight}"
								)
								metricStartNs = System.nanoTime()
								metricFrameCount = 0
								metricConversionNs = 0L
							}
						} finally {
							image.close()
						}
					}
					codec.releaseOutputBuffer(outputIndex, false)
				}
			}
		} catch (error: InterruptedException) {
			if (!stopRequested) {
				errorMessage = "Se interrumpió la decodificación: ${error.message ?: "sin detalles"}"
				Log.e(TAG, errorMessage, error)
			}
		} catch (error: Exception) {
			if (!stopRequested) {
				errorMessage = "No se pudo decodificar el video: ${error.message ?: error.javaClass.simpleName}"
				Log.e(TAG, errorMessage, error)
			}
		} finally {
			try {
				codec?.stop()
			} catch (error: IllegalStateException) {
				Log.w(TAG, "El códec ya estaba detenido.", error)
			}
			codec?.release()
			source?.close()
			if (decoderThread === Thread.currentThread()) {
				decoderThread = null
			}
		}
	}

	private interface VideoSource : Closeable {
		val format: MediaFormat
		val durationUs: Long
		val sampleTimeUs: Long
		val sampleFlags: Int
		fun seekTo(timeUs: Long)
		fun readSampleData(buffer: ByteBuffer): Int
		fun advance()
	}

	private class ExtractorVideoSource(path: String) : VideoSource {
		private val extractor = MediaExtractor()
		override val format: MediaFormat
		override val durationUs: Long

		init {
			try {
				extractor.setDataSource(path)
				var selectedFormat: MediaFormat? = null
				for (index in 0 until extractor.trackCount) {
					val candidate = extractor.getTrackFormat(index)
					if (candidate.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true) {
						extractor.selectTrack(index)
						selectedFormat = candidate
						break
					}
				}
				format = selectedFormat
					?: throw IllegalArgumentException("No se encontró una pista de video compatible.")
				durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) {
					format.getLong(MediaFormat.KEY_DURATION)
				} else {
					0L
				}
			} catch (error: Exception) {
				extractor.release()
				throw error
			}
		}

		override val sampleTimeUs: Long
			get() = extractor.sampleTime

		override val sampleFlags: Int
			get() = if (extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) {
				MediaCodec.BUFFER_FLAG_KEY_FRAME
			} else {
				0
			}

		override fun seekTo(timeUs: Long) {
			extractor.seekTo(timeUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
		}

		override fun readSampleData(buffer: ByteBuffer): Int =
			extractor.readSampleData(buffer, 0)

		override fun advance() {
			extractor.advance()
		}

		override fun close() {
			extractor.release()
		}
	}

	private class AviH264VideoSource(path: String) : VideoSource {
		private data class Frame(
			val offset: Long,
			val size: Int,
			var isKeyFrame: Boolean = false
		)

		private val file = RandomAccessFile(path, "r")
		private val frames = mutableListOf<Frame>()
		private val indexedKeyFrames = mutableListOf<Boolean>()
		private var nextStreamIndex = 0
		private var videoStreamIndex = -1
		private var codecFourCc = ""
		private var width = 0
		private var height = 0
		private var frameScale = 0L
		private var frameRate = 0L
		private var frameCursor = 0
		private val frameDurationUs: Long
		override val format: MediaFormat
		override val durationUs: Long

		init {
			try {
				if (file.length() < 12 || readFourCc(0) != "RIFF" || readFourCc(8) != "AVI ") {
					throw IllegalArgumentException("El archivo AVI no tiene un encabezado RIFF válido.")
				}
				parseChunks(12, file.length(), false, -1)
				if (codecFourCc !in setOf("H264", "X264", "AVC1")) {
					throw IllegalArgumentException("El AVI usa el códec $codecFourCc; solo se admite H.264.")
				}
				if (width <= 0 || height <= 0 || frameScale <= 0 || frameRate <= 0 || frames.isEmpty()) {
					throw IllegalArgumentException("El AVI no contiene dimensiones o frames H.264 válidos.")
				}
				if (indexedKeyFrames.size == frames.size) {
					for (index in frames.indices) {
						frames[index].isKeyFrame = indexedKeyFrames[index]
					}
				}
				frames[0].isKeyFrame = true
				frameDurationUs = frameScale * 1_000_000L / frameRate
				durationUs = frameDurationUs * frames.size

				val firstFrame = readFrame(frames.first())
				val codecData = extractAvcConfig(firstFrame)
				val videoFormat = MediaFormat.createVideoFormat("video/avc", width, height)
				videoFormat.setInteger(
					MediaFormat.KEY_FRAME_RATE,
					(frameRate / frameScale).toInt().coerceAtLeast(1)
				)
				videoFormat.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, frames.maxOf { it.size })
				videoFormat.setByteBuffer("csd-0", ByteBuffer.wrap(codecData.first))
				videoFormat.setByteBuffer("csd-1", ByteBuffer.wrap(codecData.second))
				format = videoFormat
			} catch (error: Exception) {
				file.close()
				throw error
			}
		}

		override val sampleTimeUs: Long
			get() = frameCursor * frameDurationUs

		override val sampleFlags: Int
			get() = if (frames[frameCursor].isKeyFrame) {
				MediaCodec.BUFFER_FLAG_KEY_FRAME
			} else {
				0
			}

		override fun seekTo(timeUs: Long) {
			val requestedFrame = (timeUs / frameDurationUs).toInt().coerceIn(0, frames.lastIndex)
			var keyFrame = requestedFrame
			while (keyFrame > 0 && !frames[keyFrame].isKeyFrame) keyFrame--
			frameCursor = keyFrame
		}

		override fun readSampleData(buffer: ByteBuffer): Int {
			if (frameCursor >= frames.size) return -1
			val frame = frames[frameCursor]
			if (frame.size > buffer.remaining()) {
				throw IllegalStateException("El frame AVI excede el buffer del decodificador.")
			}
			file.seek(frame.offset)
			val bytes = ByteArray(frame.size)
			file.readFully(bytes)
			buffer.put(bytes)
			return frame.size
		}

		override fun advance() {
			frameCursor++
		}

		override fun close() {
			file.close()
		}

		private fun parseChunks(start: Long, end: Long, insideMovi: Boolean, streamIndex: Int) {
			var offset = start
			while (offset + 8 <= end) {
				file.seek(offset)
				val header = ByteArray(8)
				file.readFully(header)
				val chunkId = String(header, 0, 4, Charsets.US_ASCII)
				val chunkSize = littleEndianUInt(header, 4)
				val dataStart = offset + 8
				val dataEnd = dataStart + chunkSize
				if (chunkSize > Int.MAX_VALUE || dataEnd > end) {
					throw IllegalArgumentException("El AVI contiene un bloque fuera de sus límites.")
				}

				when {
					chunkId == "RIFF" && chunkSize >= 4 -> {
						val listType = readFourCc(dataStart)
						if (listType == "AVI " || listType == "AVIX") {
							parseChunks(dataStart + 4, dataEnd, insideMovi, streamIndex)
						}
					}
					chunkId == "LIST" && chunkSize >= 4 -> {
						when (val listType = readFourCc(dataStart)) {
							"strl" -> {
								val childStream = nextStreamIndex++
								parseChunks(dataStart + 4, dataEnd, false, childStream)
							}
							"movi" -> parseChunks(dataStart + 4, dataEnd, true, videoStreamIndex)
							"rec " -> parseChunks(dataStart + 4, dataEnd, insideMovi, streamIndex)
							"hdrl" -> parseChunks(dataStart + 4, dataEnd, false, streamIndex)
						}
					}
					chunkId == "strh" && streamIndex >= 0 && readFourCc(dataStart) == "vids" -> {
						videoStreamIndex = streamIndex
						codecFourCc = readFourCc(dataStart + 4)
						frameScale = readUInt32(dataStart + 20)
						frameRate = readUInt32(dataStart + 24)
					}
					chunkId == "strf" && streamIndex == videoStreamIndex && chunkSize >= 40 -> {
						width = readInt32(dataStart + 4)
						height = kotlin.math.abs(readInt32(dataStart + 8))
					}
					chunkId == "idx1" -> parseIndex(dataStart, chunkSize)
					insideMovi && isVideoChunk(chunkId) && chunkSize > 0 -> {
						frames.add(Frame(dataStart, chunkSize.toInt()))
					}
				}

				offset = dataEnd + (chunkSize and 1L)
			}
		}

		private fun parseIndex(start: Long, size: Long) {
			var offset = start
			val end = start + size
			while (offset + 16 <= end) {
				val chunkId = readFourCc(offset)
				val flags = readUInt32(offset + 4)
				if (isVideoChunk(chunkId)) indexedKeyFrames.add(flags and 0x10L != 0L)
				offset += 16
			}
		}

		private fun isVideoChunk(chunkId: String): Boolean {
			if (videoStreamIndex < 0 || chunkId.length != 4) return false
			val streamPrefix = String.format(Locale.US, "%02d", videoStreamIndex)
			return chunkId.startsWith(streamPrefix) && chunkId.substring(2) in setOf("dc", "db")
		}

		private fun readFrame(frame: Frame): ByteArray {
			file.seek(frame.offset)
			return ByteArray(frame.size).also(file::readFully)
		}

		private fun extractAvcConfig(bytes: ByteArray): Pair<ByteArray, ByteArray> {
			if (bytes.isNotEmpty() && bytes[0].toInt() == 1) {
				var offset = 5
				val sequenceCount = bytes[offset++].toInt() and 0x1F
				var sps: ByteArray? = null
				repeat(sequenceCount) {
					val size = ((bytes[offset].toInt() and 0xFF) shl 8) or
						(bytes[offset + 1].toInt() and 0xFF)
					offset += 2
					if (size <= 0 || offset + size > bytes.size) {
						throw IllegalArgumentException("El AVI tiene datos AVC de inicialización inválidos.")
					}
					if (sps == null) sps = annexB(bytes.copyOfRange(offset, offset + size))
					offset += size
				}
				if (offset >= bytes.size) {
					throw IllegalArgumentException("Falta el PPS en los datos AVC del AVI.")
				}
				val pictureCount = bytes[offset++].toInt() and 0xFF
				var pps: ByteArray? = null
				repeat(pictureCount) {
					val size = ((bytes[offset].toInt() and 0xFF) shl 8) or
						(bytes[offset + 1].toInt() and 0xFF)
					offset += 2
					if (size <= 0 || offset + size > bytes.size) {
						throw IllegalArgumentException("El AVI tiene datos AVC de inicialización inválidos.")
					}
					if (pps == null) pps = annexB(bytes.copyOfRange(offset, offset + size))
					offset += size
				}
				if (sps != null && pps != null) return Pair(sps!!, pps!!)
			}

			var sps: ByteArray? = null
			var pps: ByteArray? = null
			var start = findStartCode(bytes, 0)
			while (start != null) {
				val next = findStartCode(bytes, start.first + start.second)
				val end = next?.first ?: bytes.size
				val nalStart = start.first + start.second
				if (nalStart < end) {
					when (bytes[nalStart].toInt() and 0x1F) {
						7 -> if (sps == null) sps = bytes.copyOfRange(start.first, end)
						8 -> if (pps == null) pps = bytes.copyOfRange(start.first, end)
					}
				}
				start = next
			}
			if (sps == null || pps == null) {
				throw IllegalArgumentException("El AVI no contiene SPS/PPS H.264 para inicializar el decodificador.")
			}
			return Pair(sps!!, pps!!)
		}

		private fun findStartCode(bytes: ByteArray, from: Int): Pair<Int, Int>? {
			var index = from
			while (index + 3 < bytes.size) {
				if (
					bytes[index] == 0.toByte() &&
					bytes[index + 1] == 0.toByte() &&
					bytes[index + 2] == 0.toByte() &&
					bytes[index + 3] == 1.toByte()
				) return Pair(index, 4)
				if (
					bytes[index] == 0.toByte() &&
					bytes[index + 1] == 0.toByte() &&
					bytes[index + 2] == 1.toByte()
				) return Pair(index, 3)
				index++
			}
			return null
		}

		private fun annexB(nal: ByteArray): ByteArray =
			byteArrayOf(0, 0, 0, 1) + nal

		private fun readFourCc(offset: Long): String {
			file.seek(offset)
			val bytes = ByteArray(4)
			file.readFully(bytes)
			return String(bytes, Charsets.US_ASCII)
		}

		private fun readUInt32(offset: Long): Long {
			file.seek(offset)
			val bytes = ByteArray(4)
			file.readFully(bytes)
			return littleEndianUInt(bytes, 0)
		}

		private fun readInt32(offset: Long): Int = readUInt32(offset).toInt()

		private fun littleEndianUInt(bytes: ByteArray, offset: Int): Long =
			(bytes[offset].toLong() and 0xFF) or
				((bytes[offset + 1].toLong() and 0xFF) shl 8) or
				((bytes[offset + 2].toLong() and 0xFF) shl 16) or
				((bytes[offset + 3].toLong() and 0xFF) shl 24)
	}

	private fun waitForPresentation(presentationTimeUs: Long, playbackStartNs: Long) {
		val targetNs = playbackStartNs + presentationTimeUs * 1000
		while (!stopRequested && !paused) {
			val remainingNs = targetNs - System.nanoTime()
			if (remainingNs <= 0) return
			Thread.sleep(min(10L, max(1L, remainingNs / 1_000_000)))
		}
	}

	private fun publishFrame(image: Image) {
		val crop = image.cropRect
		val sourceWidth = crop.width()
		val sourceHeight = crop.height()
		val scale = min(1.0, MAX_FRAME_DIMENSION.toDouble() / max(sourceWidth, sourceHeight))
		val outputWidth = max(1, (sourceWidth * scale).toInt())
		val outputHeight = max(1, (sourceHeight * scale).toInt())
		val planes = image.planes
		if (planes.size < 3) {
			throw IllegalStateException("El códec no devolvió un frame YUV420.")
		}
		val yPlane = planes[0]
		val uPlane = planes[1]
		val vPlane = planes[2]
		val yBuffer = yPlane.buffer
		val uBuffer = uPlane.buffer
		val vBuffer = vPlane.buffer
		val yBytesCount = yBuffer.remaining()
		val uBytesCount = uBuffer.remaining()
		val vBytesCount = vBuffer.remaining()
		if (yPlaneScratch.size < yBytesCount) yPlaneScratch = ByteArray(yBytesCount)
		if (uPlaneScratch.size < uBytesCount) uPlaneScratch = ByteArray(uBytesCount)
		if (vPlaneScratch.size < vBytesCount) vPlaneScratch = ByteArray(vBytesCount)
		yBuffer.duplicate().get(yPlaneScratch, 0, yBytesCount)
		uBuffer.duplicate().get(uPlaneScratch, 0, uBytesCount)
		vBuffer.duplicate().get(vPlaneScratch, 0, vBytesCount)
		val yBytes = yPlaneScratch
		val uBytes = uPlaneScratch
		val vBytes = vPlaneScratch
		val yRowStride = yPlane.rowStride
		val uRowStride = uPlane.rowStride
		val vRowStride = vPlane.rowStride
		val yPixelStride = yPlane.pixelStride
		val uPixelStride = uPlane.pixelStride
		val vPixelStride = vPlane.pixelStride
		val xYOffsets = IntArray(outputWidth)
		val xUOffsets = IntArray(outputWidth)
		val xVOffsets = IntArray(outputWidth)
		for (x in 0 until outputWidth) {
			val sourceX = crop.left + x * sourceWidth / outputWidth
			xYOffsets[x] = sourceX * yPixelStride
			xUOffsets[x] = (sourceX shr 1) * uPixelStride
			xVOffsets[x] = (sourceX shr 1) * vPixelStride
		}
		val output = ByteArray(FRAME_HEADER_SIZE + outputWidth * outputHeight * 4)
		ByteBuffer.wrap(output).order(ByteOrder.LITTLE_ENDIAN)
			.putInt(outputWidth)
			.putInt(outputHeight)

		for (y in 0 until outputHeight) {
			val sourceY = crop.top + y * sourceHeight / outputHeight
			val yRowOffset = sourceY * yRowStride
			val chromaRow = sourceY shr 1
			val uRowOffset = chromaRow * uRowStride
			val vRowOffset = chromaRow * vRowStride
			var previousUOffset = -1
			var previousVOffset = -1
			var uValue = 0
			var vValue = 0
			for (x in 0 until outputWidth) {
				val yValue = yBytes[yRowOffset + xYOffsets[x]].toInt() and 0xFF
				val uOffset = xUOffsets[x]
				val vOffset = xVOffsets[x]
				if (uOffset != previousUOffset || vOffset != previousVOffset) {
					uValue =
						(uBytes[uRowOffset + uOffset].toInt() and 0xFF) - 128
					vValue =
						(vBytes[vRowOffset + vOffset].toInt() and 0xFF) - 128
					previousUOffset = uOffset
					previousVOffset = vOffset
				}
				val luminance = 298 * max(0, yValue - 16)
				val offset = FRAME_HEADER_SIZE + (y * outputWidth + x) * 4
				output[offset] = clampColor((luminance + 409 * vValue + 128) shr 8).toByte()
				output[offset + 1] =
					clampColor((luminance - 100 * uValue - 208 * vValue + 128) shr 8).toByte()
				output[offset + 2] = clampColor((luminance + 516 * uValue + 128) shr 8).toByte()
				output[offset + 3] = 0xFF.toByte()
			}
		}

		synchronized(stateLock) {
			frameWidth = outputWidth
			frameHeight = outputHeight
			frameSnapshot = output
			frameSerial.incrementAndGet()
		}
	}

	private fun clampColor(value: Int): Int = value.coerceIn(0, 255)

	companion object {
		private const val TAG = "BeatpulseVideo"
		private const val FILE_PICKER_REQUEST = 7_430
		private const val STOP_JOIN_TIMEOUT_MS = 250L
		private const val PAUSE_POLL_MS = 10L
		private const val DEQUEUE_TIMEOUT_US = 10_000L
		private const val MAX_FRAME_DIMENSION = 480
		private const val FRAME_HEADER_SIZE = 8
		private const val METRIC_FRAME_COUNT = 30
	}
}
