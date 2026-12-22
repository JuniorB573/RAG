package bj.codenum.codenum_bj

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val connectivityChannel = "bj.codenum.codenum_bj/connectivity"
    private val shareChannel = "bj.codenum.codenum_bj/share"
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val mainHandler = Handler(Looper.getMainLooper())

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "shareText") {
                    val text = call.argument<String>("text") ?: ""
                    val title = call.argument<String>("title") ?: "CodeNum BJ"
                    val sendIntent = Intent().apply {
                        action = Intent.ACTION_SEND
                        putExtra(Intent.EXTRA_SUBJECT, title)
                        putExtra(Intent.EXTRA_TEXT, text)
                        type = "text/plain"
                    }
                    startActivity(Intent.createChooser(sendIntent, title))
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, connectivityChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    if (events == null) return
                    val emitCurrent = {
                        val online = hasInternetConnection(cm)
                        mainHandler.post { events.success(online) }
                    }
                    emitCurrent()

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        val cb = object : ConnectivityManager.NetworkCallback() {
                            override fun onAvailable(network: Network) {
                                emitCurrent()
                            }

                            override fun onLost(network: Network) {
                                emitCurrent()
                            }

                            override fun onCapabilitiesChanged(
                                network: Network,
                                capabilities: NetworkCapabilities,
                            ) {
                                val online = capabilities.hasCapability(
                                    NetworkCapabilities.NET_CAPABILITY_INTERNET,
                                )
                                mainHandler.post { events.success(online) }
                            }
                        }
                        networkCallback = cb
                        cm.registerDefaultNetworkCallback(cb)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    val cb = networkCallback
                    if (cb != null) {
                        try {
                            cm.unregisterNetworkCallback(cb)
                        } catch (_: Exception) {
                        }
                        networkCallback = null
                    }
                }
            })
    }

    private fun hasInternetConnection(cm: ConnectivityManager): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val net = cm.activeNetwork ?: return false
            val caps = cm.getNetworkCapabilities(net) ?: return false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        } else {
            @Suppress("DEPRECATION")
            cm.activeNetworkInfo?.isConnectedOrConnecting == true
        }
    }
}
