package com.nasipadang.pos.sync

import android.content.Context
import android.util.AtomicFile
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.nasipadang.pos.data.PosDatabase
import com.nasipadang.pos.data.catalog
import com.nasipadang.pos.data.decodeCatalog
import com.nasipadang.pos.data.decodeExpenses
import com.nasipadang.pos.data.encodeCatalog
import com.nasipadang.pos.data.encodeSnapshot
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import java.util.concurrent.TimeUnit

object SyncSettings {
    internal val syncMutex = Mutex()
    fun prefs(context: Context) = context.getSharedPreferences("pos_sync", Context.MODE_PRIVATE)
    fun outbox(context: Context) = AtomicFile(context.filesDir.resolve("sync-outbox.json"))

    suspend fun configure(context: Context, endpoint: String) = syncMutex.withLock {
        val url = endpoint.trim().trimEnd('/')
        require(url.startsWith("https://") && URL(url).host.isNotBlank()) { "Enter a full HTTPS service address." }
        val prefs = prefs(context)
        if (prefs.getString("endpoint", "") != url) {
            prefs.edit().clear().putString("endpoint", url).putString("deviceId", UUID.randomUUID().toString()).commit()
            outbox(context).delete()
        }
        schedule(context)
        runNow(context)
    }

    private fun constraints() = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()

    fun schedule(context: Context) {
        val work = PeriodicWorkRequestBuilder<PosSyncWorker>(15, TimeUnit.MINUTES).setConstraints(constraints()).build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork("pos-periodic-sync", ExistingPeriodicWorkPolicy.UPDATE, work)
    }

    fun runNow(context: Context) {
        val work = OneTimeWorkRequestBuilder<PosSyncWorker>().setConstraints(constraints()).build()
        WorkManager.getInstance(context).enqueueUniqueWork("pos-sync-now", ExistingWorkPolicy.KEEP, work)
    }

    suspend fun resolve(context: Context, useService: Boolean) = syncMutex.withLock {
        val prefs = prefs(context)
        val remote = prefs.getString("conflictCatalog", null) ?: return@withLock
        val revision = prefs.getInt("conflictRevision", 0)
        if (useService) {
            PosDatabase.get(context).posDao().replaceCatalog(decodeCatalog(remote))
        }
        check(prefs.edit().putString("lastCatalog", remote).putInt("catalogRevision", revision)
            .remove("conflictCatalog").remove("conflictRevision").putString("status", "Catalog conflict resolved.").commit())
        outbox(context).delete()
        runNow(context)
    }
}

class PosSyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = SyncSettings.syncMutex.withLock { sync() }

    private suspend fun sync(): Result {
        val context = applicationContext
        val prefs = SyncSettings.prefs(context)
        val endpoint = prefs.getString("endpoint", null) ?: return Result.success()
        val file = SyncSettings.outbox(context)
        val dao = PosDatabase.get(context).posDao()
        return try {
            val request = if (file.baseFile.exists()) {
                JSONObject(file.openRead().bufferedReader().use { it.readText() })
            } else {
                val snapshot = dao.readSnapshot()
                val catalog = encodeCatalog(snapshot.catalog())
                val device = prefs.getString("deviceId", null) ?: UUID.randomUUID().toString().also {
                    check(prefs.edit().putString("deviceId", it).commit())
                }
                val body = JSONObject()
                    .put("eventId", UUID.randomUUID().toString())
                    .put("deviceId", device)
                    .put("baseCatalogRevision", if (prefs.contains("catalogRevision")) prefs.getInt("catalogRevision", 0) else JSONObject.NULL)
                    .put("catalogChanged", !prefs.contains("conflictCatalog") && prefs.getString("lastCatalog", null) != catalog)
                    .put("snapshot", JSONObject(encodeSnapshot(snapshot)))
                val stream = file.startWrite()
                try {
                    stream.write(body.toString().toByteArray(Charsets.UTF_8))
                    file.finishWrite(stream)
                } catch (e: Exception) {
                    file.failWrite(stream)
                    throw e
                }
                body
            }
            val connection = URL(endpoint + "/api/tablet-sync").openConnection() as HttpURLConnection
            connection.requestMethod = "POST"
            connection.connectTimeout = 30000
            connection.readTimeout = 60000
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            val response = try {
                connection.outputStream.use { it.write(request.toString().toByteArray(Charsets.UTF_8)) }
                check(connection.responseCode in 200..299) { "Service returned an unsuccessful response." }
                JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
            } finally {
                connection.disconnect()
            }
            if (prefs.getString("endpoint", null) != endpoint) return Result.success()
            response.optJSONArray("expenses")?.let { dao.mergeExpenses(decodeExpenses(it)) }
            val remote = encodeCatalog(decodeCatalog(response.getJSONObject("catalog").toString()))
            val revision = response.getInt("catalogRevision")
            val queued = request.getJSONObject("snapshot")
            val queuedCatalog = encodeCatalog(decodeCatalog(JSONObject().put("format", "nasipadang-catalog")
                .put("version", 1).put("categories", queued.getJSONArray("categories"))
                .put("foods", queued.getJSONArray("foods")).toString()))
            val currentCatalog = encodeCatalog(dao.readSnapshot().catalog())
            val conflict = response.getBoolean("catalogConflict") || prefs.contains("conflictCatalog") ||
                (currentCatalog != queuedCatalog && remote != queuedCatalog)
            val edit = prefs.edit()
            if (conflict) {
                edit.putString("conflictCatalog", remote).putInt("conflictRevision", revision)
                    .putString("status", "Menu conflict. Choose which menu to keep in Data exchange.")
            } else {
                if (currentCatalog == queuedCatalog && currentCatalog != remote) dao.replaceCatalog(decodeCatalog(remote))
                edit.putString("lastCatalog", remote).putInt("catalogRevision", revision)
                    .putString("status", "Last sync: " + java.text.DateFormat.getDateTimeInstance().format(java.util.Date()))
            }
            check(edit.commit())
            file.delete()
            Result.success()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            prefs.edit().putString("status", "Sync could not finish. The pending copy will be retried.").commit()
            Result.retry()
        }
    }
}
