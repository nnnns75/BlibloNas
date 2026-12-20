package app.bliblonas.core

import com.hierynomus.msdtyp.AccessMask
import com.hierynomus.msfscc.FileAttributes
import com.hierynomus.mssmb2.SMB2CreateDisposition
import com.hierynomus.mssmb2.SMB2ShareAccess
import com.hierynomus.smbj.SMBClient
import com.hierynomus.smbj.SmbConfig
import com.hierynomus.smbj.auth.AuthenticationContext
import com.hierynomus.smbj.session.Session
import com.hierynomus.smbj.share.DiskShare
import com.rapid7.client.dcerpc.mssrvs.ServerService
import com.rapid7.client.dcerpc.transport.SMBTransportFactories
import java.io.Closeable
import java.util.EnumSet
import java.util.UUID
import java.util.concurrent.TimeUnit

data class NasEntry(val name: String, val isDirectory: Boolean, val size: Long)

/** Connexion SMB à un NAS. Les chemins commencent par le nom du partage. */
class Nas(source: Source, password: String) : Closeable {
    private val client = SMBClient(
        SmbConfig.builder().withTimeout(20, TimeUnit.SECONDS).withSoTimeout(30, TimeUnit.SECONDS).build(),
    )
    private val session: Session
    private val shares = HashMap<String, DiskShare>()

    init {
        try {
            val connection = client.connect(source.server, source.serverPort)
            val user = source.user.ifEmpty { "guest" }
            session = connection.authenticate(AuthenticationContext(user, password.toCharArray(), null))
        } catch (e: Exception) {
            client.close()
            throw e
        }
    }

    private fun share(name: String) = shares.getOrPut(name) { session.connectShare(name) as DiskShare }

    private fun split(path: String): Pair<DiskShare, String> {
        val clean = Source.trimmed(path)
        return share(clean.substringBefore('/')) to clean.substringAfter('/', "")
    }

    /** Partages visibles, sans les partages d'administration. */
    fun shares(): List<String> = ServerService(SMBTransportFactories.SRVSVC.getTransport(session)).shares1
        .filter { it.type == 0 }
        .map { it.netName }
        .filter { !it.endsWith("$") }
        .sortedBy { it.lowercase() }

    fun list(folder: String): List<NasEntry> {
        if (Source.trimmed(folder).isEmpty()) return shares().map { NasEntry(it, true, 0) }
        val (share, path) = split(folder)
        return share.list(path)
            .filter { it.fileName != "." && it.fileName != ".." }
            .map {
                val directory = it.fileAttributes and FileAttributes.FILE_ATTRIBUTE_DIRECTORY.value != 0L
                NasEntry(it.fileName, directory, it.endOfFile)
            }
            .sortedWith(compareBy({ !it.isDirectory }, { it.name.lowercase() }))
    }

    fun exists(path: String): Boolean {
        val (share, file) = split(path)
        return share.fileExists(file)
    }

    fun read(path: String): ByteArray {
        val (share, file) = split(path)
        share.openFile(
            file, EnumSet.of(AccessMask.GENERIC_READ), null, SMB2ShareAccess.ALL, SMB2CreateDisposition.FILE_OPEN, null,
        ).use { handle -> return handle.inputStream.use { it.readBytes() } }
    }

    fun write(path: String, data: ByteArray) {
        val (share, file) = split(path)
        share.openFile(
            file, EnumSet.of(AccessMask.GENERIC_WRITE, AccessMask.DELETE), null, SMB2ShareAccess.ALL,
            SMB2CreateDisposition.FILE_OVERWRITE_IF, null,
        ).use { handle -> handle.outputStream.use { it.write(data) } }
    }

    fun delete(path: String) {
        val (share, file) = split(path)
        if (share.fileExists(file)) share.rm(file)
    }

    /** Écrit à côté puis renomme : un appareil coupé en route ne laisse pas un fichier tronqué. */
    fun replace(path: String, data: ByteArray) {
        val temporary = "$path.${UUID.randomUUID()}"
        write(temporary, data)
        val (share, file) = split(temporary)
        val target = Source.trimmed(path).substringAfter('/').replace('/', '\\')
        share.openFile(
            file, EnumSet.of(AccessMask.DELETE, AccessMask.GENERIC_WRITE), null, SMB2ShareAccess.ALL,
            SMB2CreateDisposition.FILE_OPEN, null,
        ).use { it.rename(target, true) }
    }

    /** Lit, fusionne et réécrit un fichier de synchronisation à la racine d'un partage. */
    fun sync(share: String, file: String, local: SyncData): SyncData {
        val path = "$share/$file"
        val exists = exists(path)
        val remote = if (exists) {
            // Fichier illisible : on s'arrête plutôt que d'écraser la progression des autres appareils.
            json.decodeFromString(SyncData.serializer(), read(path).decodeToString())
        } else SyncData()
        val merged = remote.merged(local)
        if (!exists || merged != remote) replace(path, json.encodeToString(SyncData.serializer(), merged).encodeToByteArray())
        return merged
    }

    /** Toutes les vidéos des dossiers choisis, Blu-ray en dossier compris. */
    fun videos(source: Source, previous: List<VideoFile>, progress: (Int) -> Unit = {}): List<VideoFile> {
        val known = previous.associate { it.id to it.addedAt }
        val queue = ArrayDeque(source.scanRoots)
        val files = mutableListOf<VideoFile>()
        val failed = mutableListOf<String>()
        var listed = false
        var failuresInARow = 0
        fun add(path: String, subtitles: List<String> = emptyList()) {
            val file = VideoFile(source.id, path, subtitles)
            files += file.copy(addedAt = known[file.id] ?: System.currentTimeMillis())
        }
        while (queue.isNotEmpty()) {
            val folder = queue.removeFirst()
            val entries = try {
                list(folder)
            } catch (e: Exception) {
                if (!listed && queue.isEmpty()) throw e
                failed += folder
                // Plusieurs échecs de suite : le NAS ne répond plus.
                if (++failuresInARow >= 5) throw e
                continue
            }
            listed = true
            failuresInARow = 0
            val names = entries.filter { !it.isDirectory }.map { it.name }
            val disc = entries.firstOrNull { Library.isDisc(it.name) && it.isDirectory == (it.name.uppercase() == "BDMV") }
            if (disc != null) add("$folder/${disc.name}")
            for (entry in entries) {
                if (Library.isJunk(entry.name)) continue
                if (disc != null && entry.isDirectory && entry.name.uppercase() in discFolders) continue
                val path = "$folder/${entry.name}"
                if (entry.isDirectory) {
                    if (path.count { it == '/' } < 9) queue += path
                } else if (Library.isVideo(entry.name)) {
                    add(path, Library.subtitles(entry.name, names))
                }
            }
            progress(files.size)
        }
        return Library.merge(files, previous.filter { it.sourceId == source.id }, failed)
    }

    /** Le film d'un Blu-ray : le plus gros clip de son dossier STREAM. */
    fun mainClip(disc: String): String {
        val folder = Library.streamFolder(disc)
        val clips = list(folder).filter { it.name.lowercase().endsWith(".m2ts") }
        val best = Library.mainClip(clips.map { it.name to it.size }) ?: error("aucun fichier .m2ts dans $folder")
        return "$folder/$best"
    }

    override fun close() {
        runCatching { shares.values.forEach { it.close() } }
        runCatching { session.close() }
        client.close()
    }

    private companion object {
        val discFolders = setOf("BDMV", "CERTIFICATE", "STREAM", "PLAYLIST", "CLIPINF", "BACKUP", "AUXDATA", "BDJO", "JAR", "META")
    }
}
