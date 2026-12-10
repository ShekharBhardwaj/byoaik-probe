#!/usr/bin/env bash
# Runs one recipe from recipes.json on a throwaway Linux machine (a
# GitHub Actions runner) and writes runtime-out/<slug>.json.
#
#   1. The tool is installed by an unprivileged user, `probe`, with the network
#      open. Nothing is recorded yet.
#   2. Every connection `probe` then makes to port 80 or 443 is redirected into
#      mitmproxy, whatever proxy settings the tool honours. Anything else it
#      tries (another port, UDP, IPv6) is refused and logged.
#   3. The tool is run once with a made-up key. The addon notes each host
#      contacted and which of them the key was sent to.
#
# The key is random and works nowhere, so the provider answers 401. That is
# enough: what is being observed is where the key goes, not what comes back.
set -euo pipefail
SLUG="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$PWD/runtime-out"; mkdir -p "$OUT"
recipe() { node -e "const r=require('$HERE/../recipes.json').recipes.find(r=>r.slug===process.argv[1]);if(!r)process.exit(2);const v=r[process.argv[2]];process.stdout.write(v===undefined?'':typeof v==='string'?v:JSON.stringify(v))" "$SLUG" "$1"; }
INSTALL="$(recipe install)"; RUN="$(recipe run)"; VERSION_CMD="$(recipe version)"; KEY_ENV="$(recipe key_env)"; KEY_SHAPE="$(recipe key_shape)"; EXTRA_ENV="$(recipe env)"; SCRIPT="$(recipe script)"; LIMIT="$(recipe timeout)"; LIMIT="${LIMIT:-150}"

rand() { head -c 64 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c "$1"; }
case "$KEY_SHAPE" in
  anthropic) KEY="sk-ant-api03-$(rand 93)AA" ;;
  google) KEY="AIzaSy$(rand 33)" ;;
  *) KEY="sk-proj-$(rand 48)" ;;
esac

sudo useradd -m -s /bin/bash probe
# node and pipx live in the runner's tool cache, which is not on a new user's PATH.
TOOLS="$(dirname "$(command -v node)"):$(dirname "$(command -v pipx)"):$(dirname "$(command -v python3)")"
PROBE_PATH="$TOOLS:/home/probe/.local/bin:/home/probe/.npm-global/bin:/home/probe/venv/bin:/home/probe/go/bin:/home/probe/.cargo/bin:/usr/local/bin:/usr/bin:/bin"
# A clean environment: nothing of the runner's (its config paths, its tokens) reaches the tool.
as_probe() { sudo -u probe -H env -i HOME=/home/probe USER=probe LOGNAME=probe LANG=C.UTF-8 PATH="$PROBE_PATH" NPM_CONFIG_PREFIX=/home/probe/.npm-global PIPX_HOME=/home/probe/.local/pipx PIPX_BIN_DIR=/home/probe/.local/bin "$@"; }

echo "::group::Install"
as_probe bash -c "mkdir -p ~/work ~/.npm-global && cd ~/work && $INSTALL"
VERSION="$(as_probe bash -c "cd ~/work && { $VERSION_CMD; } 2>&1 | head -1" || true)"
echo "version: $VERSION"
echo "::endgroup::"

echo "::group::Interception"
export PROBE_LOG="$PWD/flows.jsonl"; : > "$PROBE_LOG"
export PROBE_KEYS="{\"$KEY_ENV\":\"$KEY\"}"
mitmdump --mode transparent --listen-host 0.0.0.0 --listen-port 8080 --showhost -q -s "$HERE/addon.py" > mitm.log 2>&1 &
MITM=$!
for _ in $(seq 1 30); do [ -f "$HOME/.mitmproxy/mitmproxy-ca-cert.pem" ] && break; sleep 1; done
sudo cp "$HOME/.mitmproxy/mitmproxy-ca-cert.pem" /usr/local/share/ca-certificates/byoaik-probe.crt
sudo update-ca-certificates > /dev/null
CA=/etc/ssl/certs/ca-certificates.crt
PUID="$(id -u probe)"
sudo iptables -t nat -A OUTPUT -p tcp -m owner --uid-owner "$PUID" -m multiport --dports 80,443 -j REDIRECT --to-ports 8080
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -o lo -j ACCEPT
# Redirected connections are addressed to this machine but may still be
# counted against the outside interface, so allow them by destination too.
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -d 127.0.0.0/8 -j ACCEPT
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -p tcp --dport 8080 -m addrtype --dst-type LOCAL -j ACCEPT
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -j LOG --log-prefix "PROBE-REFUSED "
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -j REJECT
sudo ip6tables -A OUTPUT -m owner --uid-owner "$PUID" ! -o lo -j REJECT || true
sleep 2
# The interception has to be working before a quiet run can mean anything.
as_probe curl -sS -o /dev/null -m 20 --cacert "$CA" https://example.com/ || { echo "interception self-test failed"; cat mitm.log; ss -ltnp | grep 8080 || echo "nothing listening on 8080"; sudo iptables -t nat -L OUTPUT -nv; sudo iptables -L OUTPUT -nv; sudo dmesg | grep PROBE-REFUSED | tail -3; exit 1; }
grep -q '"host": "example.com"' "$PROBE_LOG" || { echo "self-test request was not seen by the proxy"; cat mitm.log; exit 1; }
: > "$PROBE_LOG"
sudo dmesg -C || true
echo "::endgroup::"

echo "::group::Run"
# A recipe too long for one line keeps its steps in a script in this repository.
if [ -n "$SCRIPT" ]; then sudo install -o probe -m 0644 "$HERE/../$SCRIPT" "/home/probe/work/$(basename "$SCRIPT")"; fi
ENV_ARGS=("$KEY_ENV=$KEY" "SSL_CERT_FILE=$CA" "REQUESTS_CA_BUNDLE=$CA" "CURL_CA_BUNDLE=$CA" "NODE_EXTRA_CA_CERTS=$CA" "TERM=dumb")
if [ -n "$EXTRA_ENV" ]; then while IFS= read -r kv; do ENV_ARGS+=("$kv"); done < <(node -e "for(const [k,v] of Object.entries(JSON.parse(process.argv[1])))console.log(k+'='+v)" "$EXTRA_ENV"); fi
set +e
sudo -u probe -H env -i HOME=/home/probe USER=probe LOGNAME=probe LANG=C.UTF-8 PATH="$PROBE_PATH" "${ENV_ARGS[@]}" bash -c "cd ~/work && timeout $LIMIT $RUN" < /dev/null > run.log 2>&1
EXIT=$?
set -e
sleep 3
# The tool's own output, with the key removed, for whoever reads the log.
sed "s/$KEY/<test key>/g" run.log | tail -40
echo "exit: $EXIT"
echo "::endgroup::"

kill "$MITM" 2>/dev/null || true
sudo dmesg | grep "PROBE-REFUSED" > refused.log || true
node "$HERE/summarize.mjs" "$SLUG" "$PROBE_LOG" refused.log "$EXIT" "$VERSION" > "$OUT/$SLUG.json"
cat "$OUT/$SLUG.json"
