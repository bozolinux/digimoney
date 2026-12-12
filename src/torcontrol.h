// Copyright (c) 2026 The DigiMoney developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef DIGIMONEY_TORCONTROL_H
#define DIGIMONEY_TORCONTROL_H

#include <string>

static const char DEFAULT_TOR_CONTROL[] = "127.0.0.1:9051";

/** Publish the P2P port as a Tor v3 onion service through Tor's control port
 *  (-listenonion). Blocking; run it in its own thread. */
void StartTorControl();
/** Remove the onion service again (called on shutdown). */
void StopTorControl();
/** "<56 chars>.onion", or empty if no onion service is active. */
std::string GetOnionAddress();

#endif // DIGIMONEY_TORCONTROL_H
