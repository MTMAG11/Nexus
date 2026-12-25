#!/bin/bash
# Says what a run on GitHub means: everything passed, a check really failed, or GitHub had no Mac free and nothing was tried.
#   scripts/ci-verdict.sh <run id> [attempt]      by hand, for any run (needs gh)
# In a workflow the last job runs it with CANCEL=1: a run for which no Mac was free ends grey ("cancelled"), never green, and red is kept for failures.
# Exit: 0 passed, 1 a check failed, 3 nothing was tried.
set -uo pipefail
RUN=${1:?run id}; REPO=${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}
TRY=${2:-$(gh api "repos/$REPO/actions/runs/$RUN" -q .run_attempt)} || exit 2
jobs=$(gh api "repos/$REPO/actions/runs/$RUN/attempts/$TRY/jobs" -q '.jobs[]|select(.name!="Result")|[.name,.status,(.conclusion//"-"),(.steps|length),([.steps[]|select(.conclusion=="failure")|.name]|join(", "))]|map(tostring)|join("\t")') || exit 2
failed=0; untried=0; out=""
while IFS=$'\t' read -r name status conclusion steps where; do
  [ -n "$name" ] || continue
  case "$status/$conclusion" in
    completed/success|completed/skipped) out+="passed: $name"$'\n';;
    completed/cancelled|completed/failure) if [ "$steps" = 0 ]; then untried=1; out+="NOT TRIED: $name. GitHub had no machine free; this says nothing about the code."$'\n'
      elif [ "$conclusion" = cancelled ]; then untried=1; out+="stopped before it was done: $name"$'\n'; else failed=1; out+="FAILED: $name, at: ${where:-unknown}"$'\n'; fi;;
    completed/*) failed=1; out+="FAILED: $name ($conclusion)"$'\n';;
    *) untried=1; out+="not finished: $name ($status)"$'\n';;
  esac
done <<< "$jobs"
printf '%s' "$out"; [ -z "${GITHUB_STEP_SUMMARY:-}" ] || printf '%s' "$out" | sed 's/$/  /' >> "$GITHUB_STEP_SUMMARY"
[ $failed = 0 ] || { [ -z "${GITHUB_ACTIONS:-}" ] || echo "::error title=A check failed::$(printf '%s' "$out" | grep FAILED | head -3 | tr '\n' ' ')"; exit 1; }
[ $untried = 0 ] && exit 0
[ -z "${GITHUB_ACTIONS:-}" ] || echo "::warning title=Not tested::GitHub had no Mac free, or the run was stopped. Run it again; the code is not at fault."
if [ "${CANCEL:-0}" = 1 ]; then gh api -X POST "repos/$REPO/actions/runs/$RUN/cancel" > /dev/null; sleep 90; fi
exit 3
