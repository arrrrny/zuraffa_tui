#!/usr/bin/env bash
# local_ci.sh — run THIS repository's CI gate locally through zuraffa_ci.
#
# Standardized on zuraffa_ci (^1.5.7): this wrapper resolves a satisfying
# engine with scripts/zci_engine.sh, guards the pin, and delegates to
# `zuraffa_ci:local_ci`, which reads .github/workflows and runs the same jobs
# GitHub Actions runs. The workflow — not this file — defines the gate: edit
# .github/workflows/* and the local run changes with it.
#
# Usage:
#   ./scripts/local_ci.sh                      run the gate (every job, in order)
#   ./scripts/local_ci.sh --dry-run | --plan    print the job plan, run nothing
#   ./scripts/local_ci.sh --list                list workflows, triggers and jobs
#   ./scripts/local_ci.sh --job <id>            run one job (by job id)
#   ./scripts/local_ci.sh --event push          simulate the push-triggered workflow
#   ./scripts/local_ci.sh --workflow <path>     restrict to workflow files
#   ./scripts/local_ci.sh --keep-going          do not stop at the first failure
#   ./scripts/local_ci.sh --include-mutation    also run the mutation sweeps (hours)
#
# What it cannot reproduce, and says so instead of guessing:
#   * jobs whose `runs-on:` names another OS are reported INCONCLUSIVE-OFF-PLATFORM
#     unless --run-off-platform is given (then each runs natively and every
#     verdict carries the OS it was written for).
#   * steps needing GitHub secrets/context are skipped with the reason printed,
#     never run with a guessed value; operator-supplied secrets use
#     LOCAL_CI_SECRET_<NAME> / LOCAL_CI_SECRETS (values are never echoed).
#
# Exit status: 0 when every executed job/step passed, 1 otherwise; 2 usage,
# 4 inconclusive/timeout, as zuraffa_ci:local_ci reports.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PATH="${PUB_CACHE:-$HOME/.pub-cache}/bin:$PATH"
export PATH
: "${ZURAFFA_CI_VERSION:=^1.5.7}"
export ZURAFFA_CI_VERSION

# The engine's per-step hard ceiling defaults to 45m (zuraffa_ci), which is
# below one shard of a changed-scope mutation sweep; raise it for a gate
# invocation. A caller-supplied --step-timeout/--timeout wins, and a subcommand
# (`coverage`, `workspace`, ...) is dispatched on its own first argument, so it
# is never given a flag its parser does not know.
STEP_TIMEOUT_DEFAULT=18000
step_timeout_args=()
if [ $# -eq 0 ] || [ "${1#-}" != "$1" ]; then
  has_timeout=0
  for arg in "$@"; do
    case "$arg" in
      --step-timeout|--step-timeout=*|--timeout|--timeout=*) has_timeout=1 ;;
    esac
  done
  if [ "$has_timeout" -eq 0 ]; then
    step_timeout_args=(--step-timeout "$STEP_TIMEOUT_DEFAULT")
  fi
fi

if [ -n "${ZURAFFA_CI_PACKAGE:-}" ]; then
  case "$ZURAFFA_CI_PACKAGE" in
    /*) PACKAGE_DIR="$ZURAFFA_CI_PACKAGE" ;;
    *) PACKAGE_DIR="$PWD/$ZURAFFA_CI_PACKAGE" ;;
  esac
  if [ ! -f "$PACKAGE_DIR/pubspec.yaml" ]; then
    echo "local_ci: no zuraffa_ci at $PACKAGE_DIR" >&2
    exit 2
  fi
  cd "$ROOT_DIR"
  exec dart run "$PACKAGE_DIR/bin/local_ci.dart" --repo "$ROOT_DIR" \
    ${step_timeout_args[@]+"${step_timeout_args[@]}"} "$@"
fi

. "$ROOT_DIR/scripts/zci_engine.sh"
zci_engine_guard || exit 2
cd "$ROOT_DIR"
exec dart pub global run zuraffa_ci:local_ci --repo "$ROOT_DIR" \
  ${step_timeout_args[@]+"${step_timeout_args[@]}"} "$@"