package dev.wallrace.game

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val replays = getSharedPreferences("wallrace_replays", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wallrace/replays")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "list" -> result.success(replays.all.values.filterIsInstance<String>())
                    "save" -> {
                        val entry = call.arguments as? List<*>
                        val id = entry?.getOrNull(0) as? String
                        val replay = entry?.getOrNull(1) as? String
                        if (id == null || replay == null) {
                            result.error("invalid_replay", "Replay ID and content are required.", null)
                        } else {
                            replays.edit().putString(id, replay).apply()
                            result.success(null)
                        }
                    }
                    "delete" -> {
                        val id = call.arguments as? String
                        if (id == null) {
                            result.error("invalid_replay", "A replay ID is required.", null)
                        } else {
                            replays.edit().remove(id).apply()
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
