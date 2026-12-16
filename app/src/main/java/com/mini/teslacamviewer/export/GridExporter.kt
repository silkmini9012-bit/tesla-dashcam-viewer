package com.mini.teslacamviewer.export

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.SurfaceTexture
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLUtils
import android.opengl.Matrix
import android.view.Surface
import com.mini.teslacamviewer.data.Camera
import com.mini.teslacamviewer.data.GridLayout
import com.mini.teslacamviewer.data.SpeedUnit
import com.mini.teslacamviewer.sei.SeiFrame
import com.mini.teslacamviewer.sei.SeiParser
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/**
 * 여러 채널을 하나의 그리드 영상으로 합성해 내보낸다.
 * 디코더 -> SurfaceTexture -> OpenGL ES 합성 -> 인코더 입력 서피스 -> MediaMuxer.
 * 오디오 트랙은 포함하지 않는다 (테슬라 클립은 일반적으로 무음).
 */
object GridExporter {

    private const val OUT_W = 1920
    private const val OUT_H = 1080
    private const val FPS = 30
    private const val BITRATE = 12_000_000

    data class ChannelInput(val camera: Camera, val uri: Uri)

    private class ChannelDecoder(
        val input: ChannelInput,
        val textureId: Int,
        val surfaceTexture: SurfaceTexture,
        val surface: Surface,
        val extractor: MediaExtractor,
        val decoder: MediaCodec,
        val durationUs: Long
    ) {
        var inputDone = false
        var outputDone = false
        var renderedPtsUs = -1L
        val texMatrix = FloatArray(16)

        fun release() {
            runCatching { decoder.stop() }
            runCatching { decoder.release() }
            runCatching { extractor.release() }
            runCatching { surface.release() }
            runCatching { surfaceTexture.release() }
        }
    }

    fun export(
        context: Context,
        channels: List<ChannelInput>,
        layout: GridLayout,
        startTime: LocalDateTime,
        seiFrames: List<SeiFrame>,
        speedUnit: SpeedUnit,
        outputUri: Uri,
        onProgress: (Int) -> Unit
    ) {
        require(channels.isNotEmpty()) { "채널이 없습니다" }
        val pfd = context.contentResolver.openFileDescriptor(outputUri, "w")
            ?: throw IllegalStateException("출력 파일을 열 수 없습니다")

        var egl: EglCore? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        val decoders = ArrayList<ChannelDecoder>()
        try {
            // 인코더 준비
            val encFormat = MediaFormat.createVideoFormat(
                MediaFormat.MIMETYPE_VIDEO_AVC, OUT_W, OUT_H
            ).apply {
                setInteger(
                    MediaFormat.KEY_COLOR_FORMAT,
                    MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface
                )
                setInteger(MediaFormat.KEY_BIT_RATE, BITRATE)
                setInteger(MediaFormat.KEY_FRAME_RATE, FPS)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
            }
            val enc = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            encoder = enc
            enc.configure(encFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val encoderSurface = enc.createInputSurface()
            enc.start()

            egl = EglCore(encoderSurface)
            egl.makeCurrent()
            val renderer = GridRenderer()
            renderer.init()

            // 채널별 디코더 준비
            for (ch in channels) {
                decoders.add(createDecoder(context, ch))
            }
            val durationUs = decoders.maxOf { it.durationUs }.coerceAtLeast(1_000_000L)
            val frameIntervalUs = 1_000_000L / FPS

            val mux = MediaMuxer(pfd.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = mux
            var muxerTrack = -1
            var muxerStarted = false
            val encInfo = MediaCodec.BufferInfo()

            fun drainEncoder(endOfStream: Boolean) {
                if (endOfStream) enc.signalEndOfInputStream()
                while (true) {
                    val index = enc.dequeueOutputBuffer(encInfo, 10_000)
                    when {
                        index == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                            if (!endOfStream) return
                        }
                        index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            check(!muxerStarted) { "인코더 포맷이 두 번 변경됨" }
                            muxerTrack = mux.addTrack(enc.outputFormat)
                            mux.start()
                            muxerStarted = true
                        }
                        index >= 0 -> {
                            val data = enc.getOutputBuffer(index)
                            if (data != null && encInfo.size > 0 && muxerStarted) {
                                data.position(encInfo.offset)
                                data.limit(encInfo.offset + encInfo.size)
                                mux.writeSampleData(muxerTrack, data, encInfo)
                            }
                            val eos = encInfo.flags and
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                            enc.releaseOutputBuffer(index, false)
                            if (eos) return
                        }
                    }
                }
            }

            var lastOverlaySecond = -1L
            var tUs = 0L
            while (tUs <= durationUs) {
                // 각 채널을 tUs 시점 프레임까지 진행
                for (dec in decoders) {
                    advanceDecoder(dec, tUs)
                }
                // 오버레이 텍스트 (초 단위로 갱신)
                val second = tUs / 1_000_000L
                if (second != lastOverlaySecond) {
                    lastOverlaySecond = second
                    val sei = SeiParser.frameAt(seiFrames, tUs / 1000)
                    val ts = startTime.plusSeconds(second)
                        .format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"))
                    val speedText = if (sei != null) {
                        val v = if (speedUnit == SpeedUnit.KMH) {
                            sei.speedMps * 3.6f
                        } else {
                            sei.speedMps * 2.23694f
                        }
                        "  %.0f %s  %s  %s".format(
                            v, speedUnit.label, sei.gearLabel, sei.autopilotLabel
                        )
                    } else ""
                    renderer.updateOverlayText(ts + speedText)
                }
                renderer.draw(decoders, layout)
                EGLExt.eglPresentationTimeANDROID(
                    egl.display, egl.surface, tUs * 1000L
                )
                egl.swapBuffers()
                drainEncoder(false)
                onProgress(((tUs * 100) / durationUs).toInt().coerceIn(0, 99))
                tUs += frameIntervalUs
            }
            drainEncoder(true)
            onProgress(100)
        } finally {
            decoders.forEach { it.release() }
            runCatching { muxer?.stop() }
            runCatching { muxer?.release() }
            runCatching { encoder?.stop() }
            runCatching { encoder?.release() }
            egl?.release()
            runCatching { pfd.close() }
        }
    }

