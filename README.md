# DigiMoney (DGM) 1.2.1

Proof-of-stake + masternode X11 coin (P2P port 33290, RPC 33291).

Website and downloads: https://dgm.cash · https://digimoney.online · Block explorer: https://explorer.dgm.cash · Contact: contact@digimoney.online

Versions 1.1 and 1.2 change no consensus rules: they run alongside 1.0.0.3 nodes on the same chain. 1.2 announces protocol 60020 and still connects to 60010 nodes and announce the project website, shown in the Peers tab as `/DigiMoney:1.2.1 https://dgm.cash/` (any `uacomment=` you set is added after it).

## What's new in 1.2.1

- **Protection against history rewrites.** A node refuses any chain reorganization that would undo more than 500 of its blocks (about a day), however much stake the other chain has. Set `-maxreorgdepth=<n>` to change it (0 = no limit). Like checkpoints, this is a rule each node applies to itself, not a consensus change.
- **New checkpoint** at block 1,187,000.
- **Wallet display fixes.** Light colors are kept when macOS or Windows is in dark mode (text was unreadable), the overview scrolls instead of squashing the Darksend section in a short window, and the Darksend amount no longer shows stray HTML.

## What's new in 1.2

- **New DNS seeds.** The old `s0`–`s5.digimoney.info` seeds are gone; new wallets look up `mint`, `vault`, `treasury` and `ledger` `.digimoney.online`. Each name is a plain DNS A record pointing at nodes that listen on port 33290.
- **Masternode fixes.** The masternode.conf reward address is honoured, collateral locked by `mnconflock` is found again, and a masternode isn't announced before its collateral has 15 confirmations (peers would ban the sender).
- **Version string** points to https://dgm.cash.
- **Protocol 60020.** Sporks and alerts are offered only to 60020+ peers, because older nodes trust other keys and ban the sender of a spork they can't verify. 1.0.0.3 and 1.1 nodes keep connecting, staking and paying masternodes as before. A 1.2 masternode accepts remote start from older controllers; upgrade the controller and its masternodes together.
- **`spork` command** reads its value as a 64-bit number (the OFF value 4070908800 used to wrap and switch a spork on).

## What's new in 1.1

- **Tor onion service.** With `listenonion=1` and a local Tor (ControlPort 9051, cookie or `torpassword` auth), the wallet publishes its P2P port as a v3 `.onion` address. `gettorinfo` shows it. Hide your IP for outgoing connections with `proxy=127.0.0.1:9050`. v3 addresses can't be gossiped by the current protocol, so share yours and let others add it with `addnode=<onion>.onion:33290` (they also need `proxy=`).
- **Masternode collateral protection.** `mnconflock` really defaults to on now: masternode.conf collateral is locked and never spent by normal sends. Coin Control labels it, and the send dialog warns if a transaction would spend it.
- **Masternode tooling.** `masternode status-all` shows every masternode.conf entry with its network status (no private keys printed). `contrib/masternode/dgm-mn.sh` runs many masternodes on one Linux box.
- **RPC SSL removed.** RPC is plain HTTP. Keep it on localhost, or reach it through an SSH tunnel; `rpcssl` is ignored.
- **Builds.** Qt 6 GUI (Qt 5.15 still works). macOS arm64 app and DMG, Windows x86_64 wallet (one static .exe), and a static x86_64 Linux daemon, using current compilers and Boost 1.84.

## Building

| Target | Command | Output |
|---|---|---|
| macOS app | `./build-macos.sh` (Qt 6; `QT=5 ./build-macos.sh` for qt@5) | `DigiMoney-Qt.app` |
| macOS DMG | `contrib/macdeploy/make-dmg.sh` | `dist/DigiMoney-Qt-1.2.1-macos-arm64.dmg` |
| Linux daemon (static, x86_64) | `contrib/linux-build/build-linux.sh` (Docker; on a Mac `colima start --vz-rosetta`) | `contrib/linux-build/out/digimoneyd` |
| Windows wallet (static, x86_64) | `contrib/windows-build/build-windows.sh` (Docker; the first run cross-builds the dependencies and Qt 5.15, about an hour) | `contrib/windows-build/out/DigiMoney-Qt.exe` and a zip |

**macOS prerequisites:** `brew install qt miniupnpc qrencode gmp autoconf automake libtool pkgconf`. Also OpenSSL 1.0.2u, Berkeley DB 4.8.30 and Boost 1.84, built static into a `deps/` folder: `$DGM_DEPS`, `./deps` or `../deps`. OpenSSL 1.0.2 is still required, because the big-number code (CBigNum) uses its API.

**Windows build inputs:** source tarballs in `../deps/src` (or `$DGM_SRC_TARBALLS`): zlib 1.3.1, OpenSSL 1.0.2u, db-4.8.30.NC, Boost 1.84, libqrencode 4.1.1 and qtbase 5.15.18. The built dependencies go to `../windows-build/deps` (`$DGM_DEPS_WIN`) and are reused on later runs.

## Many masternodes on one Linux box

```bash
export DGM_BIN=/path/to/digimoneyd
contrib/masternode/dgm-mn.sh init 40 <public-ip> --bootstrap ~/.digimoney   # mn01..mn40, ports 33290, 33292, ...
contrib/masternode/dgm-mn.sh start
contrib/masternode/dgm-mn.sh genkeys && contrib/masternode/dgm-mn.sh restart
contrib/masternode/dgm-mn.sh conf      # masternode.conf lines for the wallet holding the collateral
contrib/masternode/dgm-mn.sh status
sudo contrib/masternode/dgm-mn.sh systemd   # optional: start on boot
```

Each masternode needs its own 2500 DGM collateral output (15 confirmations), sent from your main wallet. Forward every P2P port (33290, 33292, …) to the box. Then run `masternode start-many` in the main wallet.

## Example config

1.2 finds peers through the DNS seeds by itself, so it needs no `addnode` lines. Older 1.0.0.3 and 1.1 wallets still look up the retired digimoney.info seeds; give them the new seed nodes by name:

```
# digimoney.conf
addnode=mint.digimoney.online
addnode=vault.digimoney.online
addnode=treasury.digimoney.online
addnode=ledger.digimoney.online
# optional: Tor
proxy=127.0.0.1:9050
listenonion=1
```

## License

DigiMoney is released under the MIT license; see [COPYING](COPYING). Bundled third-party code keeps its own license: LevelDB (BSD), secp256k1 and JSON Spirit (MIT), the rich-text editor in `src/qt/plugins/mrichtexteditor` (LGPL 2.1) and QCustomPlot (`src/qt/qcustomplot.*`, GPL v3). Because QCustomPlot is GPL v3, the Qt wallet binaries are distributed under the terms of the GPL v3; the daemon `digimoneyd` does not include it.
