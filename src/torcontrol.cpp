// Copyright (c) 2026 The DigiMoney developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.
//
// Minimal, blocking Tor control-port client. With -listenonion=1 it asks a
// local Tor daemon to publish this node's P2P port as a v3 onion service, so
// peers can reach the node without learning its IP address. The onion private
// key and service id are kept in <datadir>/onion_v3_private_key so the address
// stays the same across restarts.
//
// Note: v3 onion addresses do not fit in the 16-byte addresses of the current
// P2P protocol, so the address is not gossiped automatically. Share it and let
// others connect with -proxy=127.0.0.1:9050 -addnode=<address>.onion.

#include "torcontrol.h"

#include "crypto/hmac_sha256.h"
#include "net.h"
#include "sync.h"
#include "util.h"

#include <fstream>
#include <map>
#include <set>
#include <vector>

#include <boost/algorithm/string.hpp>
#include <boost/asio.hpp>
#include <boost/filesystem.hpp>
#include <boost/filesystem/fstream.hpp>

#ifndef WIN32
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#endif

static CCriticalSection cs_tor;
static std::string strServiceId; // without ".onion"

static const int TOR_TIMEOUT_SECONDS = 10;

namespace {

class TorControlSession
{
public:
    TorControlSession() : sock(io) {}

    bool Connect(const std::string& target)
    {
        std::string host = target, port = "9051";
        size_t colon = target.rfind(':');
        if (colon != std::string::npos) {
            host = target.substr(0, colon);
            port = target.substr(colon + 1);
        }
        try {
            boost::asio::ip::tcp::resolver resolver(io);
            boost::asio::ip::tcp::resolver::query query(host, port);
            boost::asio::ip::tcp::resolver::iterator it = resolver.resolve(query), end;
            boost::system::error_code ec = boost::asio::error::host_not_found;
            for (; ec && it != end; ++it) {
                sock.close();
                sock.connect(*it, ec);
            }
            if (ec)
                return false;
            SetTimeout(TOR_TIMEOUT_SECONDS);
            return true;
        } catch (std::exception& e) {
            LogPrintf("tor: cannot connect to control port %s: %s\n", target, e.what());
            return false;
        }
    }

    /** Send one command and collect the reply lines (status code stripped). */
    bool Command(const std::string& cmd, int& code, std::vector<std::string>& lines)
    {
        lines.clear();
        code = 0;
        try {
            std::string out = cmd + "\r\n";
            boost::asio::write(sock, boost::asio::buffer(out));
            while (true) {
                std::string line;
                if (!ReadLine(line) || line.size() < 4)
                    return false;
                code = atoi(line.substr(0, 3).c_str());
                char sep = line[3];
                lines.push_back(line.substr(4));
                if (sep == '+') { // data block, ends with a lone "."
                    std::string data;
                    while (ReadLine(data) && data != ".")
                        lines.push_back(data);
                } else if (sep == ' ') {
                    return true;
                }
            }
        } catch (std::exception& e) {
            LogPrintf("tor: control connection error: %s\n", e.what());
            return false;
        }
    }

private:
    boost::asio::io_service io;
    boost::asio::ip::tcp::socket sock;
    boost::asio::streambuf buf;

