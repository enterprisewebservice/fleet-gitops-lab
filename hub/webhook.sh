#!/bin/bash
# GitHub tells the hub's OpenShift GitOps about every push to this repository, so the hub
# does not wait for its next scheduled look at git.
#
#   ./hub/webhook.sh            create the webhook, or point an existing one at the hub again
#   ./hub/webhook.sh status     its settings, its last deliveries, and the cluster's half
#   ./hub/webhook.sh ping       ask GitHub for one test call and show how the hub answered
#   ./hub/webhook.sh undo       remove the webhook from GitHub
#   ./hub/webhook.sh forget     also remove the shared secret from the cluster
#
# Two halves:
#   GitHub      repository settings, Webhooks: on every push, call
#               https://<the hub's OpenShift GitOps>/api/webhook with a description of the push.
#   The hub     the key webhook.github.secret in the Secret argocd-secret. GitHub signs every
#               call with this shared secret and OpenShift GitOps refuses calls whose
#               signature does not fit.
#
# An Argo CD instance has ONE such secret for all GitHub repositories. So this script never
# replaces a secret that is already on the cluster: it reuses it, and a second repository
# can get its webhook the same way (REPO=owner/name ./hub/webhook.sh).
#
# The secret is made on this machine, handed to oc and gh on standard input, and never
# printed or written to a file. It is not in git.
set -euo pipefail

REPO=${REPO:-enterprisewebservice/fleet-gitops-lab}
HUB_DOMAIN=apps.salamander.aimlworkbench.com
SERVER="https://openshift-gitops-server-openshift-gitops.${HUB_DOMAIN}"
URL="${SERVER}/api/webhook"
NS=openshift-gitops
KEY=webhook.github.secret

domain=$(oc get ingresses.config/cluster -o jsonpath='{.spec.domain}')
[ "$domain" = "$HUB_DOMAIN" ] || { echo "oc points at $domain, not at the hub cluster. Stopped."; exit 1; }

hook_id() { gh api "repos/$REPO/hooks" -q ".[] | select(.config.url == \"$URL\") | .id" | head -1; }
cluster_secret() { oc get secret argocd-secret -n "$NS" -o jsonpath='{.data.webhook\.github\.secret}' | base64 -d; }
deliveries() {
  gh api "repos/$REPO/hooks/$1/deliveries?per_page=${2:-5}" \
    -q '.[] | "  \(.delivered_at)  \(.event)  answer \(.status_code)  \(.duration) s"'
}

case "${1:-apply}" in
  apply)
    secret=$(cluster_secret)
    if [ -n "$secret" ]; then
      echo "hub: a shared secret is already there, reused"
    else
      secret=$(openssl rand -hex 32)
      printf '{"stringData":{"%s":"%s"}}' "$KEY" "$secret" \
        | oc patch secret argocd-secret -n "$NS" --type merge --patch-file /dev/stdin >/dev/null
      echo "hub: shared secret stored in argocd-secret, key $KEY"
      # The OpenShift GitOps server reloads itself when this key changes: its page and API
      # are away for a few seconds, no pod restarts. Wait for the reload, then for an answer.
      for _ in $(seq 1 20); do
        oc logs deployment/openshift-gitops-server -n "$NS" --since=60s 2>/dev/null | grep -q 'secret modified' && break
      done
      curl -sS -o /dev/null --retry 15 --retry-delay 2 --retry-all-errors "${SERVER}/api/version"
      echo "hub: OpenShift GitOps server has reloaded and answers"
    fi
    id=$(hook_id)
    body=$(printf '{"name":"web","active":true,"events":["push"],"config":{"url":"%s","content_type":"json","insecure_ssl":"0","secret":"%s"}}' "$URL" "$secret")
    if [ -z "$id" ]; then
      id=$(printf '%s' "$body" | gh api -X POST "repos/$REPO/hooks" --input - -q .id)
      echo "GitHub: webhook $id created on $REPO, for pushes, to $URL"
    else
      printf '%s' "$body" | gh api -X PATCH "repos/$REPO/hooks/$id" --input - -q .id >/dev/null
      echo "GitHub: webhook $id on $REPO updated"
    fi
    unset secret body
    # GitHub sends one test call (ping) when a webhook is created.
    for _ in 1 2 3 4 5 6 7 8 9 10; do [ -n "$(deliveries "$id" 1)" ] && break; done
    echo "first deliveries:"; deliveries "$id" 3
    ;;
  status)
    id=$(hook_id)
    if [ -z "$id" ]; then echo "GitHub: no webhook to $URL on $REPO"; else
      gh api "repos/$REPO/hooks/$id" -q '"GitHub: webhook \(.id)  active=\(.active)  events=\(.events | join(","))\n  url=\(.config.url)\n  content type=\(.config.content_type)  certificate check=\(if .config.insecure_ssl == "0" then "on" else "OFF" end)  signed=\(if .config.secret then "yes" else "NO" end)"'
      echo "last deliveries:"; deliveries "$id" 6
    fi
    [ -n "$(cluster_secret)" ] && echo "hub: shared secret present in argocd-secret" || echo "hub: no shared secret, calls are not checked"
    ;;
  ping)
    id=$(hook_id)
    [ -n "$id" ] || { echo "GitHub: no webhook to $URL on $REPO"; exit 1; }
    gh api -X POST "repos/$REPO/hooks/$id/pings" >/dev/null && echo "GitHub: test call asked for"
    for _ in 1 2 3 4 5 6; do deliveries "$id" 1 | grep -q ping && break; done
    echo "last deliveries:"; deliveries "$id" 3
    ;;
  undo)
    id=$(hook_id)
    [ -n "$id" ] || { echo "GitHub: no webhook to remove"; exit 0; }
    gh api -X DELETE "repos/$REPO/hooks/$id" && echo "GitHub: webhook $id removed from $REPO"
    echo "The shared secret stays on the hub for other repositories. Remove it with: $0 forget"
    ;;
  forget)
    if [ -n "$(cluster_secret)" ]; then
      oc patch secret argocd-secret -n "$NS" --type json \
        -p '[{"op":"remove","path":"/data/webhook.github.secret"}]' >/dev/null
      echo "hub: shared secret removed. OpenShift GitOps takes unsigned calls again, as before."
    else
      echo "hub: no shared secret to remove"
    fi
    ;;
  *)
    echo "usage: $0 [apply|status|ping|undo|forget]"; exit 2 ;;
esac
