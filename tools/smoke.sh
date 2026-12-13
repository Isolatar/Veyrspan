#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

engine=${GODOT:-godot}
expected=4.7.2.stable.official.ed1daf0bf
version=$("$engine" --version)
if [[ "$version" != "$expected" ]]; then
    echo "Expected Godot $expected, found $version" >&2
    exit 1
fi

(cd docs/design && sha256sum -c SHA256SUMS)

# Some editor and script errors leave the process exit code at zero.
run_headless() {
    local status=0
    output=$("$engine" --headless --path . "$@" 2>&1) || status=$?
    printf '%s\n' "$output"
    if (( status != 0 )) || grep -q 'ERROR:' <<< "$output"; then
        exit 1
    fi
}

run_headless --import
run_headless --quit-after 3
run_headless --script res://tests/validate_content.gd --quit-after 120 -- res://tests/fixtures/content/valid.json
grep -q '^Validated ' <<< "$output"
run_headless --script res://tests/run.gd --quit-after 120
grep -Eq '^PASS: [1-9][0-9]* checks$' <<< "$output"
