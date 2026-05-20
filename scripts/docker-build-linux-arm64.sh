#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

fips="${1:-0}"
image="${IMAGE:-aws-lc-zig-fips-repro:linux-arm64}"

docker build \
  --platform linux/arm64 \
  -f Dockerfile.linux-arm64 \
  -t "$image" \
  .

docker run --rm \
  --platform linux/arm64 \
  -v "$PWD:/work" \
  -w /work \
  -e CC=zig-cc \
  -e CXX=zig-c++ \
  -e ASM=zig-cc \
  -e CFLAGS=-Wno-incompatible-pointer-types-discards-qualifiers \
  -e FIPS="$fips" \
  "$image" \
  ./scripts/build-linux-arm64-crypto.sh