    private fun createDecoder(context: Context, ch: ChannelInput): ChannelDecoder {
        val extractor = MediaExtractor()
        extractor.setDataSource(context, ch.uri, null)
        var track = -1
        var format: MediaFormat? = null
        for (i in 0 until extractor.trackCount) {
            val f = extractor.getTrackFormat(i)
            val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
            if (mime.startsWith("video/")) {
                track = i
                format = f
                break
            }
        }
        check(track >= 0 && format != null) { "비디오 트랙이 없습니다: ${ch.uri}" }
        extractor.selectTrack(track)
        val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) {
            format.getLong(MediaFormat.KEY_DURATION)
        } else 60_000_000L

        val texIds = IntArray(1)
        GLES20.glGenTextures(1, texIds, 0)
        val textureId = texIds[0]
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
        GLES20.glTexParameteri(
            GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
            GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR
        )
        GLES20.glTexParameteri(
            GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
            GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR
        )
        GLES20.glTexParameteri(
            GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
            GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE
        )
        GLES20.glTexParameteri(
            GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
            GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE
        )
        val surfaceTexture = SurfaceTexture(textureId)
        val surface = Surface(surfaceTexture)
        val mime = format.getString(MediaFormat.KEY_MIME)!!
        val decoder = MediaCodec.createDecoderByType(mime)
        decoder.configure(format, surface, null, 0)
        decoder.start()
        return ChannelDecoder(
            ch, textureId, surfaceTexture, surface, extractor, decoder, durationUs
        )
    }

    /** 디코더를 targetUs 시점 프레임까지 진행하고 최신 프레임을 텍스처에 올린다 */
    private fun advanceDecoder(dec: ChannelDecoder, targetUs: Long) {
        val info = MediaCodec.BufferInfo()
        var guard = 0
        while (!dec.outputDone && guard++ < 200) {
            // 입력 공급
            if (!dec.inputDone) {
                val inIndex = dec.decoder.dequeueInputBuffer(0)
                if (inIndex >= 0) {
                    val buf = dec.decoder.getInputBuffer(inIndex)
                    val size = if (buf != null) {
                        dec.extractor.readSampleData(buf, 0)
                    } else -1
                    if (size < 0) {
                        dec.decoder.queueInputBuffer(
                            inIndex, 0, 0, 0,
                            MediaCodec.BUFFER_FLAG_END_OF_STREAM
                        )
                        dec.inputDone = true
                    } else {
                        dec.decoder.queueInputBuffer(
                            inIndex, 0, size, dec.extractor.sampleTime, 0
                        )
                        dec.extractor.advance()
                    }
                }
            }
            // 출력 회수: targetUs 이하 프레임은 렌더, 초과하면 멈춤
            val outIndex = dec.decoder.dequeueOutputBuffer(info, 0)
            if (outIndex >= 0) {
                val eos = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                if (info.presentationTimeUs <= targetUs || dec.renderedPtsUs < 0) {
                    dec.decoder.releaseOutputBuffer(outIndex, true)
                    dec.renderedPtsUs = info.presentationTimeUs
                    dec.surfaceTexture.updateTexImage()
                    dec.surfaceTexture.getTransformMatrix(dec.texMatrix)
                    if (eos) dec.outputDone = true
                    if (info.presentationTimeUs >= targetUs) return
                } else {
                    // 아직 이른 프레임: 버리지 않고 다음 호출에서 처리할 수 없으므로
                    // 렌더링해 두고 종료 (최대 1프레임 앞섬 허용)
                    dec.decoder.releaseOutputBuffer(outIndex, true)
                    dec.renderedPtsUs = info.presentationTimeUs
                    dec.surfaceTexture.updateTexImage()
                    dec.surfaceTexture.getTransformMatrix(dec.texMatrix)
                    if (eos) dec.outputDone = true
                    return
                }
            } else if (dec.inputDone && outIndex == MediaCodec.INFO_TRY_AGAIN_LATER) {
                return
            }
        }
    }

    // ---------- EGL ----------

    private class EglCore(private val windowSurface: Surface) {
        val display: EGLDisplay
        private val context: EGLContext
        val surface: EGLSurface

        init {
            display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            check(display != EGL14.EGL_NO_DISPLAY) { "EGL 디스플레이 없음" }
            val version = IntArray(2)
            check(EGL14.eglInitialize(display, version, 0, version, 1)) { "eglInitialize 실패" }
            val attribList = intArrayOf(
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_ALPHA_SIZE, 8,
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                0x3142, 1, // EGL_RECORDABLE_ANDROID
                EGL14.EGL_NONE
            )
            val configs = arrayOfNulls<EGLConfig>(1)
            val numConfigs = IntArray(1)
            check(
                EGL14.eglChooseConfig(
                    display, attribList, 0, configs, 0, 1, numConfigs, 0
                )
            ) { "eglChooseConfig 실패" }
            val config = configs[0]!!
            val ctxAttribs = intArrayOf(
                EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE
            )
            context = EGL14.eglCreateContext(
                display, config, EGL14.EGL_NO_CONTEXT, ctxAttribs, 0
            )
            val surfAttribs = intArrayOf(EGL14.EGL_NONE)
            surface = EGL14.eglCreateWindowSurface(
                display, config, windowSurface, surfAttribs, 0
            )
        }

        fun makeCurrent() {
            check(EGL14.eglMakeCurrent(display, surface, surface, context)) {
                "eglMakeCurrent 실패"
            }
        }

        fun swapBuffers() {
            EGL14.eglSwapBuffers(display, surface)
        }

        fun release() {
            EGL14.eglMakeCurrent(
                display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE,
                EGL14.EGL_NO_CONTEXT
            )
            EGL14.eglDestroySurface(display, surface)
            EGL14.eglDestroyContext(display, context)
            EGL14.eglTerminate(display)
            windowSurface.release()
        }
    }

    // ---------- GL 렌더러 ----------

    private class GridRenderer {
        private var oesProgram = 0
        private var texProgram = 0
        private var overlayTextureId = 0
        private val quad: FloatBuffer = ByteBuffer
            .allocateDirect(QUAD_COORDS.size * 4)
            .order(ByteOrder.nativeOrder()).asFloatBuffer()
            .apply { put(QUAD_COORDS); position(0) }

        fun init() {
            oesProgram = buildProgram(VERTEX_SHADER, OES_FRAGMENT_SHADER)
            texProgram = buildProgram(VERTEX_SHADER, TEX_FRAGMENT_SHADER)
            val ids = IntArray(1)
            GLES20.glGenTextures(1, ids, 0)
            overlayTextureId = ids[0]
            GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, overlayTextureId)
            GLES20.glTexParameteri(
                GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR
            )
            GLES20.glTexParameteri(
                GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR
            )
            GLES20.glTexParameteri(
                GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE
            )
            GLES20.glTexParameteri(
                GLES20.GL_TEXTURE_2D, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE
            )
        }

        fun updateOverlayText(text: String) {
            val bmp = Bitmap.createBitmap(OUT_W, 96, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            canvas.drawColor(Color.argb(140, 0, 0, 0))
            val paint = Paint().apply {
                color = Color.WHITE
                textSize = 52f
                isAntiAlias = true
                typeface = android.graphics.Typeface.MONOSPACE
            }
            canvas.drawText(text, 32f, 64f, paint)
            GLES20.glBindTexture(GLES20.GL_TEXTURE_2D, overlayTextureId)
            GLUtils.texImage2D(GLES20.GL_TEXTURE_2D, 0, bmp, 0)
            bmp.recycle()
        }

        fun draw(decoders: List<ChannelDecoder>, layout: GridLayout) {
            GLES20.glViewport(0, 0, OUT_W, OUT_H)
            GLES20.glClearColor(0f, 0f, 0f, 1f)
            GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)

            val cells = cellsFor(decoders, layout)
            for ((dec, rect) in cells) {
                drawQuad(
                    oesProgram, GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
                    dec.textureId, dec.texMatrix, rect
                )
            }
            // 하단 오버레이 바
            val identity = FloatArray(16)
            Matrix.setIdentityM(identity, 0)
            GLES20.glEnable(GLES20.GL_BLEND)
            GLES20.glBlendFunc(GLES20.GL_SRC_ALPHA, GLES20.GL_ONE_MINUS_SRC_ALPHA)
            drawQuad(
                texProgram, GLES20.GL_TEXTURE_2D, overlayTextureId, identity,
                Rect(0f, 0f, 1f, 96f / OUT_H)
            )
            GLES20.glDisable(GLES20.GL_BLEND)
        }

        private data class Rect(val x: Float, val y: Float, val w: Float, val h: Float)

        /** 셀 배치: 좌표계는 GL 기준 (x,y = 좌하단, 0~1) */
        private fun cellsFor(
            decoders: List<ChannelDecoder>,
            layout: GridLayout
        ): List<Pair<ChannelDecoder, Rect>> {
            val byCamera = decoders.associateBy { it.input.camera }
            fun pick(vararg cams: Camera): List<ChannelDecoder> =
                cams.mapNotNull { byCamera[it] }

            return when (layout) {
                GridLayout.FRONT_BACK -> {
                    val list = pick(Camera.FRONT, Camera.BACK)
                        .ifEmpty { decoders.take(2) }
                    list.mapIndexed { i, dec ->
                        dec to Rect(i * 0.5f, 0f, 0.5f, 1f)
                    }
                }
                GridLayout.FRONT_FOCUS -> {
                    val front = byCamera[Camera.FRONT] ?: decoders.first()
                    val others = decoders.filter { it !== front }.take(4)
                    val result = ArrayList<Pair<ChannelDecoder, Rect>>()
                    result.add(front to Rect(0f, 0.3f, 1f, 0.7f))
                    if (others.isNotEmpty()) {
                        val w = 1f / others.size
                        others.forEachIndexed { i, dec ->
                            result.add(dec to Rect(i * w, 0f, w, 0.3f))
                        }
                    }
                    result
                }
                GridLayout.GRID_2X2 -> {
                    val list = pick(
                        Camera.FRONT, Camera.BACK,
                        Camera.LEFT_REPEATER, Camera.RIGHT_REPEATER
                    ).ifEmpty { decoders.take(4) }
                    gridCells(list, 2, 2)
                }
                GridLayout.GRID_3X2 -> {
                    val order = listOf(
                        Camera.LEFT_PILLAR, Camera.FRONT, Camera.RIGHT_PILLAR,
                        Camera.LEFT_REPEATER, Camera.BACK, Camera.RIGHT_REPEATER
                    )
                    val list = order.mapNotNull { byCamera[it] }
                        .ifEmpty { decoders }
                    gridCells(list, 3, 2)
                }
            }
        }

        private fun gridCells(
            list: List<ChannelDecoder>, cols: Int, rows: Int
        ): List<Pair<ChannelDecoder, Rect>> {
            val w = 1f / cols
            val h = 1f / rows
            return list.take(cols * rows).mapIndexed { i, dec ->
                val col = i % cols
                val rowFromTop = i / cols
                val y = 1f - (rowFromTop + 1) * h
                dec to Rect(col * w, y, w, h)
            }
        }

        private fun drawQuad(
            program: Int, texTarget: Int, textureId: Int,
            texMatrix: FloatArray, rect: Rect
        ) {
            GLES20.glUseProgram(program)
            val posLoc = GLES20.glGetAttribLocation(program, "aPosition")
            val texLoc = GLES20.glGetAttribLocation(program, "aTexCoord")
            val mvpLoc = GLES20.glGetUniformLocation(program, "uMVPMatrix")
            val texMatLoc = GLES20.glGetUniformLocation(program, "uTexMatrix")
            val samplerLoc = GLES20.glGetUniformLocation(program, "uTexture")

            val mvp = FloatArray(16)
            Matrix.setIdentityM(mvp, 0)
            Matrix.translateM(
                mvp, 0,
                rect.x * 2f - 1f + rect.w,
                rect.y * 2f - 1f + rect.h,
                0f
            )
            Matrix.scaleM(mvp, 0, rect.w, rect.h, 1f)
            GLES20.glUniformMatrix4fv(mvpLoc, 1, false, mvp, 0)
            GLES20.glUniformMatrix4fv(texMatLoc, 1, false, texMatrix, 0)

            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(texTarget, textureId)
            GLES20.glUniform1i(samplerLoc, 0)

            quad.position(0)
            GLES20.glEnableVertexAttribArray(posLoc)
            GLES20.glVertexAttribPointer(posLoc, 2, GLES20.GL_FLOAT, false, 16, quad)
            quad.position(2)
            GLES20.glEnableVertexAttribArray(texLoc)
            GLES20.glVertexAttribPointer(texLoc, 2, GLES20.GL_FLOAT, false, 16, quad)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            GLES20.glDisableVertexAttribArray(posLoc)
            GLES20.glDisableVertexAttribArray(texLoc)
        }

        private fun buildProgram(vertex: String, fragment: String): Int {
            fun shader(type: Int, src: String): Int {
                val id = GLES20.glCreateShader(type)
                GLES20.glShaderSource(id, src)
                GLES20.glCompileShader(id)
                val status = IntArray(1)
                GLES20.glGetShaderiv(id, GLES20.GL_COMPILE_STATUS, status, 0)
                check(status[0] != 0) {
                    "셰이더 컴파일 실패: " + GLES20.glGetShaderInfoLog(id)
                }
                return id
            }
            val program = GLES20.glCreateProgram()
            GLES20.glAttachShader(program, shader(GLES20.GL_VERTEX_SHADER, vertex))
            GLES20.glAttachShader(program, shader(GLES20.GL_FRAGMENT_SHADER, fragment))
            GLES20.glLinkProgram(program)
            val status = IntArray(1)
            GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, status, 0)
            check(status[0] != 0) {
                "프로그램 링크 실패: " + GLES20.glGetProgramInfoLog(program)
            }
            return program
        }

        companion object {
            // x, y, u, v (TRIANGLE_STRIP: 좌하, 우하, 좌상, 우상)
            private val QUAD_COORDS = floatArrayOf(
                -1f, -1f, 0f, 1f,
                1f, -1f, 1f, 1f,
                -1f, 1f, 0f, 0f,
                1f, 1f, 1f, 0f
            )
            private const val VERTEX_SHADER = """
                uniform mat4 uMVPMatrix;
                uniform mat4 uTexMatrix;
                attribute vec4 aPosition;
                attribute vec2 aTexCoord;
                varying vec2 vTexCoord;
                void main() {
                    gl_Position = uMVPMatrix * aPosition;
                    vTexCoord = (uTexMatrix * vec4(aTexCoord, 0.0, 1.0)).xy;
                }
            """
            private const val OES_FRAGMENT_SHADER = """
                #extension GL_OES_EGL_image_external : require
                precision mediump float;
                varying vec2 vTexCoord;
                uniform samplerExternalOES uTexture;
                void main() {
                    gl_FragColor = texture2D(uTexture, vTexCoord);
                }
            """
            private const val TEX_FRAGMENT_SHADER = """
                precision mediump float;
                varying vec2 vTexCoord;
                uniform sampler2D uTexture;
                void main() {
                    gl_FragColor = texture2D(uTexture, vTexCoord);
                }
            """
        }
    }
}
