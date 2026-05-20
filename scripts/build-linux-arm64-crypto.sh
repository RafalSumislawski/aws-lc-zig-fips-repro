#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

fips="${FIPS:-0}"
source_dir="$PWD/aws-lc"
build_dir="$PWD/build/linux-arm64"
cmake_args=()

if [[ "$fips" == "1" ]]; then
  build_dir="$PWD/build/linux-arm64-fips"
  cmake_args+=(-DFIPS=1)
fi

rm -rf "$build_dir"
mkdir -p "$build_dir"

cmake "$source_dir" \
  -B "$build_dir/cmake-build" \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TOOL=OFF \
  -DBUILD_TESTING=OFF \
  -DCMAKE_VERBOSE_MAKEFILE=ON \
  -DCMAKE_MESSAGE_LOG_LEVEL=DEBUG \
  "${cmake_args[@]}"

cmake --build "$build_dir/cmake-build" --target crypto --verbose
