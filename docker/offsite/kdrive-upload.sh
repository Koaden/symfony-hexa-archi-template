#!/bin/sh
set -eu

: "${KDRIVE_TOKEN:?KDRIVE_TOKEN is required}"
: "${KDRIVE_DRIVE_ID:?KDRIVE_DRIVE_ID is required}"
: "${KDRIVE_FOLDER_ID:?KDRIVE_FOLDER_ID is required}"

last_uploaded=""

while true; do
  latest=$(ls -t /backups/*.dump 2>/dev/null | head -n 1 || true)

  if [ -n "$latest" ] && [ -s "$latest" ] && [ "$latest" != "$last_uploaded" ]; then
    name=$(basename "$latest")
    size=$(wc -c < "$latest")
    url="https://api.infomaniak.com/3/drive/$KDRIVE_DRIVE_ID/upload?directory_id=$KDRIVE_FOLDER_ID&file_name=$name&total_size=$size"

    if curl -fsS -X POST -H "Authorization: Bearer $KDRIVE_TOKEN" -H "Content-Type: application/octet-stream" --data-binary "@$latest" -o /dev/null "$url"; then
      echo "uploaded $name"
      last_uploaded="$latest"
    else
      echo "upload failed for $name"
    fi
  fi

  sleep 3600
done
