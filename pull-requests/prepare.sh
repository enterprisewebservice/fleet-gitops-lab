#!/bin/bash
# The pull requests that are merged live in a demo, and the way back after a rehearsal.
#
#   pull-requests/prepare.sh greeting         open the pull request that changes the greeting on the hub
#   pull-requests/prepare.sh greeting-reset   put the first greeting back on main
#   pull-requests/prepare.sh rules            open the pull request that adds the shop's network rules
#   pull-requests/prepare.sh rules-reset      take the rules off main again
#   pull-requests/prepare.sh fix              open the pull request that raises the catalog's library to the fixed version
#   pull-requests/prepare.sh fix-reset        put the older library back on main (the factory then rebuilds, about 4 minutes)
#   pull-requests/prepare.sh status           the open pull requests, and what main holds now
#
# Needs git, python3 and the GitHub CLI (gh), signed in with an account that may push here.
# This repository is public. Never put a customer's name into a branch, a title or a text.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO=enterprisewebservice/fleet-gitops-lab
GREETING_FILE=apps/hello/overlays/local-cluster/kustomization.yaml
OLD="Delivered and synced by the central OpenShift GitOps on this cluster."
NEW="This greeting was changed by a pull request. Nobody logged in to the cluster."
RULES_SRC=pull-requests/rules/network-policies.yaml
RULES_DST=apps/shop/base/network-policies.yaml
KUST=apps/shop/base/kustomization.yaml
RULES_LINE="  - network-policies.yaml"
FIX_FILE=factory/catalog/requirements.txt
OLD_LIB="Jinja2==3.1.2"
NEW_LIB="Jinja2==3.1.6"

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
    commit "Change the greeting on the hub"
    open_pr greeting "Change the greeting on the hub" pull-requests/greeting.md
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
    commit "Close the shop: network rules drafted from its manifests"
    open_pr shop-rules "Close the shop: network rules drafted from its manifests" pull-requests/rules.md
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
  fix)
    clean_main
    grep -qxF "$OLD_LIB" "$FIX_FILE" || die "main does not hold the older library. Run: pull-requests/prepare.sh fix-reset"
    git checkout -q -B fix-library
    swap "$FIX_FILE" "$OLD_LIB" "$NEW_LIB"
    git add "$FIX_FILE"
    commit "Raise Jinja2 to 3.1.6, the fixed version"
    open_pr fix-library "Raise Jinja2 to 3.1.6, the fixed version" pull-requests/fix.md
    ;;
  fix-reset)
    clean_main
    if grep -qxF "$NEW_LIB" "$FIX_FILE"; then
      swap "$FIX_FILE" "$NEW_LIB" "$OLD_LIB"
      git add "$FIX_FILE"
      commit "Put the older Jinja2 back"
      git push -q origin main
      echo "main holds the older library again. The factory rebuilds now. Wait until the catalog page names 3.1.2 before you open the next pull request."
    else
      echo "main holds the older library already. Nothing to do."
    fi
    ;;
  status)
    git fetch -q origin main
    echo "Open pull requests:"
    gh pr list --repo "$REPO" --state open
    if git show origin/main:"$GREETING_FILE" | grep -qF "$NEW"; then echo "Greeting on main: the changed one"; else echo "Greeting on main: the first one"; fi
    if git cat-file -e origin/main:"$RULES_DST" 2>/dev/null; then echo "Shop rules on main: yes"; else echo "Shop rules on main: no"; fi
    echo "Catalog library on main: $(git show origin/main:"$FIX_FILE" | head -1)"
    ;;
  *)
    sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
