package com.touchkey.app.touchkey

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.touchkey.app.touchkey.channels.TouchKeyMethodChannel
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

object UpdateManager {

    private const val LATEST_RELEASE_API =
        "https://api.github.com/repos/saahil4643/Touchkey/releases/latest"

    fun getAppVersion(context: Context): Pair<String, Long> {
        return try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getPackageInfo(
                    context.packageName,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getPackageInfo(context.packageName, 0)
            }
            val versionName = info.versionName ?: "1.0.0"
            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            Pair(versionName, versionCode)
        } catch (_: Exception) {
            Pair("1.0.0", 1L)
        }
    }

    fun checkForUpdate(context: Context): Map<String, Any?> {
        val (currentVersion, _) = getAppVersion(context)
        val conn = (URL(LATEST_RELEASE_API).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 10_000
            readTimeout = 10_000
            setRequestProperty("Accept", "application/vnd.github+json")
            setRequestProperty("User-Agent", "TouchKey-Android-Updater")
        }

        return try {
            val code = conn.responseCode
            if (code !in 200..299) {
                throw RuntimeException("GitHub API returned HTTP $code")
            }
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            val json = JSONObject(body)
            val tagName = json.optString("tag_name", "")
            val latestVersion = tagName.removePrefix("v").removePrefix("V").trim()
            val releaseNotes = json.optString("body", "")
            val htmlUrl = json.optString("html_url", "")

            var downloadUrl = ""
            var assetName = ""
            var assetSize = 0L

            val assets = json.optJSONArray("assets")
            if (assets != null) {
                for (i in 0 until assets.length()) {
                    val asset = assets.getJSONObject(i)
                    val name = asset.optString("name", "")
                    if (name.endsWith(".apk", ignoreCase = true)) {
                        downloadUrl = asset.optString("browser_download_url", "")
                        assetName = name
                        assetSize = asset.optLong("size", 0L)
                        break
                    }
                }
            }

            val hasUpdate = isNewerVersion(currentVersion, latestVersion) && downloadUrl.isNotEmpty()
            mapOf(
                "hasUpdate" to hasUpdate,
                "currentVersion" to currentVersion,
                "latestVersion" to latestVersion,
                "tagName" to tagName,
                "releaseNotes" to releaseNotes,
                "releaseUrl" to htmlUrl,
                "downloadUrl" to downloadUrl,
                "assetName" to assetName,
                "assetSize" to assetSize
            )
        } finally {
            conn.disconnect()
        }
    }

    fun downloadAndInstall(context: Context, downloadUrl: String): Map<String, Any?> {
        val updatesDir = File(context.cacheDir, "updates").apply { mkdirs() }
        val apkFile = File(updatesDir, "touchkey-update.apk")
        if (apkFile.exists()) apkFile.delete()

        var currentUrl = downloadUrl
        var conn: HttpURLConnection? = null
        var redirects = 0
        while (redirects < 5) {
            val nextConn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                instanceFollowRedirects = true
                connectTimeout = 15_000
                readTimeout = 30_000
                setRequestProperty("User-Agent", "TouchKey-Android-Updater")
            }
            val code = nextConn.responseCode
            if (code in 300..399) {
                val loc = nextConn.getHeaderField("Location")
                nextConn.disconnect()
                if (loc.isNullOrBlank()) break
                currentUrl = loc
                redirects++
            } else {
                conn = nextConn
                break
            }
        }

        if (conn == null) {
            throw RuntimeException("Too many redirects while downloading update.")
        }

        try {
            val code = conn.responseCode
            if (code !in 200..299) {
                throw RuntimeException("Download failed with HTTP $code")
            }
            val totalBytes = conn.contentLength.toLong()
            var downloadedBytes = 0L
            var lastReportedPct = -1

            BufferedInputStream(conn.inputStream, 16 * 1024).use { input ->
                FileOutputStream(apkFile).use { output ->
                    val buffer = ByteArray(16 * 1024)
                    var read = input.read(buffer)
                    while (read != -1) {
                        output.write(buffer, 0, read)
                        downloadedBytes += read
                        val pct = if (totalBytes > 0) {
                            ((downloadedBytes * 100L) / totalBytes).toInt().coerceIn(0, 100)
                        } else {
                            -1
                        }
                        if (pct != lastReportedPct && (pct == -1 || pct % 2 == 0 || pct == 100)) {
                            lastReportedPct = pct
                            TouchKeyMethodChannel.emitEvent(
                                mapOf(
                                    "type" to "update_progress",
                                    "progress" to pct,
                                    "downloadedBytes" to downloadedBytes,
                                    "totalBytes" to totalBytes
                                )
                            )
                        }
                        read = input.read(buffer)
                    }
                    output.flush()
                }
            }
        } finally {
            conn.disconnect()
        }

        return installApkFile(context, apkFile)
    }

    fun installDownloadedUpdate(context: Context): Map<String, Any?> {
        val apkFile = File(File(context.cacheDir, "updates"), "touchkey-update.apk")
        if (!apkFile.exists()) {
            return mapOf("status" to "no_file", "message" to "No downloaded update APK found.")
        }
        return installApkFile(context, apkFile)
    }

    private fun installApkFile(context: Context, apkFile: File): Map<String, Any?> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !context.packageManager.canRequestPackageInstalls()
        ) {
            val settingsIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}")
            ).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            context.startActivity(settingsIntent)
            return mapOf(
                "status" to "permission_required",
                "message" to "Allow 'Install unknown apps' for TouchKey, then tap Install Update."
            )
        }

        val apkUri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            apkFile
        )
        val installIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(apkUri, "application/vnd.android.package-archive")
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION
        }
        context.startActivity(installIntent)
        return mapOf(
            "status" to "installer_launched",
            "message" to "Android package installer opened."
        )
    }

    fun isNewerVersion(current: String, latest: String): Boolean {
        val curParts = parseVersionParts(current)
        val latParts = parseVersionParts(latest)
        val len = maxOf(curParts.size, latParts.size)
        for (i in 0 until len) {
            val c = if (i < curParts.size) curParts[i] else 0
            val l = if (i < latParts.size) latParts[i] else 0
            if (l > c) return true
            if (l < c) return false
        }
        return false
    }

    private fun parseVersionParts(raw: String): List<Int> {
        val clean = raw.trim().removePrefix("v").removePrefix("V").split("-")[0]
        return clean.split(".").map { it.toIntOrNull() ?: 0 }
    }
}
