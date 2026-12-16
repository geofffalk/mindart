package uk.co.visualate.mindart

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // story videos (Inner Lands' sharing)
        StoryEncoderChannel(flutterEngine.dartExecutor.binaryMessenger)
    }
}
