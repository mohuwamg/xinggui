#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
xcrun clang -O2 -fobjc-arc -framework AppKit -framework ScreenSaver -framework QuartzCore Tests/Benchmark.m -o build/Benchmark
bundle="${1:-dist/星轨.saver}"
build/Benchmark "${bundle:A}" "${2:-1}" "${3:-10}" "${4:-20}" "${5:-0}" "${6:--1}" "${7:-0}"
