package com.spysense.privacy

import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.pytorch.IValue
import org.pytorch.Module
import org.pytorch.Tensor
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "com.spysense.privacy/ml"
    private val executor = Executors.newSingleThreadExecutor()

    @Volatile
    private var module: Module? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "loadModel" -> {
                        val assetPath = call.argument<String>("assetPath")
                            ?: "assets/ml/best_model.torchscript.pt"
                        executor.execute {
                            try {
                                val modelPath = copyAssetToFilesDir(assetPath, "best_model.torchscript.pt")
                                module = Module.load(modelPath)
                                runOnUiThread { result.success(true) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("MODEL_LOAD_ERROR", e.message, null)
                                }
                            }
                        }
                    }

                    "predict" -> {
                        val loaded = module
                        if (loaded == null) {
                            result.error("MODEL_NOT_LOADED", "Call loadModel before predict.", null)
                            return@setMethodCallHandler
                        }

                        val rawInput = call.argument<Any>("input")
                        val floatInput: FloatArray? = when (rawInput) {
                            is FloatArray -> rawInput
                            is DoubleArray -> FloatArray(rawInput.size) { rawInput[it].toFloat() }
                            is List<*> -> FloatArray(rawInput.size) { (rawInput[it] as Number).toFloat() }
                            else -> null
                        }

                        if (floatInput == null || floatInput.size != 3 * 224 * 224) {
                            result.error(
                                "INVALID_INPUT",
                                "Expected 3*224*224 float tensor, got ${floatInput?.size}.",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        executor.execute {
                            try {
                                val inputTensor = Tensor.fromBlob(
                                    floatInput,
                                    longArrayOf(1L, 3L, 224L, 224L)
                                )
                                val outputTensor = loaded.forward(IValue.from(inputTensor)).toTensor()
                                val logits = outputTensor.dataAsFloatArray
                                val outList = logits.map { it.toDouble() }
                                runOnUiThread { result.success(outList) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("INFERENCE_ERROR", e.message, null)
                                }
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun copyAssetToFilesDir(assetPath: String, fileName: String): String {
        val outFile = File(filesDir, fileName)
        val lookupKey = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(assetPath)
        assets.open(lookupKey).use { inputStream ->
            FileOutputStream(outFile).use { outputStream ->
                inputStream.copyTo(outputStream)
            }
        }
        return outFile.absolutePath
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}
