#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if (( $# > 1 )) || [[ $# == 1 && $1 != --export-windows ]]; then
    echo "Usage: bash tools/smoke.sh [--export-windows]" >&2
    exit 2
fi

engine=${GODOT:-godot}
expected=4.7.2.stable.official.ed1daf0bf
version=$("$engine" --version)
version=${version%$'\r'}
if [[ "$version" != "$expected" ]]; then
    echo "Expected Godot $expected, found $version" >&2
    exit 1
fi

(cd docs/design && sha256sum -c SHA256SUMS)

# Some editor and script errors leave the process exit code at zero.
run_checked() {
    local status=0
    output=$("$@" 2>&1) || status=$?
    printf '%s\n' "$output"
    if (( status != 0 )) || grep -q 'ERROR:' <<< "$output"; then
        exit 1
    fi
}

run_headless() {
    run_checked "$engine" --headless --path . "$@"
}

run_headless --import
run_headless --quit-after 3
run_headless --quit-after 15 -- --faction-report
grep -q '^PASS: Three contracts paid' <<< "$output"
run_headless --quit-after 15 -- --diplomacy-report
grep -q '^PASS: Pact enforced' <<< "$output"
run_headless --quit-after 15 -- --service-report
grep -q '^PASS: Service payroll' <<< "$output"
run_headless --quit-after 15 -- --campaign-report
grep -q '^PASS: 3 unattended ten-year campaigns' <<< "$output"
run_headless --script res://tests/validate_content.gd --quit-after 120 -- res://tests/fixtures/content/valid.json
grep -q '^Validated ' <<< "$output"
run_headless --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/ships.json
grep -q '^Validated 23 definitions ' <<< "$output"
run_headless --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/commodities.json
grep -q '^Validated 8 definitions ' <<< "$output"
run_headless --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/production.json
grep -q '^Validated 8 definitions ' <<< "$output"
run_headless --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/progression.json
grep -q '^Validated 21 definitions ' <<< "$output"
run_headless --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/contracts.json
grep -q '^Validated 5 definitions ' <<< "$output"
run_headless --script res://tests/run.gd --quit-after 240
grep -Eq '^PASS: [1-9][0-9]* checks$' <<< "${output//$'\r'/}"

if [[ ${1:-} == --export-windows ]]; then
    # A fresh directory prevents a stale executable from passing the check.
    mkdir -p build
    out=$(mktemp -d build/windows.XXXXXXXX)
    run_headless --export-release "Windows Desktop" "$out/Veyrspan.exe"
    for file in Veyrspan.exe Veyrspan.console.exe Veyrspan.pck; do
        [[ -s "$out/$file" ]] || { echo "Missing $out/$file" >&2; exit 1; }
    done
    echo "Windows x86-64 release exported to $out"
    if [[ ${OS:-} == Windows_NT || ${RUNNER_OS:-} == Windows ]]; then
        cd "$out"
        run_checked ./Veyrspan.console.exe --headless --verbose --quit-after 3
        grep -Fq 'Veyrspan main menu ready' <<< "$output"
        echo "Windows release reached the main menu and exited successfully"
        run_checked ./Veyrspan.console.exe --headless --quit-after 15 -- --faction-report
        grep -q '^PASS: Three contracts paid' <<< "$output"
        run_checked ./Veyrspan.console.exe --headless --quit-after 15 -- --diplomacy-report
        grep -q '^PASS: Pact enforced' <<< "$output"
        run_checked ./Veyrspan.console.exe --headless --quit-after 15 -- --service-report
        grep -q '^PASS: Service payroll' <<< "$output"
        run_checked ./Veyrspan.console.exe --headless --quit-after 15 -- --campaign-report
        grep -q '^PASS: 3 unattended ten-year campaigns' <<< "$output"
    else
        echo "Native launch skipped on this host. Run the same check on Windows."
    fi
fi
