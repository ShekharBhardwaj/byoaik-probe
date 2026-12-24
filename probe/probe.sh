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
INSTALL="$(recipe install)"; RUN="$(recipe run)"; VERSION_CMD="$(recipe version)"; KEY_ENV="$(recipe key_env)"; KEY_SHAPE="$(recipe key_shape)"; EXTRA_ENV="$(recipe env)"; SCRIPT="$(recipe script)"; LIMIT="$(recipe timeout)"; LIMIT="${LIMIT:-150}"; DOCKER="$(recipe docker)"; BROWSER="$(recipe browser)"; PAGE="$(recipe page)"; PAGE_IN="$(recipe page_in)"
# With PROBE_OFF_SWITCH=1 the run is repeated with the project's own setting for
# turning usage data off (the recipe's off_switch), to see whether it does.
OFF_ENV=""; OFF_BEFORE=""
if [ "${PROBE_OFF_SWITCH:-}" = "1" ]; then
  OFF="$(recipe off_switch)"; [ -n "$OFF" ] || { echo "no off_switch in the recipe for $SLUG"; exit 2; }
  OFF_ENV="$(node -e "const o=JSON.parse(process.argv[1]);for(const [k,v] of Object.entries(o.env||{}))console.log(k+'='+v)" "$OFF")"
  OFF_BEFORE="$(node -e "process.stdout.write(JSON.parse(process.argv[1]).before||'')" "$OFF")"
fi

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
if [ "$DOCKER" = "true" ]; then
  # A Docker recipe pulls its images as the runner; the containers are what is watched.
  mkdir -p "$HOME/work" && (cd "$HOME/work" && bash -c "$INSTALL")
  # A recipe with browser steps also gets the browser image, built now while the network is open.
  [ -z "$BROWSER$PAGE" ] || docker build -q -t byoaik-probe-browser "$HERE/browser" > /dev/null
  VERSION="$(cd "$HOME/work" && { bash -c "$VERSION_CMD"; } 2>&1 | head -1 || true)"
else
as_probe bash -c "mkdir -p ~/work ~/.npm-global && cd ~/work && $INSTALL"
VERSION="$(as_probe bash -c "cd ~/work && { $VERSION_CMD; } 2>&1 | head -1" || true)"
fi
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
# The name servers this machine uses, where they are not on the machine itself.
# On some runners they are the platform's, and refusing those stopped every
# lookup a container made. A lookup is not a connection to anyone, so it passes.
NAME_SERVERS="$(awk '$1 == "nameserver" && $2 ~ /^[0-9.]+$/ && $2 !~ /^127\./ {print $2}' /etc/resolv.conf /run/systemd/resolve/resolv.conf 2>/dev/null | sort -u || true)"
echo "name servers outside this machine: $(echo ${NAME_SERVERS:-none})"
if [ "$DOCKER" = "true" ]; then
  # Containers on this network are watched the way the probe user is: ports 80
  # and 443 go into the proxy, and anything else leaving the network is refused
  # and logged. Containers on the network can still reach each other.
  docker network create -o com.docker.network.bridge.name=brprobe probe-net > /dev/null
  sudo iptables -t nat -I PREROUTING -i brprobe -p tcp -m multiport --dports 80,443 -j REDIRECT --to-ports 8080
  sudo iptables -I DOCKER-USER -i brprobe ! -o brprobe -j REJECT
  sudo iptables -I DOCKER-USER -i brprobe ! -o brprobe -j LOG --log-prefix "PROBE-REFUSED "
  for ns in $NAME_SERVERS; do for p in udp tcp; do sudo iptables -I DOCKER-USER -i brprobe -d "$ns" -p "$p" --dport 53 -j ACCEPT; done; done
  sleep 2
  docker run --rm --network probe-net -v "$CA:/probe-ca.crt:ro" curlimages/curl:latest -sS -o /dev/null -m 20 --retry 4 --retry-all-errors --retry-delay 3 --cacert /probe-ca.crt https://example.com/ || { echo "interception self-test failed"; cat mitm.log; sudo iptables -t nat -L PREROUTING -nv; sudo iptables -L DOCKER-USER -nv; exit 1; }
  grep -q '"host": "example.com"' "$PROBE_LOG" || { echo "self-test request was not seen by the proxy"; cat mitm.log; exit 1; }
  : > "$PROBE_LOG"
  sudo dmesg -C || true