    void SetTimeout(int seconds)
    {
#ifdef WIN32
        DWORD ms = seconds * 1000;
        setsockopt(sock.native_handle(), SOL_SOCKET, SO_RCVTIMEO, (const char*)&ms, sizeof(ms));
        setsockopt(sock.native_handle(), SOL_SOCKET, SO_SNDTIMEO, (const char*)&ms, sizeof(ms));
#else
        struct timeval tv;
        tv.tv_sec = seconds;
        tv.tv_usec = 0;
        setsockopt(sock.native_handle(), SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
        setsockopt(sock.native_handle(), SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
#endif
    }

    bool ReadLine(std::string& line)
    {
        boost::system::error_code ec;
        boost::asio::read_until(sock, buf, "\r\n", ec);
        if (ec)
            return false;
        std::istream is(&buf);
        std::getline(is, line);
        if (!line.empty() && line[line.size() - 1] == '\r')
            line.erase(line.size() - 1);
        return true;
    }
};

/** Parse KEY=VALUE pairs; VALUE may be a quoted string with backslash escapes. */
std::map<std::string, std::string> ParseReplyPairs(const std::string& s)
{
    std::map<std::string, std::string> result;
    size_t i = 0;
    while (i < s.size()) {
        while (i < s.size() && s[i] == ' ') ++i;
        size_t eq = s.find('=', i);
        size_t sp = s.find(' ', i);
        if (eq == std::string::npos || (sp != std::string::npos && sp < eq)) {
            i = (sp == std::string::npos) ? s.size() : sp + 1;
            continue;
        }
        std::string key = s.substr(i, eq - i);
        std::string value;
        i = eq + 1;
        if (i < s.size() && s[i] == '"') {
            ++i;
            while (i < s.size() && s[i] != '"') {
                if (s[i] == '\\' && i + 1 < s.size()) ++i;
                value += s[i++];
            }
            ++i;
        } else {
            while (i < s.size() && s[i] != ' ') value += s[i++];
        }
        result[key] = value;
    }
    return result;
}

bool ReadFileBytes(const std::string& path, std::vector<unsigned char>& out)
{
    std::ifstream f(path.c_str(), std::ios::binary);
    if (!f)
        return false;
    out.assign(std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>());
    return true;
}

std::string QuoteString(const std::string& s)
{
    std::string r = "\"";
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '"' || s[i] == '\\') r += '\\';
        r += s[i];
    }
    return r + "\"";
}

std::vector<unsigned char> SafeCookieHash(const char* key, const std::vector<unsigned char>& msg)
{
    CHMAC_SHA256 hmac((const unsigned char*)key, strlen(key));
    hmac.Write(&msg[0], msg.size());
    std::vector<unsigned char> h(CHMAC_SHA256::OUTPUT_SIZE);
    hmac.Finalize(&h[0]);
    return h;
}

/** Connect and authenticate (password, SAFECOOKIE, COOKIE or NULL). */
bool OpenSession(TorControlSession& s)
{
    std::string target = GetArg("-torcontrol", DEFAULT_TOR_CONTROL);
    if (!s.Connect(target)) {
        LogPrintf("tor: could not connect to Tor control port %s (is Tor running with ControlPort enabled?)\n", target);
        return false;
    }
    int code;
    std::vector<std::string> lines;
    if (!s.Command("PROTOCOLINFO 1", code, lines) || code != 250) {
        LogPrintf("tor: PROTOCOLINFO failed\n");
        return false;
    }
    std::set<std::string> methods;
    std::string cookieFile;
    for (size_t i = 0; i < lines.size(); ++i) {
        if (boost::starts_with(lines[i], "AUTH ")) {
            std::map<std::string, std::string> kv = ParseReplyPairs(lines[i].substr(5));
            std::vector<std::string> m;
            boost::split(m, kv["METHODS"], boost::is_any_of(","));
            methods.insert(m.begin(), m.end());
            cookieFile = kv["COOKIEFILE"];
        }
    }

    std::string auth;
    std::string password = GetArg("-torpassword", "");
    if (!password.empty() && methods.count("HASHEDPASSWORD")) {
        auth = "AUTHENTICATE " + QuoteString(password);
    } else if (methods.count("SAFECOOKIE") && !cookieFile.empty()) {
        std::vector<unsigned char> cookie, clientNonce(32);
        if (!ReadFileBytes(cookieFile, cookie) || cookie.size() != 32) {
            LogPrintf("tor: cannot read auth cookie %s\n", cookieFile);
            return false;
        }
        GetRandBytes(&clientNonce[0], clientNonce.size());
        if (!s.Command("AUTHCHALLENGE SAFECOOKIE " + HexStr(clientNonce), code, lines) || code != 250 || lines.empty()) {
            LogPrintf("tor: AUTHCHALLENGE failed\n");
            return false;
        }
        std::map<std::string, std::string> kv = ParseReplyPairs(lines[0]);
        std::vector<unsigned char> serverHash = ParseHex(kv["SERVERHASH"]);
        std::vector<unsigned char> serverNonce = ParseHex(kv["SERVERNONCE"]);
        std::vector<unsigned char> msg(cookie);
        msg.insert(msg.end(), clientNonce.begin(), clientNonce.end());
        msg.insert(msg.end(), serverNonce.begin(), serverNonce.end());
        if (SafeCookieHash("Tor safe cookie authentication server-to-controller hash", msg) != serverHash) {
            LogPrintf("tor: server failed SAFECOOKIE check, refusing to authenticate\n");
            return false;
        }
        auth = "AUTHENTICATE " + HexStr(SafeCookieHash("Tor safe cookie authentication controller-to-server hash", msg));
    } else if (methods.count("COOKIE") && !cookieFile.empty()) {
        std::vector<unsigned char> cookie;
        if (!ReadFileBytes(cookieFile, cookie)) {
            LogPrintf("tor: cannot read auth cookie %s\n", cookieFile);
            return false;
        }
        auth = "AUTHENTICATE " + HexStr(cookie);
    } else if (methods.count("NULL")) {
        auth = "AUTHENTICATE";
    } else {
        LogPrintf("tor: no usable authentication method (set -torpassword for HASHEDPASSWORD)\n");
        return false;
    }
    if (!s.Command(auth, code, lines) || code != 250) {
        LogPrintf("tor: authentication failed\n");
        return false;
    }
    return true;
}

boost::filesystem::path KeyFile() { return GetDataDir() / "onion_v3_private_key"; }

/** Key file: line 1 "ED25519-V3:<key>", line 2 the service id (56 chars). */
void ReadKeyFile(std::string& key, std::string& id)
{
    boost::filesystem::ifstream f(KeyFile());
    std::string line;
    if (f && std::getline(f, line) && boost::starts_with(line, "ED25519-V3:")) {
        key = line;
        if (std::getline(f, line))
            id = line;
    }
}

void WriteKeyFile(const std::string& key, const std::string& id)
{
    boost::filesystem::ofstream f(KeyFile(), std::ios::trunc);
    f << key << "\n" << id << "\n";
    f.close();
#ifndef WIN32
    chmod(KeyFile().string().c_str(), S_IRUSR | S_IWUSR);
#endif
}

} // namespace

