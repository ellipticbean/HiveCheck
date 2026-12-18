# HiveCheck

A small command-line tool that scans your music library for **missing album art** and **messy tags**, then gives you a report you can work through album by album. It was made with MusicBee in mind, but works on any music folder.

HiveCheck only reads your files. It never changes, moves or deletes anything.

![A HiveCheck report for a 2,115-track library: every album drawn as a spine on a shelf, colored by how much work it needs, with filters on the left and the albums to fix listed on the right](screenshots/report.png)

## What it checks

Each check is one of three kinds: **problems** you'll almost certainly want to fix, things **worth fixing**, and **heads-ups** that are fine to ignore.

| Kind | Check | What it means |
|---|---|---|
| Problem | No album art | No cover embedded in the tracks and no image file in the album's folder |
| Problem | Missing title / artist | Tracks without a title or artist tag |
| Problem | File can't be read | Empty or damaged files, or files that aren't really audio |
| Worth fixing | Art missing on some tracks | Only some of the album's tracks have the cover |
| Worth fixing | Low-resolution art | The biggest cover is under 400px (change this with `--min-art`) |
| Worth fixing | Placeholder tags | "Unknown Artist", "Track 01" and other leftovers from un-looked-up CD rips |
| Worth fixing | Title looks like a file name | Titles like `01 - Song`, `my_song_name` or `Song.mp3` |
| Worth fixing | Album artist problems | Compilations without an album artist, or tracks that disagree. MusicBee groups albums by album artist, so either can show one album as several |
| Worth fixing | Album name spelled differently | "Kid A" vs "kid a" in one folder, or the same artist's album spelled two ways in two folders |
| Worth fixing | Year differs between tracks | Tracks of one album tagged with different years |
| Worth fixing | Track number problems | Missing or duplicate track numbers, or multi-disc albums with missing disc numbers |
| Worth fixing | Missing album name | Tracks without an album tag |
| Heads-up | Different covers in one album | Tracks of one album have different embedded covers |
| Heads-up | Gaps in track numbers | Tracks 1, 2 and 5 of a mostly complete album: a song may be missing. Albums where you only kept a few favourites aren't flagged |
| Heads-up | Extra spaces in tags | `"The  Band "` and `"The Band"` look like two artists |
| Heads-up | No year / no genre | Optional, but they help sorting and smart playlists |

It reads **MP3, FLAC, M4A (AAC/ALAC), Ogg Vorbis, Opus, WAV and WMA**. It counts other formats (APE, AIFF, WavPack, ...) and lists them, but doesn't read them yet. Covers count if they're embedded in the files or saved as an image in the album folder (`cover.jpg`, `folder.jpg`, ...). Art stored only in MusicBee's own artwork cache isn't visible to HiveCheck.

## Install (Windows)

1. **Install Ruby** from [rubyinstaller.org](https://rubyinstaller.org). Any **Ruby 3.x (x64)** installer works, with or without the Devkit, because HiveCheck needs nothing extra. Keep **"Add Ruby executables to your PATH"** ticked.
2. **[Download HiveCheck](https://github.com/ellipticbean/HiveCheck/releases/latest)** (`HiveCheck.zip`) and unzip it anywhere.

That's it. Nothing else to install: the one library HiveCheck uses ([wahwah](https://github.com/aidewoode/wahwah), for reading tags) is included.

## Use it

**The easy way:** drag your music folder onto **`HiveCheck.cmd`**. You can also double-click it and paste the folder path (Shift + right-click the folder, then *Copy as path*).

A window shows the scan's progress, then a summary of what it found and the albums to look at first.

![The HiveCheck window after a scan: 2,115 tracks in 924 albums, a count of albums for each check, and the ten albums to look at first](screenshots/terminal.png)

The report opens in your browser when the scan is done, and is saved next to HiveCheck as **`HiveCheck report.html`**. At the top, every album in your library is drawn as a spine on a shelf, A to Z, colored by how much work it needs. Click a colored spine to jump to that album. Below the shelf you can:

- pick a kind of problem to show only those albums, with a tip on how to fix it,
- search for an artist, album or folder,
- hide the heads-ups to focus on real problems,
- copy an album's folder path to find it quickly,
- tick albums off as **Done** as you fix them. The report remembers them in your browser, and can hide them.

![The report showing only album artist problems, with a tip on how to fix them and the list of files that need fixing opened under one album](screenshots/filter.png)

**From a terminal**, for more options:

```
ruby bin\hivecheck "D:\Music"
ruby bin\hivecheck "D:\Music" --csv issues.csv --min-art 600 --skip no_genre,no_year
```

| Option | What it does |
|---|---|
| `-o, --output FILE` | Where to save the HTML report (default `hivecheck-report.html`) |
| `--csv FILE` | Also save every issue as a spreadsheet for Excel or Google Sheets |
| `--min-art PIXELS` | Covers smaller than this are flagged (default 400) |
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
