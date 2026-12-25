#!/bin/bash
###
### Kindle Disk Filler Utility for Linux/macOS
### This tool fills the disk to prevent automatic updates on tablets
### that have not been registered. Useful for jailbreak preparation.
###
### Usage:
###  Filler.sh [OPTIONS] [SIZE]
###
### Options:
###   -h, --help    Show this message.

# Author: iiroak (https://github.com/iiroak)

set -e

dir="fill_disk"
mkdir -p "$dir"

die() {
    set +xe
    echo '================================ DIE ===============================' >&2
    echo >&2 "$*"
    echo >&2 "Call stack:"
    local n=$((${#BASH_LINENO[@]} - 1))
    local i=0
    while [ $i -lt $n ]; do
        echo >&2 "    [$i] -- line ${BASH_LINENO[i]} -- ${FUNCNAME[i + 1]}"
        i=$((i + 1))
    done
    echo >&2 '================================ END ==============================='
    [[ $- == *i* ]] && return 1 || exit 1
}

find_next_free_index() {
    local index=0
    while true; do
        if [ ! -f "$dir/file_$index" ]; then
            echo "$index"
            return
        fi
        index=$((index + 1))
    done
}

get_free_mb() {
    df -Pm $dir | awk 'NR==2 {print $4}'
}

totalFreeMB=$(get_free_mb)
minFreeMB=
files_created=0
files_deleted=0

interrupt() {
    printf '\n[!] Interrupted.\n'
    printf '    Files created: %d, files deleted: %d\n' "$files_created" "$files_deleted"
    printf '    Target directory: %s\n' "$dir"
    exit 1
}
trap interrupt INT TERM

create_file () {
    local size=$1 path=$2
    dd if=/dev/zero of="$path" bs="$size" count=1 status=none
}

render_progress() {
    local percent=$1
    local status=$2
    local detail=$3
    local width=32
    local filled=$(( percent * width / 100 ))
    local empty=$(( width - filled ))
    local bar empty_bar

    bar=$(printf '%*s' "$filled" '' | tr ' ' '=')
    empty_bar=$(printf '%*s' "$empty" '' | tr ' ' '-')

    printf '\r\033[2K  [%s%s] %3d%%  %s%s' "$bar" "$empty_bar" "$percent" "$status" "$detail"
}

free_space() {
    echo "[!] Start freeing space..."
    local freeMB=$(get_free_mb)
    local percent=
    while true; do
        if [[ $freeMB -ge $minFreeMB ]]; then
            break
        fi

        local info=$(find "$dir" -maxdepth 1 -type f -printf '%s %p\n' | sort -n | head -n1)
        [[ -z "$info" ]] && break
        local file=$(echo "$info" | awk '{print $2}')
        local size=$(echo "$info" | awk '{print $1}')
        size=$(( (size + 1048575) / 1048576 ))

        [[ -e "${file}" ]] || die "File does not exist: '${file}'"
        rm "${file}" && files_deleted=$((files_deleted+1))

        freeMB=$(get_free_mb)
        percent=$((size * 100 / minFreeMB))
        [ $percent -gt 100 ] && percent=100
        [ $percent -lt 0 ] && percent=0
        render_progress "${percent}" "Freeing: " "$file ($size)M| Free: ${freeMB}M"
    done
}

fill_disk() {
    echo "[!] Start filling disk..."

    local i=$(find_next_free_index)
    local freeMB
    local fillableMB
    local percent

    while true; do
        freeMB=$(get_free_mb)
        fillableMB=$((freeMB - minFreeMB))

        if [ "$fillableMB" -le 0 ]; then
            break
        fi

        if [ "$fillableMB" -ge 1024 ]; then
            local fileSize=1G
        elif [ "$fillableMB" -ge 100 ]; then
            fileSize=100M
        elif [ "$fillableMB" -ge 10 ]; then
            fileSize=10M
        else
            fileSize="${fillableMB}M"
        fi

        filePath="$dir/file_$i"

        usedMB=$((totalFreeMB - freeMB))
        percent=$((usedMB * 100 / targetFillMB))
        [ $percent -gt 100 ] && percent=100
        [ $percent -lt 0 ] && percent=0

        render_progress "$percent" "Creating: " "file_$i ($fileSize)"

        create_file "$fileSize" "$filePath"

        if [ ! -f "$filePath" ]; then
            break
        fi

        i=$(find_next_free_index)
        freeMB=$(get_free_mb)

        usedMB=$((totalFreeMB - freeMB))
        percent=$((usedMB * 100 / targetFillMB))
        [ $percent -gt 100 ] && percent=100
        [ $percent -lt 0 ] && percent=0

        remainingLabel="${freeMB} MB"
        [ "$freeMB" -ge 1024 ] && remainingLabel="$(awk "BEGIN {printf \"%.1f\", $freeMB/1024}") GB"

        files_created=$((files_created+1))
        render_progress "$percent" "Done:     " "file_$((i-1)) | Free: $remainingLabel"
    done
}

while [ $# -gt 0 ] && [[ "$1" = -* ]]; do
    case "$1" in
        -h|--help) ;;
        *) die "Unrecognized opt: $1, showing usage." "$(help)" ;;
    esac
    shift
done

if [[ $# -ne 0 ]]; then
    minFreeMB="$1"
else
    cat <<- EOF

  +============================================================+
  |           Kindle Disk Filler Utility v2.0                  |
  +============================================================+
  |  Fills disk to prevent auto-updates on unregistered        |
  |  tablets. Useful for jailbreak preparation.                |
  +============================================================+


How much free space (in MB) do you want to leave on disk (current $totalFreeMB) MB?
It is highly recommended to leave only 20-50 MB (no more) to prevent updates.

  [1] 50 MB
  [2] 100 MB  (default)
  [3] 300 MB
  [4] Custom value

EOF
    read -r -p "  Enter your choice (1-4) [2]: " choice

    case "$choice" in
        1) minFreeMB=50 ;;
        2) minFreeMB=100 ;;
        3) minFreeMB=300 ;;
        4)
            read -r -p "  Enter the minimum free space in MB (e.g., 30): " custom
            if [[ "$custom" =~ ^[0-9]+$ ]] && [ "$custom" -gt 0 ]; then
                minFreeMB=$custom
            else
                echo "Invalid input. Using default (50 MB)."
                minFreeMB=50
            fi
            ;;
        *) minFreeMB=100 ;;
    esac
fi

[[ $minFreeMB =~ ^[0-9]+$ ]] || die "Bad value: $minFreeMB"

echo ""
echo "[>] Starting disk fill process..."
echo ""

totalFreeMB=$(get_free_mb)
if [[ $totalFreeMB -eq $minFreeMB ]]; then
    echo "[!] The requested free space is equal to the current free space. Nothing to do."
    echo ""
    read -r -p "Press Enter to exit..." _
    exit 0
fi

# If free space is below target, free space
if [[ $totalFreeMB -lt $minFreeMB ]]; then
    free_space
fi

totalFreeMB=$(get_free_mb)
targetFillMB=$((totalFreeMB - minFreeMB))

if [ "$targetFillMB" -gt 0 ]; then
    fill_disk
fi

printf '\n'
printf "  +---------------------------------------------------------+\n"
printf "  |  Disk fill complete!                                    |\n"
printf "  |  Files deleted: % 4d                                    |\n" $files_deleted
printf "  |  Files created: % 4d                                    |\n" $files_created
printf "  |  Target directory: %10s                           |\n" "$dir"
printf "  +---------------------------------------------------------+"
printf "\n"
read -r -p "Press Enter to exit..." _
