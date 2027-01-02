# YouTube Downloader

Save a video, audio-only MP3 or a clip from a video you own or have permission to download. Choose [Python](python/yt.py) for native Windows PowerShell, macOS or Linux, or [yt.sh](yt.sh) for Git Bash on Windows and POSIX shells. Both use the same switches and require yt-dlp, FFmpeg and ffprobe.

## Windows setup

In PowerShell, install the media tools with WinGet. FFmpeg includes ffprobe. Deno supports YouTube's JavaScript challenges.

```powershell
winget install --id yt-dlp.yt-dlp --exact --source winget
winget install --id Gyan.FFmpeg --exact --source winget
winget install --id DenoLand.Deno --exact --source winget
```

Choose one or both ways to run the downloader. Skip tools you already have.

```powershell
# Python 3.9 or newer, no pip packages required
winget install --id Python.Python.3.13 --exact --source winget

# Git for Windows includes Git Bash
winget install --id Git.Git --exact --source winget
```

Reopen PowerShell, then verify the tools.

```powershell
yt-dlp --version
ffmpeg -version
ffprobe -version
deno --version
```

Download and extract the [repository ZIP](https://github.com/vgbhat/codex-learning/archive/refs/heads/main.zip) or use Git to clone it. Open the extracted or cloned `youtube_downloader` folder in your terminal.

### Python in PowerShell

Replace `VIDEO_ID` with an 11-character ID. Choose an existing output folder.

```powershell
py -3 python/yt.py -h
$url = "https://www.youtube.com/watch?v=VIDEO_ID"
py -3 python/yt.py -u $url -o "$HOME\Downloads\My clip.mp4" -b 0:05.300 -e 0:15.500
py -3 python/yt.py -u $url -o "audio.mp3"
```

If the Python launcher is unavailable, substitute `python` for `py -3` after checking `python --version`.

### Shell in Git Bash

Open Git Bash in the same folder. Use forward slashes for Windows paths.

```sh
bash yt.sh -h
bash yt.sh -u "https://youtu.be/VIDEO_ID" -o "$HOME/Downloads/My clip.mp4" -q 720
```

The shell files use LF line endings. If you see a carriage return error, check out the scripts again with the included `.gitattributes` file.

## macOS setup

On macOS with Homebrew, run the following from the repository root. FFmpeg includes ffprobe.

```sh
brew install yt-dlp ffmpeg deno
cd youtube_downloader
./yt.sh -h
# Alternatively, with Python 3.9 or newer
python3 python/yt.py -h
```

## Examples

In a POSIX shell, substitute `python3 python/yt.py` for `./yt.sh` to use Python.

Replace `VIDEO_ID` with the video's 11-character ID. Quote URLs and filenames, especially when they contain ampersands or spaces.

```sh
url='https://www.youtube.com/watch?v=VIDEO_ID'

# Full video
./yt.sh -u "$url" -o "My video.mp4"

# Audio only, full length or clipped
./yt.sh -u "$url" -o audio.mp3
./yt.sh -u "$url" -o excerpt.mp3 -b 0:05.300 -e 0:15.500

# A 90-second clip at up to 720p
./yt.sh -u "$url" -o clip.mp4 -b 00:01:00 -e 00:02:30 -q 720

# Start at 5 minutes and 30.300 seconds
./yt.sh -u "$url" -o precise.mp4 -b 5:30.300 -e 5:35.123456

# From the one-minute mark through the end
./yt.sh -u "$url" -o remainder.mkv -b 00:01:00

# First 30 seconds
./yt.sh -u "$url" -o opening.webm -e 00:00:30
```

| Option | Behavior |
| --- | --- |
| `-u URL` | Required. Accepts YouTube watch, Shorts, live, embed and youtu.be links. |
| `-o FILE` | Required. Use a new file ending in .mp4, .mkv, .mov, .webm or .mp3 in an existing directory. |
| `-b TIME` | Start time, defaulting to zero. |
| `-e TIME` | Absolute end time, defaulting to the end of the video. |
| `-q HEIGHT` | Maximum height in pixels. Defaults to yt-dlp's format selection. |
| `-v` | Show yt-dlp diagnostics. Review logs for private details before sharing. |
| `-U` | Upgrade yt-dlp using WinGet on Windows or Homebrew on macOS. Use alone. On Linux use your package manager. |
| `-h` | Show help. |

## Behavior and limitations

- Both timestamps accept `M:SS`, `MM:SS` or `HH:MM:SS` with an optional decimal point and one to six digits. Minutes and seconds range from 00 to 59. Use `01:00:00` for one hour.
- `5:30.300` means 5 minutes, 30 seconds and 300 milliseconds. For 300 microseconds use `5:30.000300`. Actual cut points depend on video frames and audio samples.
- The end must follow the start. When duration is known, the script rejects a start at or beyond the duration and an end beyond it.
- Clips use yt-dlp's section downloads and re-encode at cuts. Timing and bandwidth savings depend on the stream. Some formats cannot be partially downloaded.
- The script ignores user yt-dlp configuration, requests a single video and leaves the cache intact.
- MP3 output prefers an audio-only source and falls back to a combined stream. FFmpeg encodes only the first audio track using libmp3lame at variable quality setting 2. Omit the video height option `-q` for MP3.
- For video, FFmpeg first tries to copy streams into the requested container. If that fails, conversion can take longer and affect quality.
- Temporary files stay beside the destination and are cleaned up on exit or interruption. Windows uses a move on the same volume. On macOS and Linux the destination filesystem must support hard links. Existing files are preserved.
- Download exit codes are 0 for success, 1 for output errors, 2 for usage errors, 3 for missing tools, 4 for download or range failures and 5 for media processing failures.

## Offline tests

Run `py -3 python/test_yt.py` in PowerShell or `python3 python/test_yt.py` on macOS and Linux for standalone Python tests.

On macOS or Linux run `sh test_yt.sh` and `sh test_yt.sh python` for the shared integration suite. Git Bash supports the shell suite with `bash test_yt.sh`. The tests use FFmpeg with libx264 to generate a four-second video with silent audio, route yt-dlp to that local file and simulate package upgrades. They exercise argument validation, clipping, output protection and cleanup without contacting YouTube.
