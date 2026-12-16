package com.mini.teslacamviewer.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import org.osmdroid.tileprovider.tilesource.TileSourceFactory
import org.osmdroid.util.BoundingBox
import org.osmdroid.util.GeoPoint
import org.osmdroid.views.MapView
import org.osmdroid.views.overlay.Marker
import org.osmdroid.views.overlay.Polyline

/**
 * osmdroid 지도: 이동 경로(폴리라인) + 현재 위치 마커.
 * points: (위도, 경도) 목록, currentIndex: 현재 위치 인덱스
 */
@Composable
fun RouteMap(
    points: List<Pair<Double, Double>>,
    current: Pair<Double, Double>?,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val mapView = remember {
        MapView(context).apply {
            setTileSource(TileSourceFactory.MAPNIK)
            setMultiTouchControls(true)
            controller.setZoom(16.0)
        }
    }
    val marker = remember { Marker(mapView) }
    val polyline = remember {
        Polyline().apply {
            outlinePaint.color = android.graphics.Color.RED
            outlinePaint.strokeWidth = 6f
        }
    }

    DisposableEffect(Unit) {
        onDispose { mapView.onDetach() }
    }

    AndroidView(
        factory = { mapView },
        modifier = modifier,
        update = { map ->
            if (points.isNotEmpty()) {
                val geoPoints = points.map { GeoPoint(it.first, it.second) }
                polyline.setPoints(geoPoints)
                if (!map.overlays.contains(polyline)) map.overlays.add(polyline)
                if (!map.overlays.contains(marker)) map.overlays.add(marker)
                if (map.zoomLevelDouble < 10) {
                    runCatching {
                        map.zoomToBoundingBox(
                            BoundingBox.fromGeoPoints(geoPoints), false, 60
                        )
                    }
                }
            }
            if (current != null) {
                marker.position = GeoPoint(current.first, current.second)
                marker.setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_CENTER)
                map.controller.setCenter(marker.position)
            }
            map.invalidate()
        }
    )
}
