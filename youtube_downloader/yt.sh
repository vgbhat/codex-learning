#!/bin/sh
# Download one video or a time range into a private staging directory.
usage() {
    cat <<'HELP'
Usage: yt.sh -u URL -o FILE [-b TIME] [-e TIME] [-q HEIGHT] [-v]
       yt.sh -U | -h
  -u  YouTube watch, short link, Shorts, live or embed URL
  -o  New video (.mp4, .mkv, .mov, .webm) or audio-only file (.mp3)
  TIME accepts M:SS, MM:SS or HH:MM:SS with optional 1-6 fractional digits (5:30.300).
  -b  Start time (default 00:00:00)
  -e  End time (default end of video)
  -q  Maximum video height in pixels, e.g. 720 or 1080
  -v  Show verbose yt-dlp diagnostics
  -U  Upgrade yt-dlp with WinGet or Homebrew and exit
  -h  Show this help
HELP
}

fail() {
    printf 'Error: %s\n' "$2" >&2
    exit "$1"
}

seconds() {
    # Keep the decimal suffix verbatim to avoid rounding microseconds.
    LC_ALL=C awk -F: '
        NR == 1 && /^([0-9][0-9]:[0-5][0-9]|[0-5]?[0-9]):[0-5][0-9]([.][0-9]+)?$/ {
            split($NF, sec, /[.]/)
            if (length(sec[2]) > 6) exit 1
            total = (NF == 3 ? $1 * 3600 : 0) + $(NF-1) * 60 + sec[1]
            printf "%d%s\n", total, substr($NF, 3)
            valid = 1
        }
        END { if (!valid || NR != 1) exit 1 }
    ' <<EOF
$1
EOF
}

[ "$#" -gt 0 ] || { usage >&2; exit 2; }
windows=no
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) windows=yes ;; esac
if [ "$#" -eq 1 ] && [ "$1" = -U ]; then
    if [ "$windows" = yes ]; then
        command -v winget >/dev/null || fail 3 'Install App Installer to use WinGet.'
        exec winget upgrade --id yt-dlp.yt-dlp --exact --source winget
    fi
    command -v brew >/dev/null || fail 3 'Homebrew is required for -U.'
    exec brew upgrade yt-dlp
fi

url= output= start=00:00:00 end=inf quality= verbose= seen=
while getopts ':u:o:b:e:q:vhU' opt; do
    case "$opt" in
        h) usage; exit 0 ;;
        U) fail 2 'Use -U by itself.' ;;
        :) fail 2 "Missing value for -$OPTARG." ;;
        \?) fail 2 "Unknown option -$OPTARG. Use -h for help." ;;
    esac
    case "$seen" in *"$opt"*) fail 2 "Duplicate option -$opt." ;; esac
    seen=$seen$opt
    case "$opt" in
        u) url=$OPTARG ;;
        o) output=$OPTARG ;;
        b) start=$OPTARG ;;
        e) end=$OPTARG ;;
        q) quality=$OPTARG ;;
        v) verbose=yes ;;
    esac
done
shift "$((OPTIND - 1))"
[ "$#" -eq 0 ] || fail 2 'Unexpected positional argument.'
[ -n "$url" ] && [ -n "$output" ] || fail 2 'Both -u and -o are required.'
case "$url" in *[[:space:]]*) fail 2 'Whitespace in URL.' ;; esac
printf '%s\n' "$url" | grep -Eq '^https?://(youtu\.be/|((www|m|music)\.)?youtube\.com/(watch\?([^&#]*&)*v=|(shorts|live|embed)/))[A-Za-z0-9_-]{11}([?&#/].*)?$' ||
    fail 2 'Expected a YouTube video URL with an 11-character ID.'

begin_seconds=$(seconds "$start") || fail 2 'Invalid start time. Use M:SS or HH:MM:SS with up to six fractional digits.'
case "$seen" in
    *e*) end_seconds=$(seconds "$end") || fail 2 'Invalid end time. Use M:SS or HH:MM:SS with up to six fractional digits.'
         LC_ALL=C awk -v a="$begin_seconds" -v b="$end_seconds" 'BEGIN { exit !(b+0 > a+0) }' || fail 2 'End must be after start.' ;;