void StartTorControl()
{
    RenameThread("digimoney-torcontrol");
    TorControlSession s;
    if (!OpenSession(s))
        return;

    std::string storedKey, storedId;
    ReadKeyFile(storedKey, storedId);
    std::string key = storedKey.empty() ? "NEW:ED25519-V3" : storedKey;

    int port = GetListenPort();
    std::string cmd = strprintf("ADD_ONION %s Flags=Detach Port=%d,127.0.0.1:%d", key, port, port);
    int code;
    std::vector<std::string> lines;
    if (!s.Command(cmd, code, lines)) {
        LogPrintf("tor: ADD_ONION failed\n");
        return;
    }
    std::string serviceId, privateKey;
    if (code == 550 && !lines.empty() && lines[0].find("ollision") != std::string::npos && !storedId.empty()) {
        // Still published from an earlier run that did not shut down cleanly.
        serviceId = storedId;
    } else if (code != 250) {
        LogPrintf("tor: ADD_ONION refused: %d %s\n", code, lines.empty() ? "" : lines[0]);
        return;
    } else {
        for (size_t i = 0; i < lines.size(); ++i) {
            std::map<std::string, std::string> kv = ParseReplyPairs(lines[i]);
            if (kv.count("ServiceID")) serviceId = kv["ServiceID"];
            if (kv.count("PrivateKey")) privateKey = kv["PrivateKey"];
        }
    }
    if (serviceId.empty()) {
        LogPrintf("tor: ADD_ONION gave no ServiceID\n");
        return;
    }
    if (!privateKey.empty() || serviceId != storedId)
        WriteKeyFile(privateKey.empty() ? storedKey : privateKey, serviceId);
    {
        LOCK(cs_tor);
        strServiceId = serviceId;
    }
    LogPrintf("tor: onion service active: %s.onion:%d\n", serviceId, port);
}

void StopTorControl()
{
    std::string id;
    {
        LOCK(cs_tor);
        id = strServiceId;
        strServiceId.clear();
    }
    if (id.empty())
        return;
    TorControlSession s;
    if (!OpenSession(s))
        return;
    int code;
    std::vector<std::string> lines;
    s.Command("DEL_ONION " + id, code, lines);
    LogPrintf("tor: onion service %s.onion removed\n", id);
}

std::string GetOnionAddress()
{
    LOCK(cs_tor);
    return strServiceId.empty() ? std::string() : strServiceId + ".onion";
}
