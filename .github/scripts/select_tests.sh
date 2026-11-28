#!/bin/sh
# Decides which tests the CI runs after the smoke tests (which always run first, see validation.yml).
#
#   nightly schedule                       -> full       (whole suite, slow tests included)
#   manual run (workflow_dispatch)         -> the scope chosen in "Run workflow" (full or regression)
#   push / pull request touching the bench -> full       (env/ or docker-compose.yml changed)
#   any other push / pull request          -> regression (every test except the slow ones)
#
# Input (environment): EVENT (github.event_name), BEFORE (push: previous commit of the branch), BASE (pull request:
# base commit), SCOPE (manual run). Output: "scope=..." and "args=..." lines, written to $GITHUB_OUTPUT when set
# (GitHub Actions) and always printed, so the decision is visible in the job log. Run it locally to try it:
#   EVENT=push BEFORE=<sha> sh .github/scripts/select_tests.sh
set -eu

BENCH_PATHS='^(env/|docker-compose\.yml$)'

changed_since() {   # $1 = commit to compare HEAD with; prints the changed files
  git diff --name-only "$1" HEAD
}

base_commit() {     # commit to compare with: the PR base, the previous push, or the merge base with main
  if [ "$EVENT" = "pull_request" ] && [ -n "${BASE:-}" ]; then
    echo "$BASE"; return
  fi
  if [ -n "${BEFORE:-}" ] && ! echo "$BEFORE" | grep -qE '^0+$' && git cat-file -e "$BEFORE^{commit}" 2>/dev/null; then
    echo "$BEFORE"; return
  fi
  # first push of a new branch (BEFORE is 000…0) or unknown commit: compare with main
  git merge-base HEAD origin/main 2>/dev/null || git rev-parse HEAD~1
}

case "${EVENT:-push}" in
  schedule)
    scope=full; reason="nightly run" ;;
  workflow_dispatch)
    scope="${SCOPE:-full}"; reason="manual run, scope chosen: $scope" ;;
  *)
    base=$(base_commit)
    files=$(changed_since "$base")
    echo "Changed files since $base:"
    echo "$files" | sed 's/^/  /'
    if echo "$files" | grep -qE "$BENCH_PATHS"; then
      scope=full; reason="the bench changed (env/ or docker-compose.yml)"
    else
      scope=regression; reason="no change in the bench"
    fi ;;
esac

if [ "$scope" = "full" ]; then args=""; else args="--include regression"; fi
echo "Selected: $scope ($reason)"
echo "scope=$scope"
echo "args=$args"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "scope=$scope" >> "$GITHUB_OUTPUT"
  echo "args=$args" >> "$GITHUB_OUTPUT"
fi
