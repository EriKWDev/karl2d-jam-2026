#!/usr/bin/env bash
#
# For each file in the input directory:
#   1. Create a copy in the output directory with a snake_case name
#      (lowercase, spaces -> underscores, commas removed).
#      - For .wav files, the copy is re-encoded to a maximally-compatible
#        16-bit PCM WAV (classic WAVEFORMAT/WAVEFORMATEX header, 44.1 kHz,
#        stereo, no metadata chunks).
#      - For everything else, it's a plain file copy.
#   2. If the file is a .wav, also create a re-encoded .ogg copy via ffmpeg
#      in the output directory.
#
# Usage: ./rename_and_convert.sh <input_dir> [output_dir]
#        output_dir defaults to the current directory.
#
# Existing files in the output directory are never overwritten.

set -euo pipefail

# if [[ $# -lt 1 || $# -gt 2 ]]; then
#     echo "Usage: $0 <input_dir> [output_dir]" >&2
#     exit 1
# fi

# input_dir="$1"
# output_dir="${2:-.}"


input_dir="./raw"
output_dir="."

if [[ ! -d "$input_dir" ]]; then
    echo "Error: input '$input_dir' is not a directory." >&2
    exit 1
fi

if [[ ! -d "$output_dir" ]]; then
    echo "Error: output '$output_dir' is not a directory." >&2
    exit 1
fi

if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "Error: ffmpeg is not installed or not in PATH." >&2
    exit 1
fi

# Resolve to absolute paths so we don't get confused by relative cwd later.
input_dir="$(cd "$input_dir" && pwd)"
output_dir="$(cd "$output_dir" && pwd)"

to_snake_case() {
    # Lowercase, drop commas, replace spaces/tabs with underscores,
    # then collapse consecutive underscores.
    local name="$1"
    name="${name,,}"                     # lowercase
    name="${name//,/}"                   # remove commas
    name="${name// /_}"                  # spaces -> underscores
    name="${name//$'\t'/_}"              # tabs   -> underscores
    while [[ "$name" == *__* ]]; do
        name="${name//__/_}"
    done
    printf '%s' "$name"
}

# List files directly inside input_dir (not recursive).
mapfile -t original_files < <(find "$input_dir" -maxdepth 1 -type f -printf '%f\n')

for original in "${original_files[@]}"; do
    src="$input_dir/$original"
    snake="$(to_snake_case "$original")"
    dst="$output_dir/$snake"
    lower="${original,,}"

    # 1. Snake-case copy.
    if [[ -e "$dst" ]]; then
        echo "Skip copy:   '$dst' already exists (from '$original')."
    else
        if [[ "$lower" == *.wav ]]; then
            # Force a maximally-compatible WAV:
            #   -map 0:a:0       only first audio stream (drop video/extras)
            #   -map_metadata -1 strip metadata chunks (LIST/INFO/etc.)
            #   -fflags +bitexact, -flags +bitexact, -rf64 never
            #                    -> classic 16-byte fmt chunk, no JUNK/RF64
            #   -c:a pcm_s16le   16-bit little-endian PCM
            #   -ar 44100 -ac 2  fixed sample rate + stereo (very safe)
            #   -f wav           explicit WAV muxer
            ffmpeg -hide_banner -loglevel error -nostdin -y \
                   -i "$src" \
                   -map 0:a:0 -map_metadata -1 \
                   -fflags +bitexact -flags +bitexact \
                   -rf64 never \
                   -c:a pcm_s16le -ar 44100 -ac 2 \
                   -f wav "$dst"
            echo "Encoded wav (16-bit, 44.1k, stereo): '$original' -> '$dst'"
        else
            cp -p -- "$src" "$dst"
            echo "Copied:                              '$original' -> '$dst'"
        fi
    fi

    # 2. If it's a .wav (case-insensitive), also make a re-encoded .ogg copy.
    if [[ "$lower" == *.wav ]]; then
        ogg="$output_dir/${snake%.*}.ogg"
        if [[ -e "$ogg" ]]; then
            echo "Skip ogg:    '$ogg' already exists (from '$original')."
        else
            # -vn drops any video stream; libvorbis is the standard ogg encoder.
            # -q:a 5 is a reasonable default (~160 kbps VBR).
            ffmpeg -hide_banner -loglevel error -nostdin \
              -i "$src" -vn \
              -map_metadata -1 \
              -fflags +bitexact \
              -ar 48000 \
              -ac 2 \
              -c:a libvorbis -q:a 5 \
              -application audio \
              "$ogg"

            echo "Encoded ogg:                         '$original' -> '$ogg'"
        fi
    fi
done

echo "Done."
