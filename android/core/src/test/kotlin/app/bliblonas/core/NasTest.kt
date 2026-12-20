package app.bliblonas.core

import kotlin.test.*

/** Contre un vrai serveur Samba : scripts/test-android.sh. */
class NasTest {
    private val host = System.getenv("SMB_HOST")
    private val source = Source("S", "NAS", host ?: "absent", user = "test", folders = listOf(Folder("Multimedia/Disque 6to/Films", Category.MOVIES)))

    private fun nas(block: (Nas) -> Unit) {
        if (host == null) return
        Nas(source, "secret").use(block)
    }

    @Test
    fun listsSharesAndScansFoldersAndDiscs() = nas { nas ->
        assertContains(nas.shares(), "Multimedia")
        val files = nas.videos(source, emptyList())
        assertEquals(
            listOf("Multimedia/Disque 6to/Films/Alien ³ BD-50/BDMV", "Multimedia/Disque 6to/Films/Dune (2021).mkv",
                "Multimedia/Disque 6to/Films/Plat/index.bdmv"),
            files.map { it.path }.sorted(),
        )
        assertEquals(listOf("Dune (2021).fr.srt"), files.first { it.path.endsWith("mkv") }.subtitles)
        assertEquals("Multimedia/Disque 6to/Films/Alien ³ BD-50/BDMV/STREAM/00800.m2ts",
            nas.mainClip("Multimedia/Disque 6to/Films/Alien ³ BD-50/BDMV"))
    }

    @Test
    fun syncsThroughAFileAndKeepsADamagedOne() = nas { nas ->
        nas.delete("Multimedia/test-sync.json")
        fun data(path: String) = SyncData(watch = mapOf(path to WatchEntry(100.0, 1000.0, false, 1.0)))
        nas.sync("Multimedia", "test-sync.json", data("a"))
        assertEquals(setOf("a", "é"), nas.sync("Multimedia", "test-sync.json", data("é")).watch.keys)
        assertEquals(setOf("a", "é"), nas.sync("Multimedia", "test-sync.json", SyncData()).watch.keys)
        nas.write("Multimedia/test-sync.json", "abîmé".toByteArray())
        assertFails { nas.sync("Multimedia", "test-sync.json", data("a")) }
        assertEquals("abîmé", nas.read("Multimedia/test-sync.json").decodeToString())
    }
}
