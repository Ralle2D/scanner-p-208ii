<img src="images/icon.png" width="128" alt="App icon">

# Scanner P-208II

A small Mac app for the document scanner Canon imageFORMULA P-208II. No Canon software and no separate driver needed.

[Deutsche Anleitung](README.de.md)

> [!IMPORTANT]
> **Only for Macs with Apple Silicon (M1 or newer).** It does not run on Intel Macs, Windows or Linux.
> **Only for the Canon imageFORMULA P-208II.** Other scanners are not supported.
>
> Not sure which Mac you have? Apple menu > About This Mac must say "Chip: Apple M…".

![Main window](images/window-en.png)

## Features

- Scan both sides, add more sheets at any time
- Save as PDF, JPG or PNG
- Searchable PDFs (German and English text recognition)
- Color, gray or black and white, 100 to 600 dpi
- A4, A5, A6, Letter, Legal or automatic paper edge detection
- Discard blank pages, whiten paper, straighten tilted pages
- Rotate, crop, reorder and delete pages before saving
- English and German

Everything happens on your Mac. The app does not send anything to the internet.

## Installation

1. Set the "Auto Start" switch on the back of the scanner to OFF first, then connect it via USB.
2. Download the ZIP file under "Releases" and open it.
3. Drag "Scanner P-208II" into the Applications folder and open it. macOS will block it the first time, because the app is not notarized by Apple.
4. Open System Settings > Privacy & Security, scroll down and click "Open Anyway".

The first scan takes about a minute longer, because macOS sets up its text recognition once.

Quit CaptureOnTouch before scanning. Only one app can use the scanner at a time.

## Tested with

One P-208II on a MacBook with macOS 27. The app is built for macOS 14 or newer, but has not been tested on older systems.

## How this project was made

I am not a programmer. The ideas, the requirements and the testing are mine, the code was written with Claude Code, the AI tool made by Anthropic.

Feel free to report bugs under "Issues". I can't change the code myself, though, and I can't promise that a request will be implemented. You are welcome to fork the project and develop it further.

## Build it yourself

With Apple's Command Line Tools installed, run `bash build.sh`. The app ends up in `build`. The included scanner driver is built from the unmodified sources in `driver/sources`, using `driver/build-driver.sh` and `driver/bundle-driver.sh`. The code comments are in German.

## License

GPL-2.0-or-later, see [LICENSE](LICENSE). The app includes these projects, their licenses are in `driver/sane/licenses`:

- [SANE](http://www.sane-project.org/) 1.4.0 (scanner driver)
- [libusb](https://libusb.info/) 1.0.30
- [libpng](http://www.libpng.org/pub/png/libpng.html) 1.6.59
- [libjpeg-turbo](https://libjpeg-turbo.org/) 3.2.1. This software is based in part on the work of the Independent JPEG Group.

The software comes without any warranty.

This is not a Canon product and has no connection to Canon. Canon and imageFORMULA are trademarks of their owners.
