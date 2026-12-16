package uk.co.visualate.mindart

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * Story videos (Inner Lands' sharing): the app paints every frame itself
 * and hands them over as RGBA; this encodes them to an H.264 MP4, with the
 * story's music (16-bit PCM, made by the app) as AAC.
 *
 * Channel "innerlands/story_video": start {path, width, height, fps,
 * bitrate, pcm?, sampleRate, channels}, frame {rgba}, finish -> path, cancel.
 */
class StoryEncoderChannel(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "innerlands/story_video")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var encoder: StoryEncoder? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        worker.execute {
            try {
                val reply: Any? = when (call.method) {
                    "start" -> {
                        encoder?.cancel()
                        encoder = StoryEncoder(
                            call.argument<String>("path")!!,
                            call.argument<Int>("width")!!,
                            call.argument<Int>("height")!!,
                            call.argument<Int>("fps")!!,
                            call.argument<Int>("bitrate")!!,
                            call.argument<ByteArray>("pcm"),
                            call.argument<Int>("sampleRate") ?: 44100,
                            call.argument<Int>("channels") ?: 2,
                        )
                        null
                    }
                    "frame" -> {
                        encoder!!.addFrame(call.argument<ByteArray>("rgba")!!)
                        null
                    }
                    "finish" -> {
                        val path = encoder!!.finish()
                        encoder = null
                        path
                    }
                    "cancel" -> {
                        encoder?.cancel()
                        encoder = null
                        null
                    }
                    else -> {
                        main.post { result.notImplemented() }
                        return@execute
                    }
                }
                main.post { result.success(reply) }
            } catch (e: Throwable) {
                encoder?.cancel()
                encoder = null
                main.post { result.error("encode", e.toString(), null) }
            }
        }
    }
}

class StoryEncoder(
    private val path: String,
    private val width: Int,
    private val height: Int,
    private val fps: Int,
    bitrate: Int,
    pcm: ByteArray?,
    private val sampleRate: Int,
    private val channels: Int,
) {
    private val muxer = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    private val video: MediaCodec
    private var videoTrack = -1
    private var muxing = false
    private var frames = 0L
    private val info = MediaCodec.BufferInfo()

    // the music, encoded up front and written once the muxer starts
    private var audioFormat: MediaFormat? = null
    private val audioSamples = ArrayList<Pair<ByteArray, MediaCodec.BufferInfo>>()

    init {
        if (pcm != null && pcm.isNotEmpty()) encodeAudio(pcm)
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }
        video = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        video.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        video.start()
    }

    fun addFrame(rgba: ByteArray) {
        var index: Int
        while (true) {
            index = video.dequeueInputBuffer(10_000)
            if (index >= 0) break
            drain(false)
        }
        val image = video.getInputImage(index)!!
        writeYuv(rgba, image)
        val pts = frames * 1_000_000L / fps
        video.queueInputBuffer(index, 0, width * height * 3 / 2, pts, 0)
        frames++
        drain(false)
    }

    fun finish(): String {
        var index: Int
        while (true) {
            index = video.dequeueInputBuffer(10_000)
            if (index >= 0) break
            drain(false)
        }
        video.queueInputBuffer(index, 0, 0, frames * 1_000_000L / fps, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
        drain(true)
        video.stop()
        video.release()
        if (muxing) muxer.stop()
        muxer.release()
        return path
    }

    fun cancel() {
        try { video.stop() } catch (_: Throwable) {}
        try { video.release() } catch (_: Throwable) {}
        try { if (muxing) muxer.stop() } catch (_: Throwable) {}
        try { muxer.release() } catch (_: Throwable) {}
        try { java.io.File(path).delete() } catch (_: Throwable) {}
    }

    private fun drain(toEnd: Boolean) {
        while (true) {
            val out = video.dequeueOutputBuffer(info, if (toEnd) 10_000 else 0)
            when {
                out == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!toEnd) return
                out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> startMuxer(video.outputFormat)
                out >= 0 -> {
                    val buf = video.getOutputBuffer(out)!!
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                    if (info.size > 0 && muxing) {
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        muxer.writeSampleData(videoTrack, buf, info)
                    }
                    video.releaseOutputBuffer(out, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }

    private fun startMuxer(format: MediaFormat) {
        videoTrack = muxer.addTrack(format)
        val audioTrack = audioFormat?.let { muxer.addTrack(it) }
        muxer.start()
        muxing = true
        if (audioTrack != null) {
            for ((bytes, i) in audioSamples) muxer.writeSampleData(audioTrack, ByteBuffer.wrap(bytes), i)
            audioSamples.clear()
        }
    }

    /** RGBA (opaque) to the encoder's YUV 4:2:0 planes, BT.601 limited range. */
    private fun writeYuv(rgba: ByteArray, image: android.media.Image) {
        val planes = image.planes
        val y = planes[0].buffer
        val yRow = planes[0].rowStride
        val yPix = planes[0].pixelStride
        val u = planes[1].buffer
        val v = planes[2].buffer
        val uRow = planes[1].rowStride
        val uPix = planes[1].pixelStride
        val vRow = planes[2].rowStride
        val vPix = planes[2].pixelStride
        var p = 0
        for (row in 0 until height) {
            val yBase = row * yRow
            val chroma = row and 1 == 0
            val uBase = (row shr 1) * uRow
            val vBase = (row shr 1) * vRow
            for (col in 0 until width) {
                val r = rgba[p].toInt() and 0xFF
                val g = rgba[p + 1].toInt() and 0xFF
                val b = rgba[p + 2].toInt() and 0xFF
                p += 4
                y.put(yBase + col * yPix, (((66 * r + 129 * g + 25 * b + 128) shr 8) + 16).toByte())
                if (chroma && col and 1 == 0) {
                    val c = col shr 1
                    u.put(uBase + c * uPix, (((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128).toByte())
                    v.put(vBase + c * vPix, (((112 * r - 94 * g - 18 * b + 128) shr 8) + 128).toByte())
                }
            }
        }
    }

    private fun encodeAudio(pcm: ByteArray) {
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, channels).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 128_000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        codec.start()
        val frameBytes = 2 * channels
        var offset = 0
        var inputDone = false
        val out = MediaCodec.BufferInfo()
        while (true) {
            if (!inputDone) {
                val index = codec.dequeueInputBuffer(10_000)
                if (index >= 0) {
                    val buf = codec.getInputBuffer(index)!!
                    buf.clear()
                    val n = minOf(buf.capacity() / frameBytes * frameBytes, pcm.size - offset)
                    val pts = (offset / frameBytes).toLong() * 1_000_000L / sampleRate
                    if (n <= 0) {
                        codec.queueInputBuffer(index, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        buf.put(pcm, offset, n)
                        codec.queueInputBuffer(index, 0, n, pts, 0)
                        offset += n
                    }
                }
            }
            val o = codec.dequeueOutputBuffer(out, 10_000)
            if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                audioFormat = codec.outputFormat
            } else if (o >= 0) {
                val buf = codec.getOutputBuffer(o)!!
                if (out.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 && out.size > 0) {
                    val bytes = ByteArray(out.size)
                    buf.position(out.offset)
                    buf.get(bytes)
                    val copy = MediaCodec.BufferInfo()
                    copy.set(0, out.size, out.presentationTimeUs, out.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM.inv())
                    audioSamples.add(bytes to copy)
                }
                codec.releaseOutputBuffer(o, false)
                if (out.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
        }
        codec.stop()
        codec.release()
    }
}
