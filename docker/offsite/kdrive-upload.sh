#!/bin/sh
set -eu

: "${KDRIVE_TOKEN:?KDRIVE_TOKEN is required}"
: "${KDRIVE_DRIVE_ID:?KDRIVE_DRIVE_ID is required}"
: "${KDRIVE_FOLDER_ID:?KDRIVE_FOLDER_ID is required}"
keep="${KDRIVE_KEEP:-30}"

api="https://api.infomaniak.com"
auth="Authorization: Bearer $KDRIVE_TOKEN"

# Prints "<name> <id>" for every dump in the kDrive folder, following the pagination cursor.
list_remote_dumps() {
  cursor=""
  while :; do
    if [ -n "$cursor" ]; then
      page=$(curl -fsS -G -H "$auth" --data-urlencode "cursor=$cursor" "$api/3/drive/$KDRIVE_DRIVE_ID/files/$KDRIVE_FOLDER_ID/files") || return 1
    else
      page=$(curl -fsS -H "$auth" "$api/3/drive/$KDRIVE_DRIVE_ID/files/$KDRIVE_FOLDER_ID/files") || return 1
    fi
    echo "$page" | grep -o '"id":[0-9]*,"name":"db-[^"]*\.dump"' | sed 's/"id":\([0-9]*\),"name":"\([^"]*\)"/\2 \1/' || true
    cursor=$(echo "$page" | sed -n 's/.*"cursor":"\([^"]*\)".*/\1/p')
    [ -n "$cursor" ] || break
  done
}

# Dump names embed their timestamp, so a reverse name sort puts the newest first.
prune_remote_dumps() {
  list_remote_dumps | sort -r | tail -n +"$((keep + 1))" | while read -r name id; do
    if curl -fsS -X DELETE -H "$auth" -o /dev/null "$api/2/drive/$KDRIVE_DRIVE_ID/files/$id"; then
      echo "pruned $name"
    else
      echo "prune failed for $name"
    fi
  done
}

last_uploaded=""

while true; do
  latest=$(ls -t /backups/*.dump 2>/dev/null | head -n 1 || true)

  if [ -n "$latest" ] && [ -s "$latest" ] && [ "$latest" != "$last_uploaded" ]; then
    name=$(basename "$latest")
    size=$(wc -c < "$latest")
    url="$api/3/drive/$KDRIVE_DRIVE_ID/upload?directory_id=$KDRIVE_FOLDER_ID&file_name=$name&total_size=$size"

    status=$(curl -sS -X POST -H "$auth" -H "Content-Type: application/octet-stream" --data-binary "@$latest" -o /dev/null -w '%{http_code}' "$url" || echo 000)

    case "$status" in
      2??) echo "uploaded $name" ;;
      409) echo "already in kDrive: $name" ;;
      *) echo "upload failed for $name (HTTP $status)" ;;
    esac

    case "$status" in
      2??|409)
        last_uploaded="$latest"
        prune_remote_dumps || echo "prune failed"
        ;;
    esac
  fi

  sleep 3600
done
