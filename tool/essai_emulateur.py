#!/usr/bin/env python3
"""Essaie l'APK sur un émulateur, comme un utilisateur.

Vérifie surtout ce que les tests Flutter ne voient pas : la musique continue dans
une autre appli, écran éteint, appli balayée et en mode avion.
Utilisation : essai_emulateur.py fichier.apk dossier_captures
"""
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

APK, CAPTURES = sys.argv[1], Path(sys.argv[2])
PAQUET = "fr.aurelienmendes.sillon"
MORCEAUX = [
    # dossier, fichier, titre, artiste, album, piste, secondes, couleurs de pochette
    ("Music/Marée haute", "01.mp3", "Départ à l'aube", "Les Embruns", "Marée haute", 1, 200, "0x1f6e8c", "0xcfeaf0"),
    ("Music/Marée haute", "02.mp3", "Écume", "Les Embruns", "Marée haute", 2, 185, "0x1f6e8c", "0xcfeaf0"),
    ("Music/Marée haute", "03.mp3", "Le phare", "Les Embruns", "Marée haute", 3, 240, "0x1f6e8c", "0xcfeaf0"),
    ("Music/Minuit", "nuit.flac", "Rue déserte", "Clara Vence", "Minuit dix", 1, 210, "0x7a1f4b", "0xffa45c"),
    ("Music/Minuit", "taxi.m4a", "Dernier taxi", "Clara Vence", "Minuit dix", 2, 170, "0x7a1f4b", "0xffa45c"),
    ("Download", "prise_studio.mp3", None, None, None, None, 95, None, None),
    # Vrai titre et vraie durée (le son, lui, est un simple bip) : essaie la recherche en ligne.
    ("Download", "Daft Punk - Get Lucky (Official Audio) ft. Pharrell Williams, Nile Rodgers.mp3", None, None, None, None, 369, None, None),
    ("Download", "CUISSE LA  -  WIPITIPITI  - Les Aiglons.mp3", None, None, None, None, 444, None, None),
    ("Download", "John Noseda - Climax [Moustache Records].mp3", None, None, None, None, 344, None, None),
    ("Download", "Alley Oop (From the Movie GOAT).mp3", "Alley Oop (From the Movie GOAT)", "Chris Patrick", None, None, 184, None, None),
    ("Download", "Pochy Familia Y Su Coco Band - Ya Se Me Olvido Tu Nombre (1995) [OficialMusicRD].mp3", None, None, None, None, 218, None, None),
    ("Download", "Descarga '73 - Daniel Diaz y Jafet Murguia.mp3", None, None, None, None, 435, None, None),
    ("Download", "valery.mp3", "Aimons-nous vivants", "François Valéry", "Aimons-nous vivants", None, 120, None, None),
    ("Download", "organisee.mp3", "Bande organisée", "SCH, Kofs, Jul, Naps, Soso Maness, Elams, Solda & Houari", "13 Organisé", None, 130, None, None),
    ("Download", "delivree.mp3", "Libérée, délivrée", "Anaïs Delva", "La Reine des neiges", None, 125, None, None),
    ("Download", "zebre.ogg", "Zèbre", "Oscar Lune", "Savane", 1, 150, None, None),
]


def adb(*args, **kw):
    r = subprocess.run(["adb", *args], capture_output=True, text=True, timeout=120, **kw)
    return r.stdout + r.stderr


def shell(cmd):
    return adb("shell", cmd)


rates = []


def echec(message):
    """Note le problème et continue : une seule exécution doit tout montrer."""
    rates.append(message)
    capture(f"echec-{len(rates)}")
    print(f"::error::{message}", flush=True)


def bilan():
    if not rates:
        return
    print(shell("logcat -d -b crash | tail -60"))
    print(shell("logcat -d -s flutter AndroidRuntime ExoPlayerImplInternal | tail -60"))
    print(shell("dumpsys media_session | head -60"))
    sys.exit(1)


def capture(nom):
    CAPTURES.mkdir(exist_ok=True)
    png = subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True).stdout
    (CAPTURES / f"{nom}.png").write_bytes(png)


