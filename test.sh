#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
target="$(uname -m)-apple-macosx14.0"
mkdir -p .build/cache
swiftc -target "$target" -module-cache-path .build/cache Sources/Scan.swift Tests/main.swift -o .build/tests
.build/tests
swiftc -target "$target" -module-cache-path .build/cache -D MODEL_TEST Sources/*.swift Tests/Refresh.swift -o .build/refresh
.build/refresh
