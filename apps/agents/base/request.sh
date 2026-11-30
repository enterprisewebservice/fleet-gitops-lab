#!/bin/bash
# One agent request: an OpenClaw agent in an OpenShell sandbox.
#
# OpenShell has no object you could write into git for "one sandbox, please". A sandbox is
# made by asking OpenShell's gateway, and the gateway then creates the Sandbox resource with
# its own generated settings. So the thing that travels through git is this request, and a
# Job on the cluster carries it out with OpenShell's command line tool.
#
# Safe to run again: an existing sandbox is kept, the rule and the settings are applied again.
# The last step asks the agent one question. The request only succeeds when it answers.
set -euo pipefail
: "${AGENT_NAME:?AGENT_NAME is not set}"

VERSION=v0.1.7
FILE=openshell-x86_64-unknown-linux-musl.tar.gz
SHA256=5c1adfcae797eac9b2e8b9280c66c1f75e4e84d9e31ce6938c5b994314ef6098
GW=cluster
IMAGE=${AGENT_IMAGE}
strip() { sed -E 's/\x1b\[[0-9;]*m//g'; }

echo "== 1. OpenShell command line tool $VERSION =="
mkdir -p /work/bin /work/dl "$XDG_CONFIG_HOME/openshell/gateways/$GW/mtls"
cd /work/dl
curl -fsSLO "https://github.com/NVIDIA/OpenShell/releases/download/$VERSION/$FILE"
echo "$SHA256  $FILE" | sha256sum -c -
tar -xzf "$FILE" -C /work/dl
install -m 0755 "$(find /work/dl -type f -name openshell | head -1)" /work/bin/openshell
bundle() { install -m 0600 /mtls/ca.crt /mtls/tls.crt /mtls/tls.key "$XDG_CONFIG_HOME/openshell/gateways/$GW/mtls/"; }
bundle
openshell gateway add "$GATEWAY_URL" --local --name "$GW" </dev/null | strip || true
bundle
openshell status </dev/null | strip | grep -E 'Status|Authentication|Version'

phase() { openshell sandbox get "$1" </dev/null 2>/dev/null | strip | awk '/^ *Phase:/ {print $2; exit}'; }
wait_ready() {
  for _ in $(seq 1 80); do
    [ "$(phase "$1")" = "Ready" ] && return 0
    sleep 3
  done
  echo "Sandbox $1 did not become Ready. Phase: $(phase "$1")"; return 1
}

echo "== 2. sandbox $AGENT_NAME =="
if [ -n "$(phase "$AGENT_NAME")" ]; then
  echo "exists already (phase $(phase "$AGENT_NAME")), kept"
else
  openshell sandbox create --name "$AGENT_NAME" --detach --no-tty --cpu 1 --memory 2Gi \
    --restart-policy always --from "$IMAGE" --policy /request/openclaw-policy.yaml \
    -- openclaw gateway --bind loopback --auth none --port 18789 --allow-unconfigured </dev/null | strip | tail -2
fi
wait_ready "$AGENT_NAME"

echo "== 3. the one network rule: node may reach the model =="
openshell policy update "$AGENT_NAME" --add-endpoint "${MODEL_HOST}:${MODEL_PORT}" \
  --binary /usr/local/bin/node --rule-name model_endpoint --wait </dev/null | strip | tail -2

echo "== 4. the agent's model settings =="
openshell sandbox exec "$AGENT_NAME" -- openclaw config patch --stdin <<JSON | strip | tail -2
{
  "gateway": { "mode": "local", "bind": "loopback", "port": 18789, "auth": { "mode": "none" } },
  "agents": { "defaults": { "model": "vllm/${MODEL_ID}", "sandbox": { "mode": "off" } } },
  "models": {
    "mode": "replace",
    "providers": {
      "vllm": {
        "baseUrl": "http://${MODEL_HOST}:${MODEL_PORT}/v1",
        "api": "openai-completions",
        "apiKey": "not-needed",
        "models": [
          { "id": "${MODEL_ID}", "name": "${MODEL_ID}", "reasoning": false, "input": ["text"], "contextWindow": ${MODEL_CONTEXT}, "maxTokens": 4096 }
        ]
      }
    }
  },
  "tools": { "deny": ["group:web", "browser"] }
}
JSON
# OpenClaw's gateway leaves when its own settings change; the restart policy starts it again.
sleep 12
wait_ready "$AGENT_NAME"

echo "== 5. proof: the agent answers =="
ANSWER=""
for try in 1 2 3; do
  ANSWER=$(openshell sandbox exec "$AGENT_NAME" -- openclaw agent --session-id request-check --timeout 180 \
    --message "Reply with exactly AGENT_OK and nothing else." </dev/null 2>&1 | strip | tail -3 || true)
  echo "$ANSWER" | grep -q AGENT_OK && break
  echo "no answer yet (try $try): $(echo "$ANSWER" | tail -1 | cut -c1-160)"
  sleep 15
  wait_ready "$AGENT_NAME"
done
echo "$ANSWER" | grep -q AGENT_OK || { echo "The agent $AGENT_NAME did not answer. Request failed."; exit 1; }
echo "agent $AGENT_NAME answered: AGENT_OK"
openshell sandbox list </dev/null | strip