def ecran():
    for _ in range(4):
        shell("uiautomator dump /sdcard/ecran.xml")
        brut = shell("cat /sdcard/ecran.xml")
        try:
            return list(ET.fromstring(brut[brut.index("<?xml"):]).iter("node"))
        except (ValueError, ET.ParseError):
            time.sleep(1)
    return []


def trouver(texte, attente=20):
    fin = time.time() + attente
    cherche = texte.casefold()
    vus = []
    while True:
        noeuds = ecran()
        vus = [n.get("text") or n.get("content-desc") or "" for n in noeuds]
        # Les plus petits d'abord : le bouton plutôt que la page qui le contient.
        # Du plus précis au plus large : « Allow » avant « Allow Sillon to… », et le
        # morceau « Écume » avant son bouton « Options pour Écume ».
        ok = []
        for test in (lambda v: v == cherche, lambda v: v.startswith(cherche), lambda v: cherche in v):
            ok = ok or [n for n, v in zip(noeuds, vus) if test(v.casefold())]
        if ok:
            def aire(n):
                a = list(map(int, re.findall(r"\d+", n.get("bounds"))))
                return (a[2] - a[0]) * (a[3] - a[1])
            a = list(map(int, re.findall(r"\d+", min(ok, key=aire).get("bounds"))))
            return (a[0] + a[2]) // 2, (a[1] + a[3]) // 2
        if time.time() > fin:
            print("À l'écran :", [v for v in vus if v])
            return None
        time.sleep(1)


def toucher(texte):
    p = trouver(texte, 8)
    # Plus bas dans la liste, sinon plus haut.
    for de, a in [(1500, 900)] * 4 + [(900, 1700)] * 6:
        if p:
            break
        shell(f"input swipe 500 {de} 500 {a} 300")
        time.sleep(1)
        p = trouver(texte, 0)
    if not p:
        return echec(f"« {texte} » introuvable à l'écran")
    shell(f"input tap {p[0]} {p[1]}")
    time.sleep(2)


def session():
    s = shell("dumpsys media_session")
    i = s.find(f"package={PAQUET}")
    return s[i:i + 2500] if i >= 0 else ""


def joue():
    return "state=PLAYING" in session()


def titre():
    m = re.search(r"description=([^\n]*)", session())
    return m[1] if m else ""


def position():
    m = re.search(r"PlaybackState \{state=\w+\(\d\), position=(\d+)", session())
    return int(m[1]) if m else -1


def verifier(ok, quoi):
    if not ok:
        return echec(f"Raté : {quoi}")
    print("OK :", quoi, flush=True)


def fabriquer():
    d = Path("musique")
    for n, (dossier, fichier, nom, artiste, album, piste, duree, c1, c2) in enumerate(MORCEAUX):
        f = d / dossier / fichier
        f.parent.mkdir(parents=True, exist_ok=True)
        cmd = ["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", f"sine=frequency={220 + 55 * n}:duration={duree}"]
        if c1 and not fichier.endswith("m4a"):
            img = d / f"{c1}.jpg"
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i",
                            f"gradients=s=600x600:c0={c1}:c1={c2}:x0=0:y0=0:x1=600:y1=600", "-frames:v", "1", str(img)],
                           check=True)
            cmd += ["-i", str(img), "-map", "0:a", "-map", "1:v", "-c:v", "copy", "-disposition:v", "attached_pic"]
        for k, v in (("title", nom), ("artist", artiste), ("album", album), ("track", piste)):
            if v:
                cmd += ["-metadata", f"{k}={v}"]
        subprocess.run([*cmd, str(f)], check=True)
        shell(f'mkdir -p "/sdcard/{dossier}"')
        print(adb("push", str(f), f"/sdcard/{dossier}/{fichier}").strip().splitlines()[-1])
    shell("content call --uri content://media --method scan_volume --arg external_primary")
    time.sleep(3)
    print(shell("content query --uri content://media/external/audio/media "
                "--projection _display_name:title:duration:is_music:_size"))


# L'émulateur de la CI est lent juste après son démarrage : on cache les « ne répond
# pas » du système et on le laisse se poser. Nos plantages se lisent dans logcat.
shell("settings put global hide_error_dialogs 1")
time.sleep(45)
fabriquer()
for bouton in ("Wait",):
    if (p := trouver(bouton, 1)):
        shell(f"input tap {p[0]} {p[1]}")
