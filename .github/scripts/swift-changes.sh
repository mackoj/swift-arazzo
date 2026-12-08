#!/usr/bin/env bash
# Prints `swift=true` or `swift=false` (append it to $GITHUB_OUTPUT): whether the CI and Soundness Swift jobs run.
# They skip a draft pull request, and a pull request or push to main that only changes prose, the site's other files
# or the licence. The tests read README.md and the architecture rules read site/index.html, and
# docs/architecture-rules.md is generated and checked, so those count as Swift. Reads EVENT, DRAFT, BASE and BEFORE
# from the environment and needs a checkout with full history.
set -euo pipefail

changed="${RUNNER_TEMP:-/tmp}/changed-files"
case "${EVENT:-}" in
  pull_request) range="${BASE:-}" ;;
  push) range="${BEFORE:-}" ;;
  *) range="" ;;
esac

if [ "${DRAFT:-}" = true ]; then
  swift=false
elif [ -z "$range" ] || ! git cat-file -e "$range^{commit}" 2>/dev/null; then
  # A manual run, a new branch or a force push: nothing reliable to diff against.
  swift=true
elif ! git diff --name-only "$range" HEAD >"$changed"; then
  swift=true
elif grep -qvE '(\.md$|^site/|^LICENSE$|^\.github/ISSUE_TEMPLATE/)' "$changed" \
  || grep -qxE '(README\.md|site/index\.html|docs/architecture-rules\.md)' "$changed"; then
  swift=true
else
  swift=false
fi
echo "swift=$swift"
