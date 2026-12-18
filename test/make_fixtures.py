#!/usr/bin/env python3
"""Builds test/fixtures/library: tiny real audio files with known problems.

Needs ffmpeg, Pillow and mutagen (pip install pillow mutagen). The generated files are
committed, so you only need this to change the fixtures.
"""
import base64
import io
import os
import shutil
import subprocess

from mutagen.flac import FLAC, Picture
from mutagen.id3 import APIC, ID3, TALB, TCON, TDRC, TIT2, TPE1, TPE2, TPOS, TRCK
from mutagen.mp4 import MP4, MP4Cover
from mutagen.oggopus import OggOpus
from mutagen.oggvorbis import OggVorbis
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, "fixtures", "library")
IMG = os.path.join(HERE, "fixtures", "images")

ENCODERS = {
    "mp3": ["-c:a", "libmp3lame", "-b:a", "32k"],
    "flac": ["-c:a", "flac"],
    "m4a": ["-c:a", "aac", "-b:a", "32k"],
    "opus": ["-c:a", "libopus", "-b:a", "16k"],
    "ogg": ["-c:a", "libvorbis", "-q:a", "0"],
}


def image(width, height, fmt="JPEG", color=(200, 140, 40), label=""):
    img = Image.new("RGB", (width, height), color)
    ImageDraw.Draw(img).text((10, 10), label or f"{width}x{height}", fill=(20, 20, 20))
    buf = io.BytesIO()
    img.save(buf, fmt, quality=60)
    return buf.getvalue()


def silence(path):
    ext = path.rsplit(".", 1)[1]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "anullsrc=r=48000:cl=mono", "-t", "0.2",
         *ENCODERS[ext], "-map_metadata", "-1", path],
        check=True,
    )


def tag(path, title=None, artist=None, album=None, albumartist=None, track=None, total=None,
        disc=None, year=None, genre=None, cover=None, cover_mime="image/jpeg"):
    silence(path)
    ext = path.rsplit(".", 1)[1]
    if ext == "mp3":
        t = ID3()
        for frame, value in ((TIT2, title), (TPE1, artist), (TALB, album), (TPE2, albumartist), (TCON, genre)):
            if value is not None:
                t.add(frame(encoding=3, text=value))
        if track:
            t.add(TRCK(encoding=3, text=f"{track}/{total}" if total else str(track)))
        if disc:
            t.add(TPOS(encoding=3, text=str(disc)))
        if year:
            t.add(TDRC(encoding=3, text=year))
        if cover:
            t.add(APIC(encoding=3, mime=cover_mime, type=3, desc="Cover", data=cover))
        t.save(path, v2_version=3)
    elif ext == "m4a":
        f = MP4(path)
        for key, value in (("\xa9nam", title), ("\xa9ART", artist), ("\xa9alb", album), ("aART", albumartist),
                           ("\xa9day", year), ("\xa9gen", genre)):
            if value is not None:
                f[key] = [value]
        if track:
            f["trkn"] = [(track, total or 0)]
        if disc:
            f["disk"] = [(disc, 0)]
        if cover:
            fmt = MP4Cover.FORMAT_PNG if cover_mime == "image/png" else MP4Cover.FORMAT_JPEG
            f["covr"] = [MP4Cover(cover, imageformat=fmt)]
        f.save()
    else:
        f = {"flac": FLAC, "opus": OggOpus, "ogg": OggVorbis}[ext](path)
        for key, value in (("title", title), ("artist", artist), ("album", album), ("albumartist", albumartist),
                           ("date", year), ("genre", genre)):
            if value is not None:
                f[key] = value
        if track:
            f["tracknumber"] = str(track)
        if total:
            f["tracktotal"] = str(total)
        if disc:
            f["discnumber"] = str(disc)
        if cover:
            pic = Picture()
            pic.type, pic.mime, pic.data = 3, cover_mime, cover
            if ext == "flac":
                f.add_picture(pic)
            else:
                f["metadata_block_picture"] = [base64.b64encode(pic.write()).decode("ascii")]
        f.save()


