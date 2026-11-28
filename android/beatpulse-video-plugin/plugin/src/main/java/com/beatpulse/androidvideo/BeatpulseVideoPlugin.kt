package com.beatpulse.androidvideo

import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.util.Log
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.max
import kotlin.math.min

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
	@Volatile private var frameData: ByteArray? = null
	@Volatile private var errorMessage = ""
	private val frameSerial = AtomicLong(0)

	override fun getPluginName() = "BeatpulseVideo"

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
		frameData?.clone() ?: byteArrayOf()
	}

	@UsedByGodot
	fun getErrorMessage(): String = errorMessage

	private fun startDecoder(startMs: Long) {
		val thread = Thread({ decode(sourcePath, startMs) }, "BeatpulseMediaCodec")
		decoderThread = thread
		thread.start()
	}

	private fun readDurationMs(path: String): Long {
		val extractor = MediaExtractor()
		try {
			extractor.setDataSource(path)
			for (index in 0 until extractor.trackCount) {
				val format = extractor.getTrackFormat(index)
				if (format.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true) {
					return if (format.containsKey(MediaFormat.KEY_DURATION)) {
						format.getLong(MediaFormat.KEY_DURATION) / 1000
					} else {
						0
					}
				}
			}
			throw IllegalArgumentException("El archivo no contiene una pista de video.")
		} finally {
			extractor.release()
		}
	}

	private fun decode(path: String, startMs: Long) {
		var extractor: MediaExtractor? = null
		var codec: MediaCodec? = null
		try {
			extractor = MediaExtractor()
			extractor.setDataSource(path)
			var videoTrack = -1
			var format: MediaFormat? = null
			for (index in 0 until extractor.trackCount) {
				val candidate = extractor.getTrackFormat(index)
				if (candidate.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true) {
					videoTrack = index
					format = candidate
					break
				}
			}
			if (videoTrack < 0 || format == null) {
				throw IllegalArgumentException("No se encontró una pista de video compatible.")
			}

			extractor.selectTrack(videoTrack)
			val mime = format.getString(MediaFormat.KEY_MIME)
				?: throw IllegalArgumentException("La pista de video no declara un códec.")
			format.setInteger(
				MediaFormat.KEY_COLOR_FORMAT,
				MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
			)
			codec = MediaCodec.createDecoderByType(mime)
			codec.configure(format, null, null, 0)
			codec.start()

			var currentSeekUs = startMs * 1000
			if (currentSeekUs > 0) {
				extractor.seekTo(currentSeekUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
			}
			var inputDone = false
			var playbackStartNs = System.nanoTime() - currentSeekUs * 1000
			var pausedAtNs = 0L
			var lastPublishedUs = Long.MIN_VALUE
			val bufferInfo = MediaCodec.BufferInfo()

			while (!stopRequested) {
				val requestedSeek = seekRequestUs
				if (requestedSeek >= 0) {
					seekRequestUs = -1
					currentSeekUs = requestedSeek
					extractor.seekTo(currentSeekUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
					codec.flush()
					inputDone = false
					playbackStartNs = System.nanoTime() - currentSeekUs * 1000
					positionMs = currentSeekUs / 1000
					lastPublishedUs = Long.MIN_VALUE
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
						val sampleSize = extractor.readSampleData(inputBuffer, 0)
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
								extractor.sampleTime,
								if (extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) {
									MediaCodec.BUFFER_FLAG_KEY_FRAME
								} else {
									0
								}
							)
							extractor.advance()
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
						if (
							lastPublishedUs == Long.MIN_VALUE
							|| bufferInfo.presentationTimeUs - lastPublishedUs >= MIN_FRAME_INTERVAL_US
						) {
							val image = codec.getOutputImage(outputIndex)
								?: throw IllegalStateException("El códec no entregó un frame YUV.")
							try {
								publishFrame(image)
								lastPublishedUs = bufferInfo.presentationTimeUs
							} finally {
								image.close()
							}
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
			extractor?.release()
			if (decoderThread === Thread.currentThread()) {
				decoderThread = null
			}
		}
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
		val output = ByteArray(outputWidth * outputHeight * 4)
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
		val yBase = yBuffer.position()
		val uBase = uBuffer.position()
		val vBase = vBuffer.position()
		val yRowStride = yPlane.rowStride
		val uRowStride = uPlane.rowStride
		val vRowStride = vPlane.rowStride
		val yPixelStride = yPlane.pixelStride
		val uPixelStride = uPlane.pixelStride
		val vPixelStride = vPlane.pixelStride

		for (y in 0 until outputHeight) {
			val sourceY = crop.top + y * sourceHeight / outputHeight
			for (x in 0 until outputWidth) {
				val sourceX = crop.left + x * sourceWidth / outputWidth
				val yValue = yBuffer.get(yBase + sourceY * yRowStride + sourceX * yPixelStride).toInt() and 0xFF
				val uvX = sourceX / 2
				val uvY = sourceY / 2
				val uValue = (uBuffer.get(uBase + uvY * uRowStride + uvX * uPixelStride).toInt() and 0xFF) - 128
				val vValue = (vBuffer.get(vBase + uvY * vRowStride + uvX * vPixelStride).toInt() and 0xFF) - 128
				val c = max(0, yValue - 16)
				val offset = (y * outputWidth + x) * 4
				output[offset] = clampColor((298 * c + 409 * vValue + 128) shr 8).toByte()
				output[offset + 1] = clampColor((298 * c - 100 * uValue - 208 * vValue + 128) shr 8).toByte()
				output[offset + 2] = clampColor((298 * c + 516 * uValue + 128) shr 8).toByte()
				output[offset + 3] = 0xFF.toByte()
			}
		}

		synchronized(stateLock) {
			frameWidth = outputWidth
			frameHeight = outputHeight
			frameData = output
			frameSerial.incrementAndGet()
		}
	}

	private fun clampColor(value: Int): Int = value.coerceIn(0, 255)

	companion object {
		private const val TAG = "BeatpulseVideo"
		private const val STOP_JOIN_TIMEOUT_MS = 250L
		private const val PAUSE_POLL_MS = 10L
		private const val DEQUEUE_TIMEOUT_US = 10_000L
		private const val MAX_FRAME_DIMENSION = 720
		private const val MIN_FRAME_INTERVAL_US = 33_333L
	}
}
