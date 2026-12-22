package com.app.player

import android.os.Build
import android.view.OrientationEventListener
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var orientationListener: OrientationEventListener? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Player fullscreen: draw beside the camera cutout or keep clear of it.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "playora/display")
            .setMethodCallHandler { call, result ->
                if (call.method == "setCutoutMode") {
                    val fill = call.argument<Boolean>("fill") ?: false
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        val attrs = window.attributes
                        attrs.layoutInDisplayCutoutMode = if (fill) {
                            WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                        } else {
                            WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT
                        }
                        window.attributes = attrs
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // Streams how the device is physically held ("portrait",
        // "landscapeLeft", "landscapeRight"), even while the UI is pinned to
        // one orientation. The player uses it to follow the sensor again.
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "playora/device_orientation")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    var last: String? = null
                    val listener = object : OrientationEventListener(this@MainActivity) {
                        override fun onOrientationChanged(degrees: Int) {
                            if (degrees == ORIENTATION_UNKNOWN) return // lying flat
                            // Gaps between ranges give hysteresis near the diagonals.
                            val pose = when (degrees) {
                                in 0..30, in 330..359 -> "portrait"
                                in 240..300 -> "landscapeLeft"   // top edge to the left
                                in 60..120 -> "landscapeRight"   // top edge to the right
                                else -> return
                            }
                            if (pose != last) {
                                last = pose
                                events.success(pose)
                            }
                        }
                    }
                    orientationListener?.disable()
                    orientationListener = listener
                    if (listener.canDetectOrientation()) listener.enable()
                }

                override fun onCancel(arguments: Any?) {
                    orientationListener?.disable()
                    orientationListener = null
                }
            })
    }

    override fun onDestroy() {
        orientationListener?.disable()
        orientationListener = null
        super.onDestroy()
    }
}
