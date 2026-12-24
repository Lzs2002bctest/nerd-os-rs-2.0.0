#!/bin/bash
# Build the NerdOS (Rust) firmware for the NerdQAxe++ with the 480x320
# (LilyGO T-Display-S3 3.5") display layout.
#
# Usage:
#   ./build_480x320.sh            # build in the Docker build image
#   ./build_480x320.sh --local    # build with the local ESP-IDF / Rust env
#
# Output: build/esp-miner.bin, build/www.bin and
#         build/esp-miner-factory-NerdQaxe++-480x320.bin (when esptool.py is
#         available; the factory image is only the app/partitions, without
#         config.bin - run ./merge_bin.sh -c to include a config.bin).

set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"

export BOARD="NERDQAXEPLUS2"
export BIGSCREEN="1"

MODE="${1:-docker}"
if [ "$#" -gt 0 ]; then
    shift
fi

if [ "$MODE" = "--local" ]; then
    # Expects IDF_PATH exported and idf.py / cargo on PATH.
    idf.py set-target esp32s3
    idf.py build
else
    ./docker/idf.sh set-target esp32s3
    ./docker/idf.sh build
fi

OUT="build/esp-miner-factory-NerdQaxe++-480x320.bin"
if command -v esptool.py >/dev/null 2>&1; then
    ./merge_bin.sh "$OUT"
    echo "Factory image: $OUT"
else
    echo "esptool.py not found in PATH; skipped merging $OUT"
fi
echo "Firmware: build/esp-miner.bin"