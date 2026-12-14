// Copyright (c) 2009-2012 The Bitcoin developers
// Distributed under the MIT/X11 software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#include <boost/assign/list_of.hpp> // for 'map_list_of()'
#include <boost/foreach.hpp>

#include "checkpoints.h"

#include "txdb.h"
#include "main.h"
#include "uint256.h"


static const int nCheckpointSpan = 5000;

namespace Checkpoints
{
    typedef std::map<int, uint256> MapCheckpoints;

    //
    // What makes a good checkpoint block?
    // + Is surrounded by blocks with reasonable timestamps
    //   (no blocks before with a timestamp after, none after with
    //    timestamp before)
    // + Contains no strange transactions
    //
    static MapCheckpoints mapCheckpoints =
        boost::assign::map_list_of
    (     0, uint256("0x0000429fae9f954dc9a2e25619e287ad19a173e7c2fd242041b12ecc48ee1984") )
    (     1, uint256("0x8831ade931c9a5d7154325238c8c6326f8f3dff07fb54d5d59f11385a1f7721e") )
    (    10, uint256("0x0836144ebb57541ac94b0bf219644d1b0bc2982d225718ffa0617e4cbb2c763e") )
    // 1.2: every 50,000 blocks plus a recent one, taken from the live chain 2026-12-13
    (   50000, uint256("0xae7f7f9de2096f373fcd14168bcaf69736bde4590698e23d4e04b4be09512fd0") )
    (  100000, uint256("0x3a43946e3c34d36604563d012b19ee34bcb49d9cdaa97ba5c0d6f5e04de381d9") )
    (  150000, uint256("0xae487e9315b0bffe5c36f8373f63843512b91116148e98dfe281a80231fbd54b") )
    (  200000, uint256("0x9980386c93fab93d601a14288fba8384aace3d87358cd94d81265a0524b53b0d") )
    (  250000, uint256("0x6ccbfcac0b3661ac466d671d7fc1e8415d9c4ec749a787a0cff87298c3e580c2") )
    (  300000, uint256("0xcd45a63985ec0e9445951cfd46c3df4c5d81f2664e8abe9f0e705e723d96d27d") )
    (  350000, uint256("0x97b9afc408e071adbd48a943ec2884b9eb31d0c1d6c448a302591070db0ec06d") )
    (  400000, uint256("0xd94401b929873e7c2006fd0d7abb70ec61659d307f426d10441bf4d15231dc5c") )
    (  450000, uint256("0x9487ca86f3eacd9a5c29de041bebd4732ce8b5654e1287632a5d38ea01d72ee4") )
    (  500000, uint256("0x7e584eb715b71013395fff9a13c5c079fb85fa7cb9f86eb94fc9de10cff9f978") )
    (  550000, uint256("0x4ff019c23836ca7586bbf019ecfea07f4625681a443707e104c43a152c4e3e91") )
    (  600000, uint256("0x4eaec12687a9ad4a5d234b9a664d5455584e9200ade97bba2a2581f8bebab1dd") )
    (  650000, uint256("0xcb9500027eb2eb46d477ef3158dc60c12cb964aaccd2bfc68014373480e80a66") )
    (  700000, uint256("0xc11d729293eb5b2907a8c073232d1b92d9295519107971ca9552d66d33e87f50") )
    (  750000, uint256("0xb0e02d4c3084a874f6e6a8b102c2bbdb33693d8863db505d79d0230aadab0bfd") )
    (  800000, uint256("0xf63be593fd2a41a371c5adc5aa0e8a4d8bfd9b947ce7da6f158c8eccfc7778c5") )
    (  850000, uint256("0x597acaee427a041a041b4be593d57c259ef967a705b612181844854bdd8b663a") )
    (  900000, uint256("0x0249dbe7820e82b5431c781041aa3002bea87c10efdef1024962b40139709e88") )
    (  950000, uint256("0xd19843004ebc75745084638ebdc4fb47432f09bbde4b27bd492c1ad81a0d3fe9") )
    ( 1000000, uint256("0x2efda84093c1859d98237474f6435892ff18059677f7298c8eb9a066a07391f4") )
    ( 1050000, uint256("0x2d8aa2cc4dbcd6f3e2537be51891df133f94d0f04cc18d71b0a67c3562ba8807") )
    ( 1100000, uint256("0xcdfddcd78ef0cb1af1c477499db10f092ed791f7e81582f6ecf1340bd765fa44") )
    ( 1150000, uint256("0x422435bbe99c1294e1d73b1c1f5f8d6c7ff9cee5964016cfff2fb1dfc41b6ab9") )
    ( 1180000, uint256("0xdf4606dba5475c93315dd22372d75daf410221b1a7099039179917ce6f0522f0") )
    ( 1187000, uint256("0x01e886d01491e3a08bd9ffe15eb6f961fba7297692310d0d3f41cc70f1ce0097") )
    ;

    // TestNet has no checkpoints
    static MapCheckpoints mapCheckpointsTestnet;

    bool CheckHardened(int nHeight, const uint256& hash)
    {
        MapCheckpoints& checkpoints = (TestNet() ? mapCheckpointsTestnet : mapCheckpoints);

        MapCheckpoints::const_iterator i = checkpoints.find(nHeight);
        if (i == checkpoints.end()) return true;
        return hash == i->second;
    }

    int GetTotalBlocksEstimate()
    {
        MapCheckpoints& checkpoints = (TestNet() ? mapCheckpointsTestnet : mapCheckpoints);

        if (checkpoints.empty())
            return 0;
        return checkpoints.rbegin()->first;
    }

    CBlockIndex* GetLastCheckpoint(const std::map<uint256, CBlockIndex*>& mapBlockIndex)
    {
        MapCheckpoints& checkpoints = (TestNet() ? mapCheckpointsTestnet : mapCheckpoints);

        BOOST_REVERSE_FOREACH(const MapCheckpoints::value_type& i, checkpoints)
        {
            const uint256& hash = i.second;
            std::map<uint256, CBlockIndex*>::const_iterator t = mapBlockIndex.find(hash);
            if (t != mapBlockIndex.end())
                return t->second;
        }
        return NULL;
    }

    // Automatically select a suitable sync-checkpoint 
    const CBlockIndex* AutoSelectSyncCheckpoint()
    {
        const CBlockIndex *pindex = pindexBest;
        // Search backward for a block within max span and maturity window
        while (pindex->pprev && pindex->nHeight + nCheckpointSpan > pindexBest->nHeight)
            pindex = pindex->pprev;
        return pindex;
    }

    // Check against synchronized checkpoint
    bool CheckSync(int nHeight)
    {
        const CBlockIndex* pindexSync = AutoSelectSyncCheckpoint();
        if (nHeight <= pindexSync->nHeight){
            return false;
        }
        return true;
    }
}
