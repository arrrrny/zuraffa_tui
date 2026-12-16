#!/usr/bin/env bash
# Thin adapter over the shared 100% mutation gate (`zuraffa_mutation_gate`).
#
# The model — scope parsing, shard partition, manifest emission, report
# grading, diff scoping — lives in the published package so every repo in the
# fleet runs one gate instead of a forked script. What remains here is this
# repository's configuration: the scope manifest it sweeps.
#
# Usage (same surface as the package, `--config` defaulted):
#   scripts/mutation_gate.sh [--run | --report <xml>] [--base <ref> --head <ref>]
#                            [--measure-weights <table>] [--emit-shard-config <i>/<n> <out>]
#                            [--matrix shard ...]  (see `--help`)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$HERE/.." && pwd)"
TARGET="$(pwd)"

args=()
have_scope=0
while [ $# -gt 0 ]; do
    case "$1" in
        --scope)
            # The package's spelling is --config; this adapter keeps the
            # fleet-wide --scope name.
            args+=(--config "$2"); have_scope=1; shift 2 ;;
        *)
            args+=("$1"); shift ;;
    esac
done

[ "$have_scope" -eq 0 ] && args+=(--config mutation-scope.xml)

# The gate measures the tree the caller is standing in; the package that
# supplies it lives beside this script.
cd "$REPO_ROOT"
exec dart run zuraffa_mutation_gate:zmutation_gate --root "$TARGET" "${args[@]}"