esac
case "$seen" in
    *q*) case "$quality" in ''|0*|*[!0-9]*) fail 2 'Use a positive height such as 720.' ;; esac ;;
esac
ext=${output##*.}
case "$output" in
    *.mp3) [ -z "$quality" ] || fail 2 'Video height (-q) does not apply to MP3.'
           stream=a:0 ;;
    *.mp4|*.mkv|*.mov|*.webm) stream=v:0 ;;
    *) fail 2 'Use .mp4, .mov, .mkv, .webm or .mp3.' ;;
esac
if [ "$windows" = yes ]; then
    output=$(cygpath -u "$output") || fail 1 'Invalid Windows path.'
fi
case "$output" in /*) ;; *) output=./$output ;; esac
[ ! -e "$output" ] && [ ! -L "$output" ] || fail 1 "Output already exists: $output"
for tool in yt-dlp ffmpeg ffprobe; do
    command -v "$tool" >/dev/null || fail 3 "Missing $tool. Install yt-dlp and FFmpeg using the setup instructions in README.md."
done

work=$(mktemp -d "${output%/*}/.yt.XXXXXXXX") || fail 1 'Cannot create staging directory beside output.'
trap 'rm -rf "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

set -- --ignore-config --no-playlist --no-overwrites -o 'source.%(ext)s'
[ -z "$verbose" ] || set -- "$@" --verbose
if [ "$ext" = mp3 ]; then
    set -- "$@" -f 'ba/b'
elif [ -n "$quality" ]; then
    set -- "$@" -f "bv[height<=$quality]+ba/b[height<=$quality]"
fi
case "$seen" in
    *[be]*) set -- "$@" --download-sections "*$start-$end" --force-keyframes-at-cuts
            # Skip known out-of-range requests before downloading.
            filter="duration>?$begin_seconds"
            [ "$end" = inf ] || filter="$filter & duration>=?$end_seconds"
            set -- "$@" --match-filters "$filter" --print-to-file before_dl:duration duration.txt ;;
esac

(cd "$work" && exec yt-dlp "$@" -- "$url") || fail 4 'Download failed.'
# yt-dlp can round fractional duration filters and silently shorten the clip.
if [ -s "$work/duration.txt" ]; then
    LC_ALL=C awk -v start="$begin_seconds" -v stop="${end_seconds:-}" '
        { sub(/\r$/, "") }
        $1 ~ /^[0-9]+([.][0-9]+)?$/ {
            if (start+0 >= $1 || (stop != "" && stop+0 > $1)) exit 1
        }
    ' "$work/duration.txt" || fail 4 'Requested time range exceeds video duration.'
fi
set -- "$work"/source.*
[ "$#" -eq 1 ] && [ -s "$1" ] || fail 4 'No unique video downloaded. Check the requested range and video duration.'
result=$work/output.$ext
if [ "$ext" = mp3 ]; then
    ffmpeg -nostdin -v error -i "$1" -map 0:a:0 -vn -c:a libmp3lame -q:a 2 "$result" ||
        fail 5 'MP3 conversion failed. Check for an audio track and FFmpeg with libmp3lame.'
# Prefer a lossless container change. Convert only if the codecs are incompatible.
elif ! ffmpeg -nostdin -v error -i "$1" -map 0:v:0 -map '0:a:0?' -c copy "$result"; then
    printf 'Retrying with codec conversion.\n' >&2
    ffmpeg -nostdin -v error -y -i "$1" -map 0:v:0 -map '0:a:0?' "$result" ||
        fail 5 'Video conversion failed.'
fi
frames=$(ffprobe -v error -select_streams "$stream" -read_intervals '%+#1' -count_packets \
    -show_entries stream=nb_read_packets -of csv=p=0 "$result") || fail 5 'Cannot verify output.'
# Native Windows programs emit CRLF even when launched by Git Bash.
frames=$(printf '%s' "$frames" | tr -d '\r')
[ "$frames" = 1 ] || fail 5 'No media packets in output.'
if [ "$windows" = yes ]; then
    # Git Bash includes GNU mv. Same-volume moves also work on exFAT.
    mv -nT "$result" "$output" && [ ! -e "$result" ] ||
        fail 1 'Could not move output without overwriting another file.'
else
    ln "$result" "$output" || fail 1 'Cannot create output without overwriting another file.'
fi
printf 'Saved %s\n' "$output"
