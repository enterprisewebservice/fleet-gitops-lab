#!/bin/bash
# The pull requests that are merged live in a demo, and the way back after a rehearsal.
#
#   pull-requests/prepare.sh greeting         open the pull request that changes the greeting on the second cluster
#   pull-requests/prepare.sh greeting-reset   put the first greeting back on main
#   pull-requests/prepare.sh rules            open the pull request that adds the shop's network rules
#   pull-requests/prepare.sh rules-reset      take the rules off main again
#   pull-requests/prepare.sh status           the open pull requests, and what main holds now
#
# Needs git, python3 and the GitHub CLI (gh), signed in with an account that may push here.
# This repository is public. Never put a customer's name into a branch, a title or a text.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO=enterprisewebservice/fleet-gitops-lab
GREETING_FILE=apps/hello/overlays/ocp1/kustomization.yaml
OLD="Delivered by the central OpenShift GitOps on salamander and synced here by this cluster's own small OpenShift GitOps."
NEW="This greeting was changed by a pull request. Nobody logged in to this cluster."
RULES_SRC=pull-requests/rules/network-policies.yaml
RULES_DST=apps/shop/base/network-policies.yaml
KUST=apps/shop/base/kustomization.yaml
RULES_LINE="  - network-policies.yaml"

die() { echo "$*" >&2; exit 1; }

# Start from a clean, current main.
clean_main() {
  [ -z "$(git status --porcelain)" ] || die "The working tree has changes. Commit or drop them first."
  git checkout -q main
  git pull -q --ff-only origin main
}

# Replace exactly one occurrence of a text in a file.
swap() {
  python3 - "$1" "$2" "$3" <<'PY'
import pathlib, sys
path, old, new = sys.argv[1:4]
text = pathlib.Path(path).read_text()
if text.count(old) != 1:
    sys.exit(f"{path}: expected the text once, found it {text.count(old)} times")
pathlib.Path(path).write_text(text.replace(old, new))
PY
}

commit() {
  if [ -n "${COMMIT_TRAILER:-}" ]; then git commit -q -m "$1" -m "$COMMIT_TRAILER"; else git commit -q -m "$1"; fi
}

# Push the branch and open its pull request, unless one is open already.
open_pr() {
  branch=$1; title=$2; body=$3
  git push -q -f origin "$branch"
  if [ -n "$(gh pr list --repo "$REPO" --head "$branch" --state open --json number --jq '.[].number')" ]; then
    echo "The pull request for $branch is open already. Its branch now holds the new commit."
  else
    gh pr create --repo "$REPO" --base main --head "$branch" --title "$title" --body-file "$body"
  fi
  git checkout -q main
}

case "${1:-}" in
  greeting)
    clean_main
    grep -qF "$OLD" "$GREETING_FILE" || die "main does not hold the first greeting. Run: pull-requests/prepare.sh greeting-reset"
    git checkout -q -B greeting
    swap "$GREETING_FILE" "$OLD" "$NEW"
    git add "$GREETING_FILE"
    commit "Change the greeting on the second cluster"
    open_pr greeting "Change the greeting on the second cluster" pull-requests/greeting.md
    ;;
  greeting-reset)
    clean_main
    if grep -qF "$NEW" "$GREETING_FILE"; then
      swap "$GREETING_FILE" "$NEW" "$OLD"
      git add "$GREETING_FILE"
      commit "Put the first greeting back"
      git push -q origin main
      echo "main holds the first greeting again."
    else
      echo "main holds the first greeting already. Nothing to do."
    fi
    ;;
  rules)
    clean_main
    [ -f "$RULES_SRC" ] || die "$RULES_SRC is missing."
    [ ! -f "$RULES_DST" ] || die "main holds the rules already. Run: pull-requests/prepare.sh rules-reset"
    git checkout -q -B shop-rules
    cp "$RULES_SRC" "$RULES_DST"
    swap "$KUST" "  - route.yaml" "  - route.yaml
$RULES_LINE"
    git add "$RULES_DST" "$KUST"
    commit "Close the shop: network rules generated from its manifests"
    open_pr shop-rules "Close the shop: network rules generated from its manifests" pull-requests/rules.md
    ;;
  rules-reset)
    clean_main
    if [ -f "$RULES_DST" ]; then
      git rm -q "$RULES_DST"
      swap "$KUST" "  - route.yaml
$RULES_LINE" "  - route.yaml"
      git add "$KUST"
      commit "Take the shop's network rules off again"
      git push -q origin main
      echo "main holds no network rules for the shop."
    else
      echo "main holds no network rules for the shop already. Nothing to do."
    fi
    ;;
  status)
    git fetch -q origin main
    echo "Open pull requests:"
    gh pr list --repo "$REPO" --state open
    if git show origin/main:"$GREETING_FILE" | grep -qF "$NEW"; then echo "Greeting on main: the changed one"; else echo "Greeting on main: the first one"; fi
    if git cat-file -e origin/main:"$RULES_DST" 2>/dev/null; then echo "Shop rules on main: yes"; else echo "Shop rules on main: no"; fi
    ;;
  *)
    sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
