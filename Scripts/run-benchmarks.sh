#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
ENTITIES="${1:-500000}"
swift build -c release
swift test -c release
.build/release/ECSBench --backend all --entities "$ENTITIES" --warmup 2 --repeats 5 --out Benchmarks/results
echo "Wrote Benchmarks/results"
