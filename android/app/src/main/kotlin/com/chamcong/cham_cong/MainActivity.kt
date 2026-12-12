package com.chamcong.cham_cong

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.Display
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.charset.StandardCharsets

class MainActivity : FlutterActivity() {
    companion object {
        private const val ICON_CHANNEL = "com.chamcong/app_icon"
        private const val UPDATER_CHANNEL = "com.chamcong/app_updater"
        private const val BACKUP_CHANNEL = "com.chamcong/backup_files"
        private const val REQ_CREATE_BACKUP = 4101
        private const val REQ_OPEN_BACKUP = 4102

        private val ALIAS_MAP = mapOf(
            "pastel_mist" to "com.chamcong.cham_cong.LauncherPastelMist",
            "mint_breeze" to "com.chamcong.cham_cong.LauncherMintBreeze",
            "warm_peach" to "com.chamcong.cham_cong.LauncherWarmPeach",
            "lavender_sky" to "com.chamcong.cham_cong.LauncherLavenderSky",
            "midnight_glass" to "com.chamcong.cham_cong.LauncherMidnightGlass",
            "obsidian_emerald" to "com.chamcong.cham_cong.LauncherObsidianEmerald",
        )
    }

    private var pendingBackupResult: MethodChannel.Result? = null
    private var pendingBackupContent: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestHighRefreshRate()
    }

    override fun onResume() {
        super.onResume()
        requestHighRefreshRate()
    }

    private fun requestHighRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val currentDisplay: Display? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        }
        val activeDisplay = currentDisplay ?: return
        val currentMode = activeDisplay.mode
        val bestMode = activeDisplay.supportedModes
            .filter {
                it.physicalWidth == currentMode.physicalWidth &&
                    it.physicalHeight == currentMode.physicalHeight
            }
            .maxByOrNull { it.refreshRate } ?: return

        val attrs = window.attributes
        if (attrs.preferredDisplayModeId != bestMode.modeId) {
            attrs.preferredDisplayModeId = bestMode.modeId
            window.attributes = attrs
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ICON_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "setIconVariant") {
                    val variant = call.argument<String>("variant") ?: "pastel_mist"
                    val switched = applyIconVariant(variant)
                    result.success(switched)
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getVersionInfo" -> result.success(readInstalledVersion())
                    "canRequestPackageInstalls" -> {
                        val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(granted)
                    }
                    "requestInstallPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                        }
                        result.success(true)
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                        } else {
                            val launched = launchApkInstaller(File(path))
                            result.success(launched)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BACKUP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveJsonFile" -> {
                        val fileName = call.argument<String>("fileName") ?: "timekeeping_backup.json"
                        val content = call.argument<String>("content") ?: ""
                        pendingBackupResult?.success(false)
                        pendingBackupResult = result
                        pendingBackupContent = content
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        startActivityForResult(intent, REQ_CREATE_BACKUP)
                    }
                    "openJsonFile" -> {
                        pendingBackupResult?.success(null)
                        pendingBackupResult = result
                        pendingBackupContent = null
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf("application/json", "text/plain", "application/octet-stream"),
                            )
                        }
                        startActivityForResult(intent, REQ_OPEN_BACKUP)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        when (requestCode) {
            REQ_CREATE_BACKUP -> {
                val res = pendingBackupResult
                val payload = pendingBackupContent
                pendingBackupResult = null
                pendingBackupContent = null
                val uri = data?.data
                if (resultCode == Activity.RESULT_OK && uri != null && payload != null) {
                    try {
                        contentResolver.openOutputStream(uri)?.use { stream ->
                            stream.write(payload.toByteArray(StandardCharsets.UTF_8))
                            stream.flush()
                        }
                        res?.success(true)
                    } catch (e: Exception) {
                        res?.error("WRITE_FAILED", e.message, null)
                    }
                } else {
                    res?.success(false)
                }
            }
            REQ_OPEN_BACKUP -> {
                val res = pendingBackupResult
                pendingBackupResult = null
                pendingBackupContent = null
                val uri = data?.data
                if (resultCode == Activity.RESULT_OK && uri != null) {
                    try {
                        val text = contentResolver.openInputStream(uri)?.use { stream ->
                            stream.bufferedReader(StandardCharsets.UTF_8).readText()
                        }
                        res?.success(text)
                    } catch (e: Exception) {
                        res?.error("READ_FAILED", e.message, null)
                    }
                } else {
                    res?.success(null)
                }
            }
            else -> super.onActivityResult(requestCode, resultCode, data)
        }
    }

    private fun readInstalledVersion(): Map<String, Any> {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode.toInt()
        } else {
            @Suppress("DEPRECATION")
            info.versionCode
        }
        return mapOf(
            "versionName" to (info.versionName ?: "1.0.0"),
            "versionCode" to code,
        )
    }

    private fun launchApkInstaller(apkFile: File): Boolean {
        if (!apkFile.exists()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            val permIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(permIntent)
            return false
        }

        val uri: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            FileProvider.getUriForFile(
                applicationContext,
                "$packageName.fileprovider",
                apkFile,
            )
        } else {
            Uri.fromFile(apkFile)
        }

        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
        return true
    }

    private fun applyIconVariant(variant: String): Boolean {
        val isDebuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (isDebuggable) {
            return false
        }

        val targetClassName = ALIAS_MAP[variant] ?: ALIAS_MAP["pastel_mist"]!!
        val pm = applicationContext.packageManager
        val targetComponent = ComponentName(applicationContext, targetClassName)

        try {
            pm.getActivityInfo(targetComponent, PackageManager.MATCH_DISABLED_COMPONENTS)
        } catch (_: PackageManager.NameNotFoundException) {
            return false
        }

        if (pm.getComponentEnabledSetting(targetComponent) ==
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        ) {
            return true
        }

        pm.setComponentEnabledSetting(
            targetComponent,
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )

        for ((_, className) in ALIAS_MAP) {
            if (className == targetClassName) continue
            val comp = ComponentName(applicationContext, className)
            val state = pm.getComponentEnabledSetting(comp)
            if (state != PackageManager.COMPONENT_ENABLED_STATE_DISABLED) {
                pm.setComponentEnabledSetting(
                    comp,
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
        }
        return true
    }
}
