package app.medrecall.medrecall

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var result: MethodChannel.Result? = null
    private var payload: String? = null
    private var requestedMinutes = -1
    private val files = Executors.newSingleThreadExecutor()
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        Reminders.restoreOnLaunch(this)
        MethodChannel(engine.dartExecutor.binaryMessenger, "app.medrecall/local").setMethodCallHandler { call, reply ->
            if (result != null) {
                reply.error("busy", "Finish the current device action first.", null)
                return@setMethodCallHandler
            }
            try {
                when (call.method) {
                    "reminderTime" -> reply.success(Reminders.time(this))
                    "setReminder" -> {
                        val minutes = call.arguments as Int
                        if (minutes >= 0 && Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            result = reply
                            requestedMinutes = minutes
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 72)
                        } else {
                            Reminders.set(this, minutes)
                            reply.success(true)
                        }
                    }
                    "export", "import" -> {
                        val writing = call.method == "export"
                        result = reply
                        payload = if (writing) call.arguments as String else null
                        val intent = Intent(if (writing) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                            .setType("application/json").addCategory(Intent.CATEGORY_OPENABLE)
                            .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                        if (writing) intent.putExtra(Intent.EXTRA_TITLE, "medrecall-backup.json")
                        startActivityForResult(intent, if (writing) 70 else 71)
                    }
                    else -> reply.notImplemented()
                }
            } catch (e: Exception) {
                result = null
                payload = null
                reply.error("device", e.localizedMessage, null)
            }
        }
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grants)
        if (requestCode != 72) return
        val granted = grants.firstOrNull() == PackageManager.PERMISSION_GRANTED
        val reply = result
        result = null
        if (granted) Reminders.set(this, requestedMinutes)
        reply?.success(granted)
    }
    @Deprecated("Android activity result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode !in 70..71) return
        val reply = result ?: return
        val content = payload
        result = null
        payload = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { reply.success(null); return }
        files.execute {
            try {
                val value: Any = if (requestCode == 70) {
                    requireNotNull(contentResolver.openOutputStream(uri, "wt")).bufferedWriter().use { it.write(requireNotNull(content)) }
                    true
                } else {
                    requireNotNull(contentResolver.openInputStream(uri)).bufferedReader().use { reader ->
                        val text = StringBuilder()
                        val buffer = CharArray(8192)
                        while (true) {
                            val count = reader.read(buffer)
                            if (count < 0) break
                            require(text.length + count <= 64000000) { "Backup is too large." }
                            text.append(buffer, 0, count)
                        }
                        text.toString()
                    }
                }
                runOnUiThread { reply.success(value) }
            } catch (e: Exception) {
                runOnUiThread { reply.error("document", e.localizedMessage, null) }
            }
        }
    }
    override fun onDestroy() {
        files.shutdown()
        super.onDestroy()
    }
}
