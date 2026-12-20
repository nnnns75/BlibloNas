"""Remplit l'application du simulateur avec une bibliothèque inventée.
Usage : seed.py <dossier de données de l'application>"""
import json, os, plistlib, shutil, sys, time, uuid

data = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
caches = os.path.join(data, "Library", "Caches")
art = os.path.join(caches, "demo")
shutil.copytree(os.path.join(here, "art"), art, dirs_exist_ok=True)

SOURCE = str(uuid.UUID("11111111-2222-3333-4444-555555555555"))
NOW = time.time() - 978307200  # les dates Swift partent de 2001
files, items = [], []


def add(key, kind, title, year, paths, genres, overview, collection=None):
    entries = []
    for path, season, episode in paths:
        file = {"sourceID": SOURCE, "path": path, "subtitles": [], "addedAt": NOW - 3600 * len(files)}
        files.append(file)
        entry = {"file": file}
        if episode is not None:
            entry.update(season=season, episode=episode)
        entries.append(entry)
    metadata = {"title": title, "overview": overview, "year": year, "genres": genres,
                "poster": "file://%s/%s-poster.jpg" % (art, key), "backdrop": "file://%s/%s-back.jpg" % (art, key),
                "cast": ["Camille Ardent", "Noé Verlaine", "Inès Calder"]}
    if collection:
        metadata["collection"] = collection
    items.append({"id": "%s:%s" % (kind, key), "kind": kind, "title": title, "year": year, "entries": entries,
                  "metadata": metadata, "episodeTitles": {}, "fixedKind": True})


def movie(key, title, year, genres, overview, collection=None):
    add(key, "movie", title, year, [("Films/%s (%d).mkv" % (title, year), None, None)], genres, overview, collection)


movie("aurore", "L'Aurore de Verre", 2024, ["Science-Fiction", "Aventure"],
      "Sur une station suspendue au-dessus des nuages, une cartographe découvre qu'une ville entière a disparu des relevés.")
movie("phare", "Le Phare Oublié", 2022, ["Mystère", "Drame"],
      "Un gardien revient sur l'île de son enfance, où la lumière s'allume encore chaque nuit.")
movie("orbite1", "Orbite", 2019, ["Science-Fiction"], "Un équipage perd le contact avec la Terre.", "Orbite - Saga")
movie("orbite2", "Orbite II", 2023, ["Science-Fiction"], "Le signal revient, quatre ans plus tard.", "Orbite - Saga")
movie("jardin", "Jardin d'Hiver", 2021, ["Drame"], "Trois générations autour d'une serre abandonnée.")
movie("cargo", "Cargo de Nuit", 2020, ["Thriller"], "Une traversée, un passager de trop.")
add("quartier", "series", "Quartier Nord", 2023,
    [("Séries/Quartier Nord/Saison 1/Quartier Nord S01E%02d.mkv" % n, 1, n) for n in range(1, 7)],
    ["Policier", "Drame"], "Une brigade de nuit dans un port qui ne dort jamais.")
add("marees", "series", "Les Marées", 2022,
    [("Séries/Les Marées/Saison 1/Les Marées S01E%02d.mkv" % n, 1, n) for n in range(1, 5)],
    ["Drame"], "Un village rythmé par la mer.")
add("kitsune", "anime", "Lame du Renard", 2021,
    [("Mangas/Lame du Renard/%02d.mkv" % n, 1, n) for n in range(1, 13)],
    ["Animation", "Action"], "Une apprentie forgeronne poursuit un sabre qui parle.")
add("nuage", "anime", "Ciel Mécanique", 2020,
    [("Mangas/Ciel Mécanique/%02d.mkv" % n, 1, n) for n in range(1, 13)],
    ["Animation", "Aventure"], "Deux pilotes réparent le ciel, pièce par pièce.")

with open(os.path.join(caches, "library.json"), "w") as out:
    json.dump({"files": files, "items": items}, out)

sources = [{"id": SOURCE, "name": "Mon NAS", "proto": "smb", "host": "nas.local", "path": "", "user": "salon",
            "isAnime": False, "folders": [{"path": "Multimedia/Films", "category": "movies"},
                                          {"path": "Multimedia/Séries", "category": "series"},
                                          {"path": "Multimedia/Mangas", "category": "anime"}]}]


def progress(index, position, duration, watched=False):
    f = items[index]["entries"][0]["file"]
    return f["sourceID"] + "/" + f["path"], {"position": position, "duration": duration,
                                             "watched": watched, "updated": NOW - index}


watch = {"entries": dict([progress(0, 2900, 7100), progress(6, 1100, 2900), progress(4, 0, 0, True)])}
people = {}
for n, (key, name, avatar) in enumerate([("principal", "Camille", 0), ("b", "Noé", 4), ("c", "Inès", 8)]):
    people[key] = {"id": key, "name": name, "avatar": avatar, "created": n, "updated": n, "deleted": False}
preferences = os.path.join(data, "Library", "Preferences")
os.makedirs(preferences, exist_ok=True)
with open(os.path.join(preferences, "app.bliblonas.essai.plist"), "wb") as out:
    plistlib.dump({"sources": json.dumps(sources).encode(), "watch": json.dumps(watch).encode(),
                   "favorites": json.dumps(["movie:aurore", "anime:kitsune"]).encode(),
                   "profiles": json.dumps(people).encode()}, out)
