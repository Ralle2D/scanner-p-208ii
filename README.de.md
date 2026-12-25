<img src="images/icon.png" width="128" alt="App-Symbol">

# Scanner P-208II

Eine kleine Mac-App für den Dokumentenscanner Canon imageFORMULA P-208II. Ohne Canon-Software, ohne zusätzlichen Treiber.

[English](README.md)

> [!IMPORTANT]
> **Nur für Macs mit Apple-Chip (M1 oder neuer).** Läuft nicht auf Intel-Macs, Windows oder Linux.
> **Nur für den Canon imageFORMULA P-208II.** Andere Scanner werden nicht unterstützt.
>
> Welchen Mac hast du? Unter Apfel-Menü > Über diesen Mac muss „Chip: Apple M…“ stehen.

![Hauptfenster](images/window-de.png)

## Funktionen

- Beidseitig scannen, jederzeit weitere Blätter anhängen
- Speichern als PDF, JPG oder PNG
- Durchsuchbare PDFs (Texterkennung für Deutsch und Englisch)
- Farbe, Grau oder Schwarzweiß, 100 bis 600 dpi
- A4, A5, A6 oder automatische Erkennung der Papierkante
- Leere Seiten verwerfen, Papier aufhellen, schräge Seiten geraderichten
- Seiten vor dem Speichern drehen, zuschneiden, sortieren und löschen
- Deutsch und Englisch

Alles läuft auf deinem Mac. Die App schickt nichts ins Internet.

## Installation

1. Hinten am Scanner zuerst den Schalter „Auto Start“ auf OFF stellen, dann per USB anschließen.
2. ZIP-Datei unter „Releases“ laden und öffnen.
3. „Scanner P-208II“ in den Programme-Ordner ziehen und öffnen. Beim ersten Mal blockiert macOS die App, weil sie nicht von Apple beglaubigt ist.
4. Systemeinstellungen > Datenschutz & Sicherheit öffnen, nach unten scrollen und auf „Dennoch öffnen“ klicken.

Der erste Scan dauert etwa eine Minute länger, weil macOS die Texterkennung einmalig einrichtet.

CaptureOnTouch vor dem Scannen beenden. Den Scanner kann immer nur ein Programm benutzen.

## Getestet mit

Einem P-208II an einem MacBook mit macOS 27. Die App ist für macOS 14 oder neuer gebaut, auf älteren Systemen aber nicht getestet.

## Wie dieses Projekt entstanden ist

Ich bin kein Programmierer. Die Ideen, die Vorgaben und das Testen kommen von mir, den Programmcode habe ich mit Claude Code schreiben lassen, dem KI-Werkzeug von Anthropic.

Fehler kannst du gern unter „Issues“ melden. Ich kann den Code aber nicht selbst anpassen und nicht versprechen, dass ein Wunsch umgesetzt wird. Du darfst das Projekt gern kopieren und selbst weiterentwickeln.

## Selbst bauen

Mit installierten Command Line Tools von Apple `bash build.sh` ausführen. Die App liegt danach in `build`. Der enthaltene Scanner-Treiber ist mit `driver/build-driver.sh` und `driver/bundle-driver.sh` aus den unveränderten Quelltexten in `driver/sources` gebaut.

## Lizenz

GPL-2.0-or-later, siehe [LICENSE](LICENSE) (englisch). Die App enthält diese Projekte, ihre Lizenzen liegen in `driver/sane/licenses`:

- [SANE](http://www.sane-project.org/) 1.4.0 (Scanner-Treiber)
- [libusb](https://libusb.info/) 1.0.30
- [libpng](http://www.libpng.org/pub/png/libpng.html) 1.6.59
- [libjpeg-turbo](https://libjpeg-turbo.org/) 3.2.1. Diese Software beruht zum Teil auf der Arbeit der Independent JPEG Group.

Die Software kommt ohne jede Gewährleistung.

Dies ist kein Produkt von Canon und hat mit Canon nichts zu tun. Canon und imageFORMULA sind Marken ihrer Inhaber.
