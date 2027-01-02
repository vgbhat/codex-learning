"""Save one YouTube video, audio track or clip using yt-dlp and FFmpeg."""

from __future__ import annotations

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from decimal import Decimal
from tempfile import TemporaryDirectory
from typing import NoReturn

URL = re.compile(
    r"https?://(?:youtu\.be/|(?:(?:www|m|music)\.)?youtube\.com/"
    r"(?:watch\?(?:[^&#]*&)*v=|(?:shorts|live|embed)/))[\w-]{11}(?:[?&#/].*)?",
    re.ASCII,
)


def fail(code: int, message: str) -> NoReturn:
    print(f"Error: {message}", file=sys.stderr)
    raise SystemExit(code)


def seconds(value: str) -> Decimal:
    """Convert timestamps without rounding fractional seconds."""
    if not re.fullmatch(r"(?:[0-9]{2}:[0-5][0-9]|[0-5]?[0-9]):[0-5][0-9](?:\.[0-9]{1,6})?", value):
        raise ValueError("Use M:SS or HH:MM:SS with up to six fractional digits.")
    total = Decimal(0)
    for part in value.split(":"):
        total = total * 60 + Decimal(part)
    return total


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__, epilog="Use -U alone to upgrade yt-dlp.")
    parser.add_argument("-u", required=True, metavar="URL", action="append")
    parser.add_argument("-o", required=True, metavar="FILE", action="append",
                        help="new .mp4, .mkv, .mov, .webm or .mp3 file")
    for flag, help_text in [("-b", "start"), ("-e", "end")]:
        parser.add_argument(flag, action="append", metavar="TIME",
                            help=f"{help_text} time, e.g. 5:30.300 or 01:05:30")
    parser.add_argument("-q", action="append", metavar="HEIGHT", help="maximum video height")
    parser.add_argument("-v", action="store_true", help="verbose yt-dlp diagnostics")
    args = parser.parse_args(argv)
    for key in ("u", "o", "b", "e", "q"):
        values = getattr(args, key)
        if values:
            if len(values) != 1:
                parser.error(f"Duplicate option -{key}")
            setattr(args, key, values[0])
    if not URL.fullmatch(args.u) or re.search(r"\s", args.u):
        parser.error("Expected a YouTube URL with an 11-character video ID.")
    args.o = Path(args.o).absolute()
    if args.o.suffix not in {".mp3", ".mp4", ".mov", ".mkv", ".webm"}:
        parser.error("Unsupported output extension.")
    if args.q is not None and (args.o.suffix == ".mp3" or not re.fullmatch("[1-9][0-9]*", args.q)):
        parser.error("Use a positive height for video only.")
    try:
        args.start = seconds(args.b) if args.b is not None else Decimal(0)
        args.end = seconds(args.e) if args.e is not None else None
    except ValueError as error:
        parser.error(str(error))
    if args.end is not None and args.end <= args.start:
        parser.error("End must be after start.")
    return args


def download(args: argparse.Namespace, work: Path) -> Path:
    command = ["yt-dlp", "--ignore-config", "--no-playlist", "--no-overwrites",
               "-o", "source.%(ext)s"]
    if args.v:
        command.append("--verbose")
    if args.o.suffix == ".mp3":
        command.extend(["-f", "ba/b"])
    elif args.q:
        command.extend(["-f", f"bv[height<={args.q}]+ba/b[height<={args.q}]"])
    if args.b or args.e:
        limits = f"duration>?{args.start}"
        if args.e:
            limits += f" & duration>=?{args.end}"
        command.extend(["--download-sections", f"*{args.b or '00:00:00'}-{args.e or 'inf'}",
                        "--force-keyframes-at-cuts", "--match-filters", limits,
                        "--print-to-file", "before_dl:duration", "duration.txt"])
    if subprocess.run(command + ["--", args.u], cwd=work).returncode:
        fail(4, "Download failed.")
    duration = work / "duration.txt"
    if duration.exists():
        value = duration.read_text(encoding="utf-8").strip()
        if re.fullmatch(r"[0-9]+(?:\.[0-9]+)?", value):
            length = Decimal(value)
            if args.start >= length or (args.end is not None and args.end > length):
                fail(4, "Requested time range exceeds video duration.")
    sources = list(work.glob("source.*"))
    if len(sources) != 1 or not sources[0].stat().st_size:
        fail(4, "Expected one download. Check the time range and format.")
    return sources[0]


def convert(source: Path, result: Path) -> None:
    ffmpeg = ["ffmpeg", "-nostdin", "-v", "error", "-i", str(source)]
    audio = result.suffix == ".mp3"
    if audio:
        options = ["-map", "0:a:0", "-vn", "-c:a", "libmp3lame", "-q:a", "2"]
        if subprocess.run(ffmpeg + options + [str(result)]).returncode:
            fail(5, "MP3 conversion failed. Check the audio track and libmp3lame.")
    else:
        ffmpeg.extend(["-map", "0:v:0", "-map", "0:a:0?"])
        if subprocess.run(ffmpeg + ["-c", "copy", str(result)]).returncode:
            if subprocess.run(ffmpeg + ["-y", str(result)]).returncode:
                fail(5, "Video conversion failed.")
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0" if audio else "v:0",
         "-read_intervals", "%+#1", "-count_packets", "-show_entries",
         "stream=nb_read_packets", "-of", "csv=p=0", str(result)],
        stdout=subprocess.PIPE, text=True,
    )
    if probe.returncode or probe.stdout.strip() != "1":
        fail(5, "Cannot verify output media.")


def upgrade() -> int:
    if sys.platform == "win32":
        command = ["winget", "upgrade", "--id", "yt-dlp.yt-dlp", "--exact", "--source", "winget"]
    elif sys.platform == "darwin":
        command = ["brew", "upgrade", "yt-dlp"]
    else:
        fail(3, "Update yt-dlp using its original package manager.")
    if not shutil.which(command[0]):
        fail(3, f"Missing {command[0]}.")
    return subprocess.run(command).returncode


def main(argv: list[str]) -> int:
    if argv == ["-U"]:
        return upgrade()
    args = parse_args(argv)
    if os.path.lexists(args.o):
        fail(1, f"Output already exists: {args.o}")
    for tool in ("yt-dlp", "ffmpeg", "ffprobe"):
        if not shutil.which(tool):
            fail(3, f"Missing {tool}. See README.md for installation instructions.")
    with TemporaryDirectory(dir=args.o.parent, prefix=".yt.") as folder:
        work = Path(folder)
        result = work / ("output" + args.o.suffix)
        convert(download(args, work), result)
        # Windows rename refuses existing destinations. POSIX rename overwrites.
        if os.name == "nt":
            result.rename(args.o)
        else:
            os.link(result, args.o)
    print(f"Saved {args.o}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except OSError as error:
        fail(1, str(error))
    except KeyboardInterrupt:
        sys.exit(130)
