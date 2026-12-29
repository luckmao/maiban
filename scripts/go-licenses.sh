#!/bin/bash
# Include notices for the runtime and the modules linked into the full package.
set -euo pipefail
cd "$(dirname "$0")/../vendor/batt"
printf 'Go toolchain and runtime\n\n'
cat "$(go env GOROOT)/LICENSE"
go list -deps -f '{{if .Module}}{{if not .Module.Main}}{{.Module.Path}} {{.Module.Version}} {{.Module.Dir}}{{end}}{{end}}' ./cmd/batt ./cmd/charge80-hardware |
    LC_ALL=C sort -u | while read -r mod version dir; do
        printf '\n\n--- %s %s ---\n\n' "$mod" "$version"
        found=0
        for path in "$dir"/LICENSE* "$dir"/NOTICE* "$dir"/COPYING*; do
            if [ -f "$path" ]; then cat "$path"; found=1; fi
        done
        if [ "$found" != 1 ]; then echo "License missing for $mod" >&2; exit 1; fi
    done