adb("logcat", "-c")
r = adb("install", APK)
verifier("Success" in r, "installation")

shell(f"am start -W -n {PAQUET}/.MainActivity")
time.sleep(8)
capture("01-accord")
toucher("Autoriser l'accès")
toucher("Allow")
verifier(trouver("Départ à l'aube"), "les morceaux du téléphone s'affichent")
time.sleep(2)
capture("02-titres")
for i, onglet in enumerate(("Albums", "Artistes", "Dossiers"), 3):
    toucher(onglet)
    capture(f"0{i}-{onglet.lower()}")
toucher("Titres")

toucher("Écume")
time.sleep(4)
verifier(joue() and "Écume" in titre(), "lecture au toucher")
capture("06-mini-lecteur")

shell("input keyevent HOME")
time.sleep(6)
verifier(joue(), "la musique continue sur l'écran d'accueil")
shell("am start -a android.settings.SETTINGS")
time.sleep(6)
verifier(joue(), "la musique continue dans une autre appli")
shell("cmd statusbar expand-notifications")
time.sleep(2)
capture("07-notification")
shell("cmd statusbar collapse")
shell("input keyevent SLEEP")
time.sleep(20)
verifier(joue(), "la musique continue écran éteint")
shell("input keyevent WAKEUP")
shell("wm dismiss-keyguard")

# Recherche en ligne, avec un titre mal rangé. LRCLIB suffit si MusicBrainz est occupé.
shell(f"am start -W -n {PAQUET}/.MainActivity")
time.sleep(3)
for _ in range(4):
    toucher("Compléter")
    if not trouver("Compléter les morceaux en ligne", 1):
        break
verifier(trouver("Climax\nJohn Noseda", 180), "un titre avec son label est reconnu en ligne")
verifier(trouver("Cuisse la\nLes Aiglons", 60), "un nom en trois parties est reconnu en ligne")
shell("input swipe 500 1500 500 900 300")
time.sleep(1)
verifier(trouver("Get Lucky\nDaft Punk", 60), "un titre mal rangé est reconnu en ligne")
shell("input swipe 500 900 500 1900 200")
time.sleep(1)
# Les pochettes ne doivent pas dépendre de MusicBrainz, souvent saturé.
for _ in range(20):
    pochettes = shell("logcat -d -s flutter | grep 'Pochette :'")
    if "Random Access Memories" in pochettes:
        break
    time.sleep(5)
print(pochettes)
verifier("Random Access Memories" in pochettes, "une pochette arrive en ligne")
# Ces deux-là n'existent que chez MusicBrainz, qu'il faut relancer jusqu'à sa réponse.
for _ in range(50):
    pochettes = shell("logcat -d -s flutter | grep 'Pochette :'")
    if "GOAT" in pochettes and "Cocoband" in pochettes:
        break
    time.sleep(5)
print(pochettes)
print(shell("logcat -d -s flutter | grep 'MusicBrainz :'"))
verifier(trouver("Alley Oop\nChris Patrick", 20), "« From the Movie… » est reconnu")
verifier("GOAT" in pochettes, "sa pochette arrive")
capture("07b-infos-en-ligne")
print(shell("logcat -d -s flutter | grep 'Web :' | tail -12"))
for _ in range(50):
    styles = shell("logcat -d -s flutter | grep 'Style :'")
    if all(a in styles for a in ("Daft Punk", "Aiglons", "Valéry", "Kofs")):
        break
    time.sleep(5)
print(styles)
verifier(re.search(r"Style : (?!inconnu)[^(]*\(Daft Punk", styles), "le style d'un artiste est trouvé en ligne")
verifier("Style : Chanson française (François Valéry" in styles, "François Valéry est rangé en chanson française")
verifier("Style : Rap (SCH" in styles, "un titre collectif est rangé en rap")
print(shell("logcat -d -s flutter | grep 'Recherche :'"))
verifier("Rythme :" in shell("logcat -d -s flutter"), "tempo mesuré dès l'ouverture, sans passer par les réglages")
shell("cmd connectivity airplane-mode enable")
tache = re.search(rf"taskId=(\d+)[^\n]*{re.escape(PAQUET)}", shell("am stack list"))
verifier(tache, "tâche de l'appli trouvée")
if tache:
    shell(f"am stack remove {tache[1]}")
