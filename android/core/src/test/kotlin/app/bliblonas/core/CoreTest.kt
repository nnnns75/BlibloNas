package app.bliblonas.core

import kotlin.test.*
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer

class CoreTest {
    private fun resource(name: String) = javaClass.getResource("/$name")!!.readText()

    private fun source(vararg folders: Folder) = Source("S", "NAS", "nas", folders = folders.toList())

    @Test
    fun readsTheSyncFileWrittenByTheAppleApp() {
        val data = json.decodeFromString(SyncData.serializer(), resource("apple-sync.json"))
        assertEquals(600.5, data.watch.getValue("Disque 6to/Films/Alien ³.mkv").position)
        assertTrue(data.favorites.getValue("movie:alien 3:1992").on)
        assertEquals("Noé", data.profiles!!.getValue("B2C3").name)
        assertEquals(Profile.main, data.profiles!!.getValue(Profile.MAIN_ID))
        assertTrue(data.hidden!!.getValue("Disque 6to/Films/x").on)
        assertEquals(data, json.decodeFromString(SyncData.serializer(), json.encodeToString(SyncData.serializer(), data)))
    }

    @Test
    fun titleKeysMatchTheAppleApp() {
        val pairs = json.decodeFromString(ListSerializer(ListSerializer(String.serializer())), resource("apple-normalize.json"))
        for ((title, expected) in pairs) assertEquals(expected, Library.normalize(title), title)
    }

    @Test
    fun parsesNames() {
        val episode = FilenameParser.parse("Series/Dark/Saison 1/Dark S01E02.mkv")
        assertEquals(listOf("Dark", 1, 2), listOf(episode.title, episode.season, episode.episode))
        val movie = FilenameParser.parse("Films/Star Wars Episode 1 (1999).mkv", Category.MOVIES)
        assertEquals(listOf("Star Wars Episode 1", 1999, null), listOf(movie.title, movie.year, movie.episode))
        val anime = FilenameParser.parse("[Groupe] Titre - 27 [1080p].mkv")
        assertEquals(listOf("Titre", 27, true), listOf(anime.title, anime.episode, anime.isAnime))
        val disc = FilenameParser.parse("Films/Alien (1992) BD-50/BDMV", Category.MOVIES)
        assertEquals(listOf("Alien", 1992), listOf(disc.title, disc.year))
    }

    @Test
    fun foldersDecideTheCategory() {
        val s = source(Folder("P/Films", Category.MOVIES), Folder("P/Films/Mangas", Category.ANIME), Folder("V/Series", Category.SERIES))
        assertEquals(listOf("P/Films", "V/Series"), s.scanRoots)
        assertEquals("P", s.syncShare)
        val items = Library.build(
            listOf("V/Series/Dark/01.mkv", "V/Series/Dark/02.mkv", "P/Films/Mangas/Naruto/05.mkv", "P/Films/Dune (2021).mkv")
                .map { VideoFile("S", it) },
            listOf(s), emptyList(),
        )
        assertEquals(listOf("Dark" to MediaKind.SERIES, "Dune" to MediaKind.MOVIE, "Naruto" to MediaKind.ANIME), items.map { it.title to it.kind })
        assertEquals("movie:dune:2021", items[1].id)
    }

    @Test
    fun addressesAreCleaned() {
        val s = Source("S", "n", "smb://moi@nas:4450/partage")
        assertEquals("nas", s.server)
        assertEquals(4450, s.serverPort)
        assertEquals(445, source().serverPort)
    }

    @Test
    fun watchingAndMerging() {
        var watch = WatchStore().record("S/a", 10.0, 100.0)
        assertEquals(0.0, watch.resumePosition("S/a"))
        watch = watch.record("S/a", 40.0, 100.0, at = 10.0)
        assertEquals(40.0, watch.resumePosition("S/a"))
        assertTrue(watch.record("S/a", 95.0, 100.0).isWatched("S/a"))
        val cleared = watch.setWatched(listOf("S/a"), false, at = 20.0)
        assertNull(cleared.updated("S/a"))
        assertFalse(watch.absorb(cleared.exported(source()), source()).updated("S/a") != null)
    }

    @Test
    fun tracksAndDiscs() {
        val tracks = listOf(Track(-1, "Disable"), Track(1, "French forced"), Track(2, "Track 2 - [Français]"), Track(3, "English"))
        assertEquals(1, TrackChooser.subtitle(tracks, Language.FRENCH, SubtitleMode.FORCED_ONLY))
        assertEquals(2, TrackChooser.subtitle(tracks, Language.FRENCH, SubtitleMode.ALWAYS))
        assertEquals(3, TrackChooser.audio(tracks, Language.ENGLISH))
        assertEquals("F/X/STREAM", Library.streamFolder("F/X/index.bdmv"))
        assertEquals("b", Library.mainClip(listOf("a" to 3L, "b" to 9L)))
    }
}
