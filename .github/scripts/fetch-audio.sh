#!/usr/bin/env bash
# Makes audio/NNN.mp3 for every issue that links to a Google Drive recording and has no copy here
# yet, compressed for speech. clarityorbital.com/roman-digest plays these files, because Drive
# doesn't let other sites stream from it. An existing audio/NNN.mp3 is never replaced.
set -euo pipefail
mkdir -p audio
tmp=$(mktemp -d)
failed=0
for json in issues/*.json; do
  n=$(basename "$json" .json)
  [[ $n =~ ^[0-9]{3}$ ]] || continue
  [[ -e audio/$n.mp3 ]] && continue
  url=$(jq -r '.audio.url // empty' "$json")
  [[ -z $url ]] && continue
  if [[ ! $url =~ ^https://drive\.google\.com/file/d/([A-Za-z0-9_-]+) ]]; then
    echo "::error::Issue $n: the audio link is not a Google Drive file"
    failed=1
    continue
  fi
  id=${BASH_REMATCH[1]}
  # Drive answers a missing or unshared file with a web page, which ffmpeg then rejects.
  if curl -fsSL --retry 3 --max-time 300 --max-filesize 100M -o "$tmp/$n" \
      "https://drive.usercontent.google.com/download?id=$id&export=download" &&
    ffmpeg -nostdin -loglevel error -y -f mp3 -i "$tmp/$n" -map 0:a:0 -map_metadata -1 \
      -ac 1 -c:a libmp3lame -b:a 64k "$tmp/$n.mp3" &&
    [[ $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$tmp/$n.mp3" | cut -d. -f1) -ge 10 ]]; then
    mv "$tmp/$n.mp3" "audio/$n.mp3"
    echo "Issue $n: $(du -h "$tmp/$n" | cut -f1) -> $(du -h "audio/$n.mp3" | cut -f1)"
  else
    echo "::error::Issue $n: could not fetch or convert the audio"
    failed=1
  fi
done
exit $failed
