---
layout: default
---

DigiMoney is a proof-of-stake and masternode coin using the X11 algorithm, running since 2018. The current wallet is **1.2.1**. It runs on the same chain as older 1.0.0.3 and 1.1 wallets, with no consensus changes.

**Block explorer:** [explorer.dgm.cash](https://explorer.dgm.cash) shows blocks, transactions, addresses, masternodes and network peers.

## Download

| Platform | File |
|---|---|
| macOS (Apple Silicon) | [DigiMoney-Qt-1.2.1-macos-arm64.dmg](https://github.com/bozolinux/digimoney/releases/latest/download/DigiMoney-Qt-1.2.1-macos-arm64.dmg) |
| Windows 64-bit | [DigiMoney-Qt-1.2.1-win64.zip](https://github.com/bozolinux/digimoney/releases/latest/download/DigiMoney-Qt-1.2.1-win64.zip) |
| Linux daemon (x86_64, static) | [DigiMoney-1.2.1-linux-x86_64.tar.gz](https://github.com/bozolinux/digimoney/releases/latest/download/DigiMoney-1.2.1-linux-x86_64.tar.gz) |
| Checksums | [SHA256SUMS](https://github.com/bozolinux/digimoney/releases/latest/download/SHA256SUMS) |

All releases and notes: [github.com/bozolinux/digimoney/releases](https://github.com/bozolinux/digimoney/releases)

The builds are not code-signed. On Windows, SmartScreen shows "Windows protected your PC": click **More info**, then **Run anyway**. On macOS, right-click the app and choose **Open** the first time.

## Network

- P2P port **33290**, RPC port 33291 (local only by default).
- New wallets find peers through the DNS seeds `mint`, `vault`, `treasury` and `ledger` `.digimoney.online`, so they need no `addnode` lines.
- Older 1.0.0.3 and 1.1 wallets still look up retired seeds. Add these lines to their `digimoney.conf`:

```
addnode=mint.digimoney.online
addnode=vault.digimoney.online
addnode=treasury.digimoney.online
addnode=ledger.digimoney.online
```

## Run a node on Linux

Tested on Ubuntu 24.04. A node uses about 1 GB of RAM once synced; on a 1 GB server, add swap first.

```bash
# optional on small servers: 2 GB swap
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
echo "/swapfile none swap sw 0 0" | sudo tee -a /etc/fstab

# download and verify
curl -LO https://github.com/bozolinux/digimoney/releases/download/v1.2.1/DigiMoney-1.2.1-linux-x86_64.tar.gz
curl -LO https://github.com/bozolinux/digimoney/releases/download/v1.2.1/SHA256SUMS
sha256sum -c --ignore-missing SHA256SUMS
tar xzf DigiMoney-1.2.1-linux-x86_64.tar.gz
sudo install -m 755 DigiMoney-1.2.1-linux-x86_64/digimoneyd /usr/local/bin/digimoneyd

# config
mkdir -p ~/.digimoney && chmod 700 ~/.digimoney
cat > ~/.digimoney/digimoney.conf <<CONF
rpcuser=dgmrpc
rpcpassword=$(openssl rand -hex 24)
rpcallowip=127.0.0.1
server=1
listen=1
port=33290
CONF
chmod 600 ~/.digimoney/digimoney.conf
```

Start it as a service, so it runs at boot (replace `ubuntu` with your user name):

```bash
sudo tee /etc/systemd/system/digimoneyd.service >/dev/null <<UNIT
[Unit]
Description=DigiMoney daemon
After=network-online.target
Wants=network-online.target

[Service]
User=ubuntu
ExecStart=/usr/local/bin/digimoneyd -printtoconsole=0
ExecStop=/usr/local/bin/digimoneyd stop
Restart=on-failure
TimeoutStopSec=300

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload && sudo systemctl enable --now digimoneyd
```

Check progress with `digimoneyd getinfo`. A full sync takes a few hours. To accept incoming connections, open TCP port 33290 in your firewall or cloud security group.

To run many masternodes on one Linux server, see [`contrib/masternode/dgm-mn.sh`](https://github.com/bozolinux/digimoney/tree/main/contrib/masternode).

## Source code

[github.com/bozolinux/digimoney](https://github.com/bozolinux/digimoney), MIT license. Contact: contact@digimoney.online
