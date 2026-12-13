#!/usr/bin/env bash
# dgm-mn.sh - run many DigiMoney masternodes on one Linux box.
#
# Each masternode is its own digimoneyd process with its own data folder,
# P2P port and RPC port. Collateral (exactly 2500 DGM per masternode) stays in
# your main ("cold") wallet; the instances here hold no coins.
#
#   ./dgm-mn.sh init <count> <public-ip> [--bootstrap <synced datadir>]
#   ./dgm-mn.sh genkeys          # generate a masternodeprivkey for each instance
#   ./dgm-mn.sh start | stop | restart
#   ./dgm-mn.sh status           # height, connections, masternode state per instance
#   ./dgm-mn.sh conf             # print masternode.conf lines for the cold wallet
#   ./dgm-mn.sh systemd          # write systemd units (run as root to install)
#
# Settings (environment variables):
#   DGM_BIN      path to digimoneyd           (default: digimoneyd in PATH)
#   DGM_ROOT     where instances live         (default: ~/dgm-mn)
#   DGM_BASEPORT first P2P port               (default: 33290)
#   DGM_PORTSTEP P2P port spacing             (default: 2; instance i uses BASEPORT+STEP*(i-1))
#   DGM_RPCOFFSET RPC port = P2P port + this  (default: 1)
#   DGM_ADDNODES space-separated peer IPs     (default: the known live nodes)
#
# Ports: instance 1 = 33290 (RPC 33291), instance 2 = 33292 (RPC 33293), ...
# Sequential example: DGM_BASEPORT=33291 DGM_PORTSTEP=1 DGM_RPCOFFSET=1000
#   gives P2P 33291, 33292, ... and RPC 34291, 34292, ...
# Forward every P2P port on your router/firewall to this box.
set -euo pipefail

DGM_BIN=${DGM_BIN:-digimoneyd}
DGM_ROOT=${DGM_ROOT:-$HOME/dgm-mn}
DGM_BASEPORT=${DGM_BASEPORT:-33290}
DGM_PORTSTEP=${DGM_PORTSTEP:-2}
DGM_RPCOFFSET=${DGM_RPCOFFSET:-1}
DGM_ADDNODES=${DGM_ADDNODES:-"mint.digimoney.online vault.digimoney.online treasury.digimoney.online ledger.digimoney.online"}