time.sleep(10)
reste = PAQUET in shell("am stack list")
verifier(not reste and joue(), "la musique continue appli balayée, en mode avion")
avant = titre()
shell("cmd media_session dispatch next")
time.sleep(5)
verifier(joue() and titre() != avant, "« suivant » marche depuis un casque, appli fermée")

shell(f"am start -W -n {PAQUET}/.MainActivity")
time.sleep(6)
verifier(joue(), "la musique continue quand on rouvre l'appli")
mini = trouver("Morceau suivant")
verifier(mini, "le mini-lecteur est affiché")
if mini:
    shell(f"input tap 300 {mini[1]}")
time.sleep(3)
capture("08-lecture")
toucher("Ajouter aux favoris")
toucher("Lecture aléatoire désactivée")
time.sleep(2)
verifier(joue(), "le mode aléatoire ne coupe pas la musique")
capture("09-lecture-aleatoire")
toucher("File d'attente")
capture("10-file")
shell("input keyevent BACK")
time.sleep(1)
toucher("Voir les paroles")
capture("10b-paroles")
toucher("Voir la pochette")
toucher("Son")
toucher("Rock")
time.sleep(1)
capture("10c-son")
effets = shell("dumpsys media.audio_flinger | grep -ciE 'dynamics|effect chain'")
print("Effets actifs dans Android :", effets.strip())
verifier(joue(), "l'égaliseur ne coupe pas la musique")
shell("input keyevent BACK")
time.sleep(1)
toucher("Pause")
time.sleep(2)
verifier(not joue(), "pause")
garde = titre()

shell("input keyevent BACK")
time.sleep(1)
toucher("Options pour Dernier taxi")
capture("10d-menu")
toucher("Retirer de la bibliothèque")
time.sleep(1)
capture("10e-retire")
verifier(not trouver("Options pour Dernier taxi", 3), "morceau retiré de la bibliothèque")

# Mort complète de l'appli, puis reprise au même morceau.
shell(f"am force-stop {PAQUET}")
shell("mkdir -p /sdcard/Music/Ailleurs && mv '/sdcard/Music/Marée haute' /sdcard/Music/Ailleurs/")
shell("content call --uri content://media --method scan_volume --arg external_primary")
time.sleep(3)
shell(f"am start -W -n {PAQUET}/.MainActivity")
time.sleep(8)
verifier(trouver("Morceau suivant"), "file retrouvée après un arrêt complet et un dossier déplacé")
verifier(not trouver("Options pour Dernier taxi", 3), "le morceau retiré ne revient pas après un nouveau scan")
toucher("Playlists")
capture("11-playlists")
toucher("Favoris")
verifier(trouver("Options pour"), "le favori est gardé")
capture("12-favoris")
shell("input keyevent BACK")
time.sleep(1)
toucher("Créer une playlist")
shell("input text Route")
time.sleep(1)
toucher("Créer")
verifier(trouver("Playlist vide"), "playlist créée")
shell("input keyevent BACK")
time.sleep(1)
toucher("Bibliothèque")
toucher("Options pour Écume")
toucher("Ajouter à une playlist")
toucher("Route")
time.sleep(1)
toucher("Réglages")
toucher("Sauvegarder mes données")
time.sleep(3)
toucher("SAVE" if trouver("SAVE", 3) else "Save")
verifier(trouver("Sauvegarde enregistrée", 8), "sauvegarde écrite")
toucher("Restaurer une sauvegarde")
toucher("Choisir le fichier")
time.sleep(3)
capture("12a-choix-fichier")
toucher("sillon-")
verifier(trouver("Sauvegarde restaurée", 10), "sauvegarde restaurée")
shell("input keyevent BACK")
time.sleep(1)
toucher("Playlists")
verifier(trouver("Route\n1 titre"), "la playlist et son morceau sont revenus")
capture("12a-playlists")
toucher("Bibliothèque")
time.sleep(2)
capture("12a-bibliotheque-restauree")
toucher("Pour vous")
capture("12b-pour-vous")
toucher("Bilan du mois")
time.sleep(2)
capture("12c-bilan")
shell("input keyevent BACK")
time.sleep(1)
toucher("Bibliothèque")
toucher("Réglages")
capture("12d-reglages")
toucher("Apparence")
toucher("Océan")
time.sleep(1)
capture("12e-apparence")
shell("input keyevent BACK")
time.sleep(1)
shell("input keyevent BACK")
time.sleep(1)
shell("cmd uimode night yes")
toucher("Bibliothèque")
toucher("Albums")
time.sleep(2)
capture("13-albums-sombre")
mini = trouver("Morceau suivant")
if mini:
    shell(f"input tap 300 {mini[1]}")