def main():
    shutil.rmtree(LIB, ignore_errors=True)
    shutil.rmtree(IMG, ignore_errors=True)
    os.makedirs(IMG)

    big = image(600, 600, label="Perfect Album")
    good = dict(artist="Good Artist", album="Perfect Album", albumartist="Good Artist", total=3, year="2020", genre="Rock", cover=big)

    # A: nothing wrong
    for n, name in enumerate(["Opening", "Middle", "Closing"], 1):
        tag(f"{LIB}/Good Artist/Perfect Album/{n:02d} {name}.mp3", title=name, track=n, **good)

    # B: FLAC, cover only as a small folder image, duplicate track 2, tracks 3-5 missing
    rainbows = dict(artist="Radiohead", album="In Rainbows", albumartist="Radiohead", total=5, year="2007", genre="Alternative")
    tag(f"{LIB}/Radiohead/In Rainbows/01 15 Step.flac", title="15 Step", track=1, **rainbows)
    tag(f"{LIB}/Radiohead/In Rainbows/02 Bodysnatchers.flac", title="Bodysnatchers", track=2, **rainbows)
    tag(f"{LIB}/Radiohead/In Rainbows/02 Nude.flac", title="Nude", track=2, **rainbows)
    with open(f"{LIB}/Radiohead/In Rainbows/cover.jpg", "wb") as fh:
        fh.write(image(300, 300, label="In Rainbows"))

    # C: compilation without album artist, no art at all, years differ
    for n, (artist, title, year) in enumerate([("Daft Punk", "One More Time", "2019"), ("Robyn", "Dancing On My Own", "2019"),
                                               ("Lorde", "Royals", "2018")], 1):
        tag(f"{LIB}/Compilations/Now 100/{n:02d} {title}.mp3", title=title, artist=artist, album="Now 100", track=n, year=year, genre="Pop")

    # D: messy rip in M4A: placeholder, file-name titles, extra spaces, art on 2 of 3 (small PNG), no year/genre, missing track no.
    small_png = image(400, 400, fmt="PNG", label="rip")
    tag(f"{LIB}/Messy/Unsorted Rip/a.m4a", title="01 - Intro", artist="The  Band ", album="Unsorted Rip", track=1, cover=small_png, cover_mime="image/png")
    tag(f"{LIB}/Messy/Unsorted Rip/b.m4a", title="Track 02", artist="Unknown Artist", album="Unsorted Rip", track=2, cover=small_png, cover_mime="image/png")
    tag(f"{LIB}/Messy/Unsorted Rip/c.m4a", title="my_song_name", artist="The Band", album="Unsorted Rip")

    # E: Opus with cover art inside Vorbis comments; must count as having art
    opus = dict(artist="Opus Band", album="Opus Songs", albumartist="Opus Band", total=2, year="2021", genre="Indie", cover=image(700, 700, label="opus"))
    tag(f"{LIB}/Ogg Album/Opus Songs/01 First.opus", title="First", track=1, **opus)
    tag(f"{LIB}/Ogg Album/Opus Songs/02 Second.opus", title="Second", track=2, **opus)
    tag(f"{LIB}/Ogg Album/Vorbis Single/Single.ogg", title="Single", artist="Vorbis Act", album="Vorbis Single",
        albumartist="Vorbis Act", year="2022", genre="Pop", cover=image(800, 800, label="vorbis"))

    # F: one folder, album spelled three ways, two different covers
    kid = dict(artist="Radiohead", albumartist="Radiohead", year="2000", genre="Electronic")
    tag(f"{LIB}/Radiohead/Kid A/01 Everything In Its Right Place.mp3", title="Everything In Its Right Place", album="Kid A", track=1,
        cover=image(600, 600, color=(240, 240, 240), label="Kid A"), **kid)
    tag(f"{LIB}/Radiohead/Kid A/02 Kid A.mp3", title="Kid A", album="kid a", track=2, cover=image(600, 600, color=(90, 90, 160), label="other"), **kid)
    tag(f"{LIB}/Radiohead/Kid A/03 The National Anthem.mp3", title="The National Anthem", album="Kid A (Disc 2)", track=1,
        cover=image(600, 600, color=(240, 240, 240), label="Kid A"), **kid)

    # G: two discs, one track without a disc number, duplicate track 2 on disc 1
    double = dict(artist="Double Act", album="Double Album", albumartist="Double Act", year="1999", genre="Rock", cover=image(600, 600, label="double"))
    tag(f"{LIB}/Double Act/Double Album/1-01.flac", title="Disc One Opener", track=1, disc=1, **double)
    tag(f"{LIB}/Double Act/Double Album/1-02.flac", title="Disc One Second", track=2, disc=1, **double)
    tag(f"{LIB}/Double Act/Double Album/2-01.flac", title="Disc Two Opener", track=1, disc=2, **double)
    tag(f"{LIB}/Double Act/Double Album/x-02.flac", title="Lost Disc Number", track=2, **double)

    # H: no title or artist at all
    tag(f"{LIB}/Messy/No Tags/untagged.mp3", album="No Tags", cover=big, year="2001", genre="Rock")

    # I: broken and unsupported files
    os.makedirs(f"{LIB}/Broken", exist_ok=True)
    open(f"{LIB}/Broken/empty.mp3", "wb").close()
    with open(f"{LIB}/Broken/garbage.flac", "wb") as fh:
        fh.write(b"fLaC" + os.urandom(64))
    with open(f"{LIB}/Broken/song.ape", "wb") as fh:
        fh.write(b"MAC " + b"\0" * 32)

    # images for the header-size tests
    for fmt, ext in (("JPEG", "jpg"), ("PNG", "png"), ("GIF", "gif"), ("BMP", "bmp"), ("WEBP", "webp")):
        with open(f"{IMG}/sample.{ext}", "wb") as fh:
            fh.write(image(321, 123, fmt=fmt))
    lossless = Image.new("RGB", (321, 123), (1, 2, 3))
    lossless.save(f"{IMG}/lossless.webp", "WEBP", lossless=True)


if __name__ == "__main__":
    main()
