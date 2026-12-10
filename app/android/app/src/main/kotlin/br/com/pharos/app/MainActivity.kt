package br.com.pharos.app

import android.os.StatFs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pharos/espaco")
            .setMethodCallHandler { chamada, resposta ->
                if (chamada.method == "livres") {
                    resposta.success(StatFs(filesDir.path).availableBytes)
                } else {
                    resposta.notImplemented()
                }
            }
    }
}
