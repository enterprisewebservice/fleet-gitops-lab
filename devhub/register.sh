#!/bin/bash
# The Developer Hub template of this lab: register it on the hub cluster, look at it,
# make Developer Hub read it again, remove it.
#
#   ./devhub/register.sh            register the template (safe to run again)
#   ./devhub/register.sh status     what Developer Hub has
#   ./devhub/register.sh refresh    read the template again now, after a push
#   ./devhub/register.sh undo       remove the template from Developer Hub
#
# Nothing in Developer Hub restarts. The template is a catalog location: a pointer to
# devhub/openshell-agent/template.yaml on the main branch. A change to the template is a
# git push, and Developer Hub reads it on its own schedule or at once with "refresh".
#
# The calls use the service token that Developer Hub's automation on this cluster already
# uses (Secret agent-office-rhdh-token in rhdh-test). It is read when the script runs, handed
# to curl on standard input, and never printed or stored.
set -euo pipefail

HUB_DOMAIN=apps.salamander.aimlworkbench.com
DEVHUB="https://v1-developer-hub-rhdh-test.${HUB_DOMAIN}"
TARGET=https://github.com/enterprisewebservice/fleet-gitops-lab/blob/main/devhub/openshell-agent/template.yaml
REF=template:default/openshell-agent

domain=$(oc get ingresses.config/cluster -o jsonpath='{.spec.domain}')
[ "$domain" = "$HUB_DOMAIN" ] || { echo "oc points at $domain, not at the hub cluster. Stopped."; exit 1; }

# call METHOD PATH [JSON]  ->  the answer, then its HTTP code on a last line of its own
call() {
  local token
  token=$(oc get secret agent-office-rhdh-token -n rhdh-test -o jsonpath='{.data.token}' | base64 -d)
  if [ -n "${3:-}" ]; then
    printf 'header = "Authorization: Bearer %s"\n' "$token" \
      | curl -sS -K - -X "$1" -H 'Content-Type: application/json' -d "$3" -w '\n%{http_code}\n' "${DEVHUB}$2"
  else
    printf 'header = "Authorization: Bearer %s"\n' "$token" \
      | curl -sS -K - -X "$1" -w '\n%{http_code}\n' "${DEVHUB}$2"
  fi
}
code() { tail -1; }
body() { sed '$d'; }

location_id() {
  call GET /api/catalog/locations | body | TARGET="$TARGET" python3 -c '
import json, os, sys
for row in json.load(sys.stdin):
    loc = row.get("data", row)
    if loc.get("target") == os.environ["TARGET"]:
        print(loc["id"])
'
}

case "${1:-apply}" in
  apply)
    answer=$(call POST /api/catalog/locations "{\"type\":\"url\",\"target\":\"$TARGET\"}")
    case "$(echo "$answer" | code)" in
      201) echo "registered: $REF" ;;
      409) echo "already registered: $REF" ;;
      *)   echo "Developer Hub answered $(echo "$answer" | code):"; echo "$answer" | body | cut -c1-400; exit 1 ;;
    esac
    ;;
  status)
    echo "location id: $(location_id)"
    call GET "/api/catalog/entities/by-name/template/default/openshell-agent" | body | python3 -c '
import json, sys
e = json.load(sys.stdin)
if "metadata" not in e:
    print("template: not in the catalog"); sys.exit(0)
print("template:   ", e["metadata"]["title"])
print("type:       ", e["spec"]["type"])
print("read from:  ", e["metadata"]["annotations"].get("backstage.io/managed-by-location"))
print("form fields:", ", ".join(k for p in e["spec"]["parameters"] for k in p.get("properties", {})))
print("steps:      ", ", ".join(s["action"] for s in e["spec"]["steps"]))
'
    ;;
  refresh)
    answer=$(call POST /api/catalog/refresh "{\"entityRef\":\"$REF\"}")
    echo "refresh asked, Developer Hub answered $(echo "$answer" | code)"
    ;;
  undo)
    id=$(location_id)
    [ -n "$id" ] || { echo "not registered, nothing to remove"; exit 0; }
    answer=$(call DELETE "/api/catalog/locations/$id")
    echo "removed location $id, Developer Hub answered $(echo "$answer" | code)"
    ;;
  *)
    echo "usage: $0 [apply|status|refresh|undo]"; exit 2 ;;
esac