time.sleep(3)
capture("14-lecture-sombre")


# Transitions : deux rythmes fabriqués dont on connaît chaque temps, à la microseconde.
def rythme(fichier, titre, bpm, debut, duree, grave, tonique):
    """Blocs de 8 mesures ; la caisse de chaque morceau a sa note, pour la reconnaître au mixage."""
    import array
    import math
    import random
    import wave
    f = 44100
    hasard = random.Random(bpm)
    son = [hasard.gauss(0, .01) if debut <= i / f < duree - 2 else 0.0 for i in range(duree * f)]
    # Une note pure : on reconnaît chaque caisse dans le mélange.
    n = f // 4
    caisse = [math.sin(2 * math.pi * grave * i / f) * min(1, i / 200) * math.exp(-i / f / .07) * .7
              for i in range(n)]
    claire = [hasard.gauss(0, .3) * math.exp(-i / f / .05) for i in range(f // 6)]
    charley = [hasard.gauss(0, .1) * math.exp(-i / f / .015) for i in range(f // 16)]
    croche = 0
    while (t := debut + croche * 30 / bpm) < duree - 2.3:
        plein = croche // 64 % 2 == 0
        if croche % 8 == 0:
            accord = [(0, 4, 7), (5, 9, 12), (7, 11, 14), (0, 4, 7)][croche // 8 % 4]
            for note in accord if plein else accord[:1]:
                w = 2 * math.pi * 261.6 * 2 ** ((tonique + note) / 12) / f
                i0 = round(t * f)
                for i in range(min(round(f * 230 / bpm), len(son) - i0)):
                    son[i0 + i] += .06 * math.sin(w * i) * min(1, i / 400)
        for quand, quoi in ((croche % 8 in (0, 4, 5), caisse), (plein and croche % 4 == 2, claire), (True, charley)):
            if quand:
                i0 = round(t * f)
                for i, v in enumerate(quoi):
                    son[i0 + i] += v
        croche += 1
    with wave.open("rythme.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(f)
        w.writeframes(array.array("h", [int(max(-1, min(1, v)) * 32000) for v in son]).tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "rythme.wav", "-b:a", "192k", "-metadata", f"title={titre}",
                    "-metadata", "artist=Duo Tempo", "-metadata", "genre=Zouk", fichier], check=True)
    adb("push", fichier, f"/sdcard/Download/{fichier}")


def journal(motif):
    return shell(f"logcat -d -s flutter | grep '{motif}'").strip()


DEBUTS = {100: .5, 106: .8}
for bpm, d in DEBUTS.items():
    rythme(f"cadence{bpm}.mp3", f"Cadence {bpm}", bpm, d, 90, {100: 50, 106: 95}[bpm], {100: 0, 106: 7}[bpm])
shell("content call --uri content://media --method scan_volume --arg external_primary")
time.sleep(3)
shell(f"am force-stop {PAQUET}")
shell("logcat -G 4M")
adb("logcat", "-c")
shell(f"am start -W -n {PAQUET}/.MainActivity")
time.sleep(8)
toucher("Réglages")
toucher("Son")
for _ in range(3):
    shell("input swipe 500 1800 500 500 200")
    time.sleep(1)
toucher("Au tempo")
shell("input swipe 500 1800 500 500 200")
time.sleep(1)
toucher("8 mesures")
capture("15-transition")
shell("input keyevent BACK")
time.sleep(1)
shell("input keyevent BACK")
time.sleep(1)
toucher("Playlists")
for _ in range(2):
    shell("input swipe 500 1300 500 700 400")
    time.sleep(1)
capture("16-styles")
verifier(trouver("Enfants", 5), "la chanson de dessin animé est dans Enfants")
toucher("Zouk et kompa")
time.sleep(1)
capture("17-un-style")
shell("cmd media_session volume --stream 3 --set 12")
# Le même adb que l'essai : un autre relancerait le serveur.
micro = subprocess.Popen(["scrcpy/scrcpy", "--no-window", "--no-video", "--no-playback", "--require-audio", "--audio-codec=raw",
                          "--record=son.wav"], env={**os.environ, "ADB": shutil.which("adb")},
                         stdout=open("scrcpy.log", "w"), stderr=subprocess.STDOUT)
time.sleep(6)
toucher("Lire")
shell("input keyevent HOME")
for _ in range(40):
    time.sleep(5)
    if "retrouvé" in journal("Transition :"):
        break
micro.send_signal(signal.SIGINT)
try:
    micro.wait(20)
except subprocess.TimeoutExpired:
    micro.kill()
print(open("scrcpy.log").read()[-1500:])
trace = journal("Transition :") + "\n" + journal("Rythme :")
print(trace)
print(shell("logcat -d -s Sillon | tail -5"))


def ecouter():
    """Dans ce que l'appli a vraiment joué : combien de temps les deux caisses sonnent-elles ensemble ?"""
    import numpy as np
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "son.wav", "-f", "s16le", "-ar", "22050", "-ac", "1", "son.raw"])
    if not os.path.exists("son.raw"):
        return print("Rien d'enregistré : mixage non vérifié")
    x = np.fromfile("son.raw", np.int16).astype(float) / 32768
    print(f"Enregistré : {len(x) / 22050:.0f} s, niveau {np.abs(x).max() if len(x) else 0:.2f}")
    if len(x) < 22050 * 60 or np.abs(x).max() < .01:
        print("Pas de son enregistré : mixage non vérifié")
        return
    pas = 22050 * 3 // 5
    f = np.fft.rfftfreq(22050, 1 / 22050)
    forces = []
    for i in range(0, len(x) - pas, pas):
        s = np.abs(np.fft.rfft(x[i:i + pas] * np.hanning(pas), 22050)) ** 2
        forces.append([s[(f > 42) & (f < 60)].sum(), s[(f > 86) & (f < 106)].sum()])
    e = np.array(forces)
    e = np.sqrt(e / e.max(0))
    for i in range(0, len(e), 4):
        print(f"{i * .6:5.0f} s  1re caisse {e[i:i + 4, 0].max():.2f}  2e caisse {e[i:i + 4, 1].max():.2f}")
    bloc = np.array([e[i:i + 4].max(0) for i in range(0, len(e) - 3, 4)])
    a, b = bloc[:, 0] > .3, bloc[:, 1] > .3
    verifier(a.any() and b.any(), "les deux morceaux sont dans l'enregistrement")
    verifier((a & b).sum() <= 2, "jamais deux basses ensemble, dans le son enregistré")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "son.wav", "-b:a", "128k", "captures/mixage.mp3"], check=False)


ecouter()
for bpm in DEBUTS:
    m = re.search(rf"Rythme : ([\d.]+) \([\d.]+\) puis ([\d.]+) .*Cadence {bpm}\)", trace)
    verifier(m and all(abs(float(x) - bpm) < .3 for x in m.groups()), f"tempo de {bpm} mesuré")
m = re.search(r"au tempo, à ([\d.]+) s vers ([\d.]+) s", trace)
verifier(m, "transition au tempo prévue")
if m:
    for bpm, position in zip(DEBUTS, map(float, m.groups())):
        ecart = (position - DEBUTS[bpm]) * bpm / 60 % 1
        ecart = (ecart - (ecart > .5)) * 60 / bpm
        print(f"Raccord à {ecart * 1000:.0f} ms d'un vrai temps de Cadence {bpm}")
        verifier(abs(ecart) < .03, f"le raccord tombe sur un temps de Cadence {bpm}")
        rang = round((position - DEBUTS[bpm]) * bpm / 60) % 16
        verifier(rang == 0, f"le raccord tombe au début d'un demi-bloc de Cadence {bpm} (temps {rang})")
m = re.search(r"basses échangées à ([\d.]+) s, gain (-?[\d.]+)", trace)
verifier(m, "les basses changent de morceau")
if m:
    ecart = (float(m[1]) - .5) % 2.4
    verifier(min(ecart, 2.4 - ecart) < .12, f"l'échange tombe sur un premier temps ({ecart:.2f} s)")
m = re.search(r"calée à (-?\d+) ms", trace)
verifier(m and abs(int(m[1])) <= 25, "les deux morceaux battent ensemble, appli en arrière-plan")
verifier("retrouvé" in trace, "le second morceau revient à son tempo")
m = re.search(r"jouent ensemble pendant ([\d.]+) s", trace)
verifier(m and abs(float(m[1]) - 19.2) < .1, "les deux morceaux jouent ensemble pendant 8 mesures")
for note, bpm in (("do majeur", 100), ("sol majeur", 106)):
    print(note, "attendu :", re.search(rf"Rythme : .*Cadence {bpm}\)", trace))
verifier(joue() and "Cadence 106" in titre(), "le morceau suivant joue et s'affiche")
shell(f"am start -W -n {PAQUET}/.MainActivity")
time.sleep(3)
capture("18-apres-transition")

# On avance à la main jusque dans les dernières secondes, comme pour essayer le réglage.
adb("logcat", "-c")
toucher("Lire")
debut = time.time()
time.sleep(4)
mini = trouver("Morceau suivant")
print(shell("cmd media_session dispatch pause"))
time.sleep(2)
verifier(not joue(), "pause depuis un casque")
if joue():
    print(session())
    toucher("Pause")
shell(f"input tap 300 {mini[1]}")
time.sleep(3)
avance = trouver("Avancer de 10 secondes")


def affichee():
    for n in ecran():
        if m := re.search(r"(\d):(\d\d) (?:/|sur) 1:30", n.get("content-desc") or n.get("text") or ""):
            return int(m[1]) * 60 + int(m[2])
    return -1


# La musique de Cadence 100 finit à 88 s et la transition part à 67,7 s : on vise entre les deux.
p = affichee()
for _ in range(12):
    if p < 0 or p >= 69 or not avance:
        break
    shell(f"input tap {avance[0]} {avance[1]}")
    time.sleep(2)
    p = affichee()
verifier(69 <= p <= 80, "on a avancé au-delà du départ de la transition")
print("Reprise vers", p, "s")
shell("cmd media_session dispatch play")
time.sleep(2)
verifier(joue(), "reprise depuis un casque")
time.sleep(12)
trace = journal("Transition :")
print(trace)
verifier("en retard" in trace and "jouent ensemble" in trace, "la transition a lieu même en sautant à la fin")
m = re.search(r"calée à (-?\d+) ms", trace)
verifier(m and abs(int(m[1])) <= 30, "elle est calée même dans ce cas")
verifier("Cadence 106" in titre(), "le morceau suivant a pris le relais")
shell("input keyevent BACK")
time.sleep(1)

# Ordre DJ : 100 puis 106, et le morceau sans rythme à part.
adb("logcat", "-c")
toucher("Ordre DJ")
time.sleep(1)
capture("18b-ordre-dj")
print(journal("Ordre DJ"))
verifier(re.search(r"Cadence 100 100.*Cadence 106 106", journal("Ordre DJ")), "les tempos voisins se suivent")
verifier(joue(), "l'ordre DJ lance la lecture")
time.sleep(4)

# Ajouter à la main dans une playlist de style.
toucher("Ajouter des titres")
shell("input tap 500 400")
shell("input text Ecume")
time.sleep(2)
toucher("Les Embruns")
capture("19-ajout-au-style")
toucher("Ajouter")
time.sleep(1)
verifier(trouver("Options pour Écume", 40), "un titre ajouté à la main dans une playlist de style")
capture("20-style-complete")
print(shell("logcat -d | grep -E 'Skipped [0-9]{3,}|ANR in|Davey' | tail -8"))

# Un morceau qu'aucune base ne connaît : son nom suffit.
shell("input keyevent BACK")
time.sleep(1)
toucher("Bibliothèque")
toucher("Options pour Descarga")
toucher("Modifier les infos")
toucher("Chercher en ligne")
verifier(trouver("Artiste : Daniel Diaz y Jafet Murguia", 30), "titre et artiste proposés d'après le nom du fichier")
capture("21-nom-du-fichier")

# Transition au tempo dans une playlist créée à la main.
shell("input keyevent BACK")
time.sleep(1)
toucher("Playlists")
toucher("Route")
toucher("Ajouter des titres")
shell("input tap 500 400")
shell("input text Cadence")
time.sleep(2)
toucher("Cadence 100")
toucher("Cadence 106")
toucher("Ajouter")
adb("logcat", "-c")
toucher("Cadence 100")
time.sleep(6)
capture("22-playlist-perso")
print(journal("Transition :"))
verifier(re.search("au tempo, .*8 mesures", journal("Transition :")), "transition au tempo dans une playlist créée à la main")

# Mesure du tempo téléphone verrouillé et en veille profonde, sans musique.
shell(f"am force-stop {PAQUET}")
NOMBRE = 15
subprocess.run(["ffmpeg", "-v", "error", "-y", "-stream_loop", "3", "-i", "cadence106.mp3", "-c", "copy", "long.mp3"], check=True)
for i in range(NOMBRE):
    adb("push", "long.mp3", f"/sdcard/Download/serie{i:02}.mp3")
shell("content call --uri content://media --method scan_volume --arg external_primary")
time.sleep(5)
adb("logcat", "-c")
shell(f"am start -W -n {PAQUET}/.MainActivity")
time.sleep(3)
capture("23-mesure-en-cours")
shell("input keyevent SLEEP")
shell("dumpsys battery unplug")
shell("dumpsys deviceidle force-idle")
time.sleep(5)


def mesures():
    return journal("Rythme :").count("Cadence 106")


avant = mesures()
service = shell(f"dumpsys activity services {PAQUET}")
print("Mesurés au verrouillage :", avant, "| veille :", shell("dumpsys deviceidle get deep").strip(),
      "|", re.findall(r"isForeground=\w+", service))
verifier("MesureService" in service and "isForeground=true" in service, "service de mesure actif")
verifier(avant < NOMBRE, "il reste des morceaux à mesurer au moment du verrouillage")
for _ in range(60):
    if mesures() >= NOMBRE:
        break
    time.sleep(5)
verifier("Asleep" in shell("dumpsys power | grep mWakefulness=") or "Dozing" in shell("dumpsys power | grep mWakefulness="),
         "le téléphone est resté en veille")
verifier(mesures() >= NOMBRE, f"tous les tempos mesurés téléphone verrouillé ({mesures()} sur {NOMBRE})")
time.sleep(3)
verifier("MesureService" not in shell(f"dumpsys activity services {PAQUET}"), "le service s'arrête une fois fini")
shell("dumpsys deviceidle unforce")
shell("dumpsys battery reset")
shell("input keyevent WAKEUP")
shell("wm dismiss-keyguard")
time.sleep(3)

# Un morceau arrive pendant que l'appli est ouverte.
adb("logcat", "-c")
subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "cadence100.mp3", "-c", "copy", "-metadata", "title=Arrivage",
                "arrivage.mp3"], check=True)
adb("push", "arrivage.mp3", "/sdcard/Download/arrivage.mp3")
shell("content call --uri content://media --method scan_volume --arg external_primary")
for _ in range(20):
    if "Arrivage" in journal("Rythme :"):
        break
    time.sleep(2)
verifier("Arrivage" in journal("Rythme :"), "un morceau ajouté est vu et mesuré sans rouvrir l'appli")
capture("24-arrivage")

if PAQUET in shell("logcat -d -b crash"):
    echec("Plantage pendant l'essai")
bilan()
print("Essai terminé, dernier morceau :", garde)
