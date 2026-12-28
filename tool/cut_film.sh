#!/usr/bin/env bash
# Puts the film of everyfin.org into site/public/film: in short pieces, because Cloudflare hands out only whole files, and Safari plays no whole film from there.
#   tool/cut_film.sh <film.mp4> <poster.jpg>      The film has a whole picture (a keyframe) every four seconds. Then it goes there as it is, without loss
# Browsers keep the pieces for a week. A film that changes needs another name for "play", here, in site/_headers and in site/public/film.
set -euo pipefail
film=$(realpath "$1") poster=$(realpath "$2")
cd "$(dirname "$0")/../site/public/film"
rm -rf play && mkdir -p play/1080 play/720
piece=4
cut=(-f hls -hls_time $piece -hls_playlist_type vod -hls_segment_type fmp4 -hls_flags independent_segments -hls_fmp4_init_filename begin.mp4)

ffmpeg -v error -i "$film" -c copy -tag:v avc1 "${cut[@]}" -hls_segment_filename play/1080/%d.m4s play/1080/film.m3u8
# For phones, and for whoever saves data. The soft light on the walls needs more care than x264 gives to dark places by itself.
ffmpeg -v error -i "$film" -vf scale=1280:720:flags=lanczos -c:a copy -c:v libx264 -threads "${THREADS:-4}" -preset veryslow -crf "${CRF:-23}" -profile:v high -level 3.2 \
  -g $((piece * 60)) -keyint_min $((piece * 60)) -sc_threshold 0 -x264-params aq-mode=3:aq-strength=1.1:deblock=-1,-1 "${cut[@]}" -hls_segment_filename play/720/%d.m4s play/720/film.m3u8

# The list of both, the smaller one first: that is where Safari begins.
{
  printf '#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-INDEPENDENT-SEGMENTS\n'
  for high in 720 1080; do
    folder=play/$high
    seconds=($(grep -oP '#EXTINF:\K[\d.]+' $folder/film.m3u8))
    most=0 all=0
    for at in "${!seconds[@]}"; do
      bytes=$(stat -c %s $folder/$at.m4s)
      all=$((all + bytes))
      rate=$(awk "BEGIN { printf \"%d\", $bytes * 8 / ${seconds[at]} }")
      if ((rate > most)); then most=$rate; fi
    done
    level=$(ffprobe -v error -select_streams v -show_entries stream=level -of csv=p=0 $folder/film.m3u8 | head -1)
    average=$(awk "BEGIN { printf \"%d\", $all * 8 / ($(IFS=+; echo "${seconds[*]}")) }")
    printf '#EXT-X-STREAM-INF:BANDWIDTH=%d,AVERAGE-BANDWIDTH=%d,RESOLUTION=%dx%d,FRAME-RATE=60.000,CODECS="avc1.6400%02x,mp4a.40.2"\n%d/film.m3u8\n' \
      "$most" "$average" $((high * 16 / 9)) $high "$level" $high
  done
} > play/film.m3u8

# The film is over with its last picture. That is there without the film too, for whoever has seen it elsewhere on the page.
last=$(mktemp --suffix .png)
trap 'rm "$last"' EXIT
ffmpeg -v error -y -sseof -0.5 -i "$film" -update 1 "$last"
# The words at the foot of the poster go, because the page has its own there.
shrink() {
  for width in 700 1400; do
    magick "$1" "${@:3}" -resize "${width}x" -depth 10 -quality 52 "$2-$width.avif"
  done
  magick "$1" "${@:3}" -resize 1400x -quality 74 "$2-1400.webp"
}
shrink "$poster" poster -fill black -draw 'rectangle 0,850 1920,1080'
shrink "$last" last
du -ch play/1080 play/720 | cat