die() { echo "error: $*" >&2; exit 1; }
instances() { ls -d "$DGM_ROOT"/mn[0-9][0-9] 2>/dev/null | sort; }
name_of() { basename "$1"; }
num_of() { local n; n=$(name_of "$1"); echo $((10#${n#mn})); }
port_of() { echo $((DGM_BASEPORT + DGM_PORTSTEP * ($(num_of "$1") - 1))); }
cli() { "$DGM_BIN" -datadir="$1" "${@:2}"; }
conf_get() { grep -m1 "^$2=" "$1/digimoney.conf" | cut -d= -f2-; }

cmd_init() {
  local count=${1:-} ip=${2:-} bootstrap=""
  [[ "$count" =~ ^[0-9]+$ && "$count" -ge 1 && "$count" -le 99 ]] || die "usage: init <count 1-99> <public-ip> [--bootstrap <datadir>]"
  [[ -n "$ip" ]] || die "public IP required"
  if [[ "${3:-}" == "--bootstrap" ]]; then bootstrap=${4:-}; [[ -d "$bootstrap" ]] || die "bootstrap dir not found"; fi
  mkdir -p "$DGM_ROOT"
  for i in $(seq 1 "$count"); do
    local dir; dir=$(printf "%s/mn%02d" "$DGM_ROOT" "$i")
    local port=$((DGM_BASEPORT + DGM_PORTSTEP * (i - 1)))
    local rpcport=$((port + DGM_RPCOFFSET))
    if [[ -f "$dir/digimoney.conf" ]]; then echo "$(name_of "$dir"): exists, skipped"; continue; fi
    mkdir -p "$dir"; chmod 700 "$dir"
    {
      echo "# masternode instance $(name_of "$dir")"
      echo "server=1"
      echo "daemon=1"
      echo "listen=1"
      echo "port=$port"
      echo "rpcport=$rpcport"
      echo "rpcuser=mn$(printf %02d "$i")"
      echo "rpcpassword=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')"
      echo "rpcallowip=127.0.0.1"
      echo "externalip=$ip"
      echo "masternode=1"
      echo "masternodeaddr=$ip:$port"
      echo "#masternodeprivkey= (run: dgm-mn.sh genkeys)"
      echo "staking=0"
      echo "maxconnections=32"
      echo "dbcache=64"
      for n in $DGM_ADDNODES; do echo "addnode=$n"; done
    } > "$dir/digimoney.conf"
    chmod 600 "$dir/digimoney.conf"
    if [[ -n "$bootstrap" ]]; then
      # copy chain data only; never wallet.dat, its database/ logs, peers or masternode caches
      for f in blk0001.dat txleveldb; do
        [[ -e "$bootstrap/$f" ]] && cp -a "$bootstrap/$f" "$dir/"
      done
    fi
    echo "$(name_of "$dir"): created (P2P $port, RPC $rpcport)"
  done
  echo
  echo "Next: ./dgm-mn.sh start, then ./dgm-mn.sh genkeys"
}

cmd_start() {
  for d in $(instances); do
    if cli "$d" getinfo >/dev/null 2>&1; then echo "$(name_of "$d"): already running"; continue; fi
    if grep -q "^masternodeprivkey=" "$d/digimoney.conf"; then
      cli "$d" -daemon >/dev/null && echo "$(name_of "$d"): started"
    else
      # no key yet: run as a plain node so it can sync and generate keys
      cli "$d" -daemon -masternode=0 >/dev/null && echo "$(name_of "$d"): started (no masternode key yet)"
    fi
  done
}

cmd_stop() {
  for d in $(instances); do
    cli "$d" stop >/dev/null 2>&1 && echo "$(name_of "$d"): stopping" || echo "$(name_of "$d"): not running"
  done
}

cmd_genkeys() {
  local first; first=$(instances | head -1); [[ -n "$first" ]] || die "no instances; run init first"
  cli "$first" getinfo >/dev/null 2>&1 || die "start the instances first (genkey needs a running node)"
  local changed=0
  for d in $(instances); do
    if grep -q "^masternodeprivkey=" "$d/digimoney.conf"; then continue; fi
    local key; key=$(cli "$first" masternode genkey)
    sed -i.bak "s|^#masternodeprivkey=.*|masternodeprivkey=$key|" "$d/digimoney.conf" && rm -f "$d/digimoney.conf.bak"
    echo "$(name_of "$d"): key generated"; changed=1
  done
  if [[ $changed == 1 ]]; then echo "Restart so the keys take effect: ./dgm-mn.sh restart"; else echo "all instances already have keys"; fi
}

cmd_conf() {
  local out="$DGM_ROOT/masternode.conf.generated"
  : > "$out"; chmod 600 "$out"
  for d in $(instances); do
    local key ip; key=$(conf_get "$d" masternodeprivkey || true); ip=$(conf_get "$d" externalip)
    [[ -n "$key" ]] || { echo "$(name_of "$d"): no key yet (run genkeys)" >&2; continue; }
    echo "$(name_of "$d") $ip:$(port_of "$d") $key <collateral-txid> <output-index>" >> "$out"
  done
  echo "Wrote $out"
  echo "Copy these lines into masternode.conf of the wallet that holds the collateral,"
  echo "replace <collateral-txid> <output-index> with lines from 'masternode outputs',"
  echo "restart that wallet and run 'masternode start-many' once each has 15 confirmations."
}

cmd_status() {
  printf "%-5s %-6s %-8s %-6s %s\n" NAME PORT BLOCKS PEERS MASTERNODE
  for d in $(instances); do
    local info blocks="-" peers="-" mn="stopped"
    if info=$(cli "$d" getinfo 2>/dev/null); then
      blocks=$(echo "$info" | grep -m1 '"blocks"' | tr -dc '0-9')
      peers=$(echo "$info" | grep -m1 '"connections"' | tr -dc '0-9')
      mn=$(cli "$d" masternode debug 2>/dev/null | tr -d '"' || echo "?")
    fi
    printf "%-5s %-6s %-8s %-6s %s\n" "$(name_of "$d")" "$(port_of "$d")" "$blocks" "$peers" "$mn"
  done
}

cmd_systemd() {
  local unit=/etc/systemd/system/digimoney-mn@.service user; user=$(id -un)
  local tmp; tmp=$(mktemp)
  cat > "$tmp" <<EOF
[Unit]
Description=DigiMoney masternode %i
After=network-online.target
Wants=network-online.target

[Service]
User=$user
Type=forking
ExecStart=$(command -v "$DGM_BIN" || echo "$DGM_BIN") -datadir=$DGM_ROOT/%i -daemon
ExecStop=$(command -v "$DGM_BIN" || echo "$DGM_BIN") -datadir=$DGM_ROOT/%i stop
Restart=on-failure
RestartSec=30
TimeoutStopSec=120

[Install]
WantedBy=multi-user.target
EOF
  if [[ $(id -u) == 0 ]]; then
    install -m 644 "$tmp" "$unit"; systemctl daemon-reload
    echo "Installed $unit. Enable with: systemctl enable --now digimoney-mn@mn01 ... (one per instance)"
  else
    echo "Run as root to install. Unit file content:"; echo; cat "$tmp"
  fi
  rm -f "$tmp"
}

case "${1:-}" in
  init) shift; cmd_init "$@" ;;
  start) cmd_start ;;
  stop) cmd_stop ;;
  restart) cmd_stop; sleep 15; cmd_start ;;
  genkeys) cmd_genkeys ;;
  conf) cmd_conf ;;
  status) cmd_status ;;
  systemd) cmd_systemd ;;
  *) sed -n '2,24p' "$0"; exit 1 ;;
esac
