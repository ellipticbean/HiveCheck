# HiveCheck

A small command-line tool that scans your music library for **missing album art** and **messy tags**, then gives you a report you can work through album by album. It was made with MusicBee in mind, but works on any music folder.

HiveCheck only reads your files. It never changes, moves or deletes anything.

![HiveCheck report showing the albums that need attention, filters for each kind of problem, and a search box](screenshots/report.png)

## What it checks

| | Check | What it means |
|---|---|---|
| 🔴 | No album art | No cover embedded in the tracks and no image file in the album's folder |
| 🔴 | Missing title / artist | Tracks without a title or artist tag |
| 🔴 | File can't be read | Empty or damaged files, or files that aren't really audio |
| 🟠 | Art missing on some tracks | Only some of the album's tracks have the cover |
| 🟠 | Low-resolution art | The biggest cover is under 500px (change this with `--min-art`) |
| 🟠 | Placeholder tags | "Unknown Artist", "Track 01" and other leftovers from un-looked-up CD rips |
| 🟠 | Title looks like a file name | Titles like `01 - Song`, `my_song_name` or `Song.mp3` |
| 🟠 | Album artist problems | Compilations without an album artist, or tracks that disagree. MusicBee groups albums by album artist, so either can show one album as several |
| 🟠 | Album name spelled differently | "Kid A" vs "kid a", or "Kid A" vs "Kid A (Disc 2)" in the same folder |
| 🟠 | Year differs between tracks | Tracks of one album tagged with different years |
| 🟠 | Track number problems | Missing or duplicate track numbers, or multi-disc albums with missing disc numbers |
| 🟠 | Missing album name | Tracks without an album tag |
| 🔵 | Different covers in one album | Tracks of one album have different embedded covers |
| 🔵 | Gaps in track numbers | E.g. tracks 1, 2, 5: the album may be incomplete |
| 🔵 | Extra spaces in tags | `"The  Band "` and `"The Band"` look like two artists |
| 🔵 | No year / no genre | Optional, but they help sorting and smart playlists |

🔴 problem · 🟠 worth fixing · 🔵 heads-up

It reads **MP3, FLAC, M4A (AAC/ALAC), Ogg Vorbis, Opus, WAV and WMA**. It counts other formats (APE, AIFF, WavPack, ...) and lists them, but doesn't read them yet. Covers count if they're embedded in the files or saved as an image in the album folder (`cover.jpg`, `folder.jpg`, ...). Art stored only in MusicBee's own artwork cache isn't visible to HiveCheck.

## Install (Windows)

1. **Install Ruby** from [rubyinstaller.org](https://rubyinstaller.org). Any **Ruby 3.x (x64)** installer works, with or without the Devkit, because HiveCheck needs nothing extra. Keep **"Add Ruby executables to your PATH"** ticked.
2. **Download HiveCheck** and unzip it anywhere.

That's it. Nothing else to install: the one library HiveCheck uses ([wahwah](https://github.com/aidewoode/wahwah), for reading tags) is included.

## Use it

**The easy way:** drag your music folder onto **`HiveCheck.cmd`**. You can also double-click it and paste the folder path (Shift + right-click the folder → *Copy as path* works).

The report opens in your browser when the scan is done, and is saved next to HiveCheck as **`HiveCheck report.html`**. In the report you can:

- click a problem type to show only albums with that problem,
- search for an artist, album or folder,
- hide the heads-ups to focus on real problems,
- copy an album's folder path to find it quickly,
- read "how to fix" tips for each kind of problem.

**From a terminal**, for more options:

```
ruby bin\hivecheck "D:\Music"
ruby bin\hivecheck "D:\Music" --csv issues.csv --min-art 600 --skip no_genre,no_year
```

| Option | What it does |
|---|---|
| `-o, --output FILE` | Where to save the HTML report (default `hivecheck-report.html`) |
| `--csv FILE` | Also save every issue as a spreadsheet for Excel or Google Sheets |
| `--min-art PIXELS` | Covers smaller than this are flagged (default 500) |
| `--skip CHECKS` | Leave checks out, e.g. `no_genre,no_year` |
| `--list-checks` | Show every check's name |
| `--no-open` | Don't open the report when done |

### Which folder is my music folder?

It's the folder that holds all your artist or album folders. If you're not sure, right-click a song in MusicBee, open its folder in Explorer, and go up past the album and artist folders.

## How fast is it?

A test library of 3,000 tracks with large embedded covers (4 GB) scans in about 12 seconds, so a 10,000-track library takes around a minute, depending on your drive.

## Development

```
ruby test/hivecheck_test.rb      # tests, run on Windows and Linux by GitHub Actions
python3 test/make_fixtures.py    # rebuilds the sample library in test/fixtures (needs ffmpeg, Pillow, mutagen)
```

The test library has one album for each kind of problem, made from real MP3, FLAC, M4A, Opus and Ogg files.

## License

MIT. HiveCheck bundles [wahwah](https://github.com/aidewoode/wahwah) (MIT) in `vendor/wahwah`, plus a small add-on that also reads cover art from Ogg/Opus files and the total-tracks tag from FLAC.
