#!/bin/sh
# Route yt-dlp to a generated local fixture. No YouTube requests or upgrades.
set -eu
script=$(cd "$(dirname "$0")" && pwd)/yt.sh
case "${1:-shell}" in
    shell) ;;
    python) script=${script%/*}/python/yt.py ;;
    *) echo "Usage: $0 [shell|python]" >&2; exit 2 ;;
esac
case "$(uname -s):$script" in
    MINGW*:*.py|MSYS*:*.py|CYGWIN*:*.py)
        echo 'Use py -3 python/test_yt.py on Windows.' >&2; exit 2 ;;
esac
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
real=$(command -v yt-dlp)
export real tmp
ffmpeg -v error -f lavfi -i color=blue:s=160x120:d=4 -f lavfi -i anullsrc=r=44100:cl=stereo:d=4 -c:a aac -c:v libx264 -pix_fmt yuv420p fixture.mp4
uri=file://$tmp/fixture.mp4
if command -v cygpath >/dev/null; then
    uri=file:///$(cygpath -m "$tmp/fixture.mp4")
fi
cat > fixture.json <<EOF
{"id":"test","title":"fixture","duration":4,"extractor":"generic","extractor_key":"Generic","webpage_url":"$uri","url":"$uri","ext":"mp4","protocol":"https","height":120,"width":160}
EOF
cat > yt-dlp <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$tmp/args"
case ${mode:-} in
    fail) exit 1 ;;
    silent_video) ffmpeg -v error -i "$tmp/fixture.mp4" -an -c:v copy source.mp4; exit $? ;;
    broken) echo corrupt > source.mp4; exit 0 ;;
esac
# Replace the last argument (YouTube URL) with a local info file.
for arg do
    shift
    [ "$arg" = -- ] && break
    set -- "$@" "$arg"
done
shift
exec "$real" --enable-file-urls --load-info-json "$tmp/fixture.json" "$@"
EOF
printf '%s\n' '#!/bin/sh' 'echo "$@" > "$tmp/brew.log"' > brew
printf '%s\n' '#!/bin/sh' 'echo "$@" > "$tmp/winget.log"' > winget
chmod +x yt-dlp brew winget
PATH=$tmp:$PATH
url='https://www.youtube.com/watch?v=abcdefghijk&list=example'
count=0
check() {
    expected=$1
    shift
    status=0
    case "$script" in
        *.py) python3 "$script" "$@" >log 2>&1 || status=$? ;;
        *) sh "$script" "$@" >log 2>&1 || status=$? ;;
    esac
    if [ "$status" != "$expected" ]; then
        cat log >&2
        echo "Expected $expected, got $status for $*" >&2
        exit 1
    fi
    count=$((count+1))
    set -- .yt.*
    [ ! -e "$1" ]
}
check 0 -h
check 2
check 2 -u "$url"
check 2 -u "$url" -o
check 2 -u "$url" -u "$url" -o video.mp4
check 2 -u https://youtube.com.example/watch?v=abcdefghijk -o video.mp4
check 2 -u "$url" -o video.mp4 -q 0
check 2 -u "$url" -o video.mp4 -b 00:60:00
check 2 -u "$url" -o video.mp4 -b 00:00:09 -e 00:00:08
check 2 -u "$url" -o video.mp4 -b 00:00:01 -e 00:00:01
check 2 -u "$url" -o video.mp4 -e 00:00:00
for bad in 5:30. 5:30.1234567 5:60.1 1:2.3 0:00.x; do
    check 2 -u "$url" -o video.mp4 -b "$bad"
done
check 2 -u "$url" -o video.mp4 -b 5:30.300 -e 00:05:30.300000
check 2 -u "$url" -o video.mp4 -b 5:30.300001 -e 5:30.300
check 2 -u "$url" -o video.mp4 -U
[ ! -e args ] && [ ! -e brew.log ] || exit 1
case "$(uname -s):$script" in
    MINGW*|MSYS*|CYGWIN*) check 0 -U
        grep -qx 'upgrade --id yt-dlp.yt-dlp --exact --source winget' winget.log ;;
    Linux:*.py) check 3 -U ;;
    *) check 0 -U; grep -qx 'upgrade yt-dlp' brew.log ;;
esac
check 0 -u "$url" -o 'my video.mp4'
check 1 -u "$url" -o 'my video.mp4'
check 0 -u "$url" -o clip.mkv -b 00:00:01 -e 00:00:03 -v
grep -Fxq '*00:00:01-00:00:03' args
ffprobe -v error -show_entries format=duration -of csv=p=0 clip.mkv | awk 'END {exit !($1 >= 1.9 && $1 <= 2.1)}'
check 0 -u https://youtu.be/abcdefghijk -o start.mp4 -b 00:00:01
grep -Fxq '*00:00:01-inf' args
check 0 -u "$url" -o end.mp4 -q 720 -e 00:00:02
grep -Fxq '*00:00:00-00:00:02' args
check 4 -u "$url" -o beyond.mp4 -e 00:00:05
check 4 -u "$url" -o beyond.mp4 -e 0:04.000001
check 0 -u "$url" -o precise.mp4 -b 0:00.300 -e 00:00:01.800001
grep -Fxq '*0:00.300-00:00:01.800001' args
ffprobe -v error -show_entries format=duration -of csv=p=0 precise.mp4 | awk 'END {exit !($1 >= 1.4 && $1 <= 1.6)}'
check 4 -u "$url" -o beyond.mp4 -b 5:30.300 -e 5:30.300001
grep -Fxq 'duration>?330.300 & duration>=?330.300001' args
check 2 -u "$url" -o track.mp3 -q 720
check 0 -u "$url" -o 'audio only.mp3'
grep -Fxq 'ba/b' args
check 1 -u "$url" -o 'audio only.mp3'
check 0 -u "$url" -o excerpt.mp3 -b 0:00.300 -e 0:01.800
for audio in 'audio only.mp3' excerpt.mp3; do
    [ "$(ffprobe -v error -show_entries stream=codec_name -of csv=p=0 "$audio")" = mp3 ]
done
ffprobe -v error -show_entries format=duration -of csv=p=0 excerpt.mp3 | awk 'END {exit !($1 >= 1.4 && $1 <= 1.65)}'
export mode=silent_video
check 5 -u "$url" -o missing.mp3
[ ! -e missing.mp3 ]
export mode=fail
check 4 -u "$url" -o failed.mp4 -q 720
grep -Fxq 'bv[height<=720]+ba/b[height<=720]' args
export mode=broken
check 5 -u "$url" -o failed.mp4
[ ! -e failed.mp4 ]
echo "$count checks passed"