else
sudo iptables -t nat -A OUTPUT -p tcp -m owner --uid-owner "$PUID" -m multiport --dports 80,443 -j REDIRECT --to-ports 8080
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -o lo -j ACCEPT
# Redirected connections are addressed to this machine but may still be
# counted against the outside interface, so allow them by destination too.
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -d 127.0.0.0/8 -j ACCEPT
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -p tcp --dport 8080 -m addrtype --dst-type LOCAL -j ACCEPT
for ns in $NAME_SERVERS; do for p in udp tcp; do sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -d "$ns" -p "$p" --dport 53 -j ACCEPT; done; done
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -j LOG --log-prefix "PROBE-REFUSED "
sudo iptables -A OUTPUT -m owner --uid-owner "$PUID" -j REJECT
sudo ip6tables -A OUTPUT -m owner --uid-owner "$PUID" ! -o lo -j REJECT || true
sleep 2
# The interception has to be working before a quiet run can mean anything.
as_probe curl -sS -o /dev/null -m 20 --cacert "$CA" https://example.com/ || { echo "interception self-test failed"; cat mitm.log; ss -ltnp | grep 8080 || echo "nothing listening on 8080"; sudo iptables -t nat -L OUTPUT -nv; sudo iptables -L OUTPUT -nv; sudo dmesg | grep PROBE-REFUSED | tail -3; exit 1; }
grep -q '"host": "example.com"' "$PROBE_LOG" || { echo "self-test request was not seen by the proxy"; cat mitm.log; exit 1; }
: > "$PROBE_LOG"
sudo dmesg -C || true
fi
echo "::endgroup::"

echo "::group::Run"
# A recipe too long for one line keeps its steps in a script in this repository.
[ -z "$BROWSER" ] || cp "$HERE/../$BROWSER" "$HOME/work/$(basename "$BROWSER")"
if [ -n "$SCRIPT" ] && [ "$DOCKER" = "true" ]; then cp "$HERE/../$SCRIPT" "$HOME/work/$(basename "$SCRIPT")"
elif [ -n "$SCRIPT" ]; then sudo install -o probe -m 0644 "$HERE/../$SCRIPT" "/home/probe/work/$(basename "$SCRIPT")"; fi
ENV_ARGS=("$KEY_ENV=$KEY" "SSL_CERT_FILE=$CA" "REQUESTS_CA_BUNDLE=$CA" "CURL_CA_BUNDLE=$CA" "NODE_EXTRA_CA_CERTS=$CA" "TERM=dumb")
if [ -n "$EXTRA_ENV" ]; then while IFS= read -r kv; do ENV_ARGS+=("$kv"); done < <(node -e "for(const [k,v] of Object.entries(JSON.parse(process.argv[1])))console.log(k+'='+v)" "$EXTRA_ENV"); fi
OFF_ARGS=(); if [ -n "$OFF_ENV" ]; then while IFS= read -r kv; do OFF_ARGS+=("$kv"); ENV_ARGS+=("$kv"); done <<< "$OFF_ENV"; echo "off switch: $OFF_ENV"; fi
[ -z "$OFF_BEFORE" ] || echo "off switch: $OFF_BEFORE"
set +e
if [ "$DOCKER" = "true" ]; then
  (cd "$HOME/work" && env "$KEY_ENV=$KEY" "${OFF_ARGS[@]}" PROBE_NET=probe-net PROBE_CA="$CA" PROBE_BROWSER=byoaik-probe-browser timeout "$LIMIT" bash -c "$RUN") < /dev/null > run.log 2>&1
  RUN_EXIT=$?
  # The app's own page, opened once in a browser without typing a key.
  [ -z "$PAGE" ] || timeout 120 docker run --rm --network "${PAGE_IN:-probe-net}" -e APP="${PAGE%/}" -e PROBE_KEY="$KEY" -v "$HERE/browser/page.mjs:/probe/steps.mjs:ro" byoaik-probe-browser node steps.mjs >> run.log 2>&1
  (exit $RUN_EXIT)
else
sudo -u probe -H env -i HOME=/home/probe USER=probe LOGNAME=probe LANG=C.UTF-8 PATH="$PROBE_PATH" "${ENV_ARGS[@]}" bash -c "cd ~/work && ${OFF_BEFORE:+$OFF_BEFORE && }timeout $LIMIT $RUN" < /dev/null > run.log 2>&1
fi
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
