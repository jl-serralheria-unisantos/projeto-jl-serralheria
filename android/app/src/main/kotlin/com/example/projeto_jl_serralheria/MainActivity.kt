package com.example.projeto_jl_serralheria

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val prefs = getSharedPreferences("jl-operacoes", MODE_PRIVATE)
        MethodChannel(
            messenger,
            "jl.serralheria/operacoes",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            val salvo = when (call.method) {
                "ler" -> {
                    val prefixo = call.arguments as String
                    result.success(prefs.all.filterKeys { it.startsWith(prefixo) })
                    return@setMethodCallHandler
                }
                "gravar" -> prefs.edit()
                    .putString(call.argument<String>("chave"), call.argument<String>("estado"))
                    .commit()
                "remover" -> prefs.edit().remove(call.arguments as String).commit()
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            if (salvo) result.success(null)
            else result.error("storage", "Não foi possível registrar a operação localmente.", null)
        }
    }
}
