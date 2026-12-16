package com.mini.teslacamviewer.export

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import java.nio.ByteBuffer

/**
 * 같은 채널의 연속 클립을 재인코딩 없이 이어 붙인다.
 * 코덱 파라미터가 동일한 테슬라 클립끼리만 정상 동작한다.
 */
object MergeExporter {

    fun merge(
        context: Context,
        inputs: List<Uri>,
        outputUri: Uri,
        onProgress: (Int) -> Unit
    ) {
        require(inputs.isNotEmpty()) { "입력 파일이 없습니다" }
        val pfd = context.contentResolver.openFileDescriptor(outputUri, "w")
            ?: throw IllegalStateException("출력 파일을 열 수 없습니다")
        var muxer: MediaMuxer? = null
        try {
            muxer = MediaMuxer(pfd.fileDescriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var outTrack = -1
            var timeOffsetUs = 0L
            val buffer = ByteBuffer.allocate(2 * 1024 * 1024)
            val info = android.media.MediaCodec.BufferInfo()

            inputs.forEachIndexed { index, uri ->
                val extractor = MediaExtractor()
                try {
                    extractor.setDataSource(context, uri, null)
                    var videoTrack = -1
                    var format: MediaFormat? = null
                    for (i in 0 until extractor.trackCount) {
                        val f = extractor.getTrackFormat(i)
                        val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
                        if (mime.startsWith("video/")) {
                            videoTrack = i
                            format = f
                            break
                        }
                    }
                    check(videoTrack >= 0 && format != null) { "비디오 트랙이 없습니다: $uri" }
                    if (outTrack < 0) {
                        outTrack = muxer.addTrack(format)
                        muxer.start()
                    }
                    extractor.selectTrack(videoTrack)
                    var lastTimeUs = 0L
                    while (true) {
                        val size = extractor.readSampleData(buffer, 0)
                        if (size < 0) break
                        info.offset = 0
                        info.size = size
                        info.presentationTimeUs = timeOffsetUs + extractor.sampleTime
                        info.flags = if (extractor.sampleFlags and
                            MediaExtractor.SAMPLE_FLAG_SYNC != 0
                        ) {
                            android.media.MediaCodec.BUFFER_FLAG_KEY_FRAME
                        } else 0
                        muxer.writeSampleData(outTrack, buffer, info)
                        lastTimeUs = extractor.sampleTime
                        if (!extractor.advance()) break
                    }
                    // 다음 클립 시작점을 마지막 프레임 뒤로 (약 1프레임 간격)
                    timeOffsetUs += lastTimeUs + 33_333L
                } finally {
                    extractor.release()
                }
                onProgress(((index + 1) * 100) / inputs.size)
            }
        } finally {
            runCatching { muxer?.stop() }
            runCatching { muxer?.release() }
            runCatching { pfd.close() }
        }
    }
}
