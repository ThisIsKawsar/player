package com.app.player

import android.view.OrientationEventListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    private var orientationListener: OrientationEventListener? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
