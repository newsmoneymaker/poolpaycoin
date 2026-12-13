// Copyright (c) 2009-2010 Satoshi Nakamoto
// Copyright (c) 2009-2022 The Bitcoin Core developers
// Copyright (c) 2024 The Scash developers
// Distributed under the MIT software license, see the accompanying
// file COPYING or http://www.opensource.org/licenses/mit-license.php.

#ifndef BITCOIN_CONSENSUS_PARAMS_H
#define BITCOIN_CONSENSUS_PARAMS_H

#include <consensus/amount.h>
#include <uint256.h>

#include <chrono>
#include <limits>
#include <map>
#include <vector>

// !SCASH
#include <optional>
// !SCASH END

namespace Consensus {

/**
 * A buried deployment is one where the height of the activation has been hardcoded into
 * the client implementation long after the consensus change has activated. See BIP 90.
 */
enum BuriedDeployment : int16_t {
    // buried deployments get negative values to avoid overlap with DeploymentPos
    DEPLOYMENT_HEIGHTINCB = std::numeric_limits<int16_t>::min(),
    DEPLOYMENT_CLTV,
    DEPLOYMENT_DERSIG,
    DEPLOYMENT_CSV,
    DEPLOYMENT_SEGWIT,
};
constexpr bool ValidDeployment(BuriedDeployment dep) { return dep <= DEPLOYMENT_SEGWIT; }

enum DeploymentPos : uint16_t {
    DEPLOYMENT_TESTDUMMY,
    DEPLOYMENT_TAPROOT, // Deployment of Schnorr/Taproot (BIPs 340-342)
    // NOTE: Also add new deployments to VersionBitsDeploymentInfo in deploymentinfo.cpp
    MAX_VERSION_BITS_DEPLOYMENTS
};
constexpr bool ValidDeployment(DeploymentPos dep) { return dep < MAX_VERSION_BITS_DEPLOYMENTS; }

/**
 * Struct for each individual consensus rule change using BIP9.
 */
struct BIP9Deployment {
    /** Bit position to select the particular bit in nVersion. */
    int bit{28};
    /** Start MedianTime for version bits miner confirmation. Can be a date in the past */
    int64_t nStartTime{NEVER_ACTIVE};
    /** Timeout/expiry MedianTime for the deployment attempt. */
    int64_t nTimeout{NEVER_ACTIVE};
    /** If lock in occurs, delay activation until at least this block
     *  height.  Note that activation will only occur on a retarget
     *  boundary.
     */
    int min_activation_height{0};

    /** Constant for nTimeout very far in the future. */
    static constexpr int64_t NO_TIMEOUT = std::numeric_limits<int64_t>::max();

    /** Special value for nStartTime indicating that the deployment is always active.
     *  This is useful for testing, as it means tests don't need to deal with the activation
     *  process (which takes at least 3 BIP9 intervals). Only tests that specifically test the
     *  behaviour during activation cannot use this. */
    static constexpr int64_t ALWAYS_ACTIVE = -1;

    /** Special value for nStartTime indicating that the deployment is never active.
     *  This is useful for integrating the code changes for a new feature
     *  prior to deploying it on some or all networks. */
    static constexpr int64_t NEVER_ACTIVE = -2;
};

/**
 * Parameters that influence chain consensus.
 */
struct Params {
    uint256 hashGenesisBlock;
    int nSubsidyHalvingInterval;
    /** Block subsidy before any halving (defaults to Bitcoin's 50 COIN; PoolPayCoin overrides this to 10 COIN). */
    CAmount nInitialSubsidy = 50 * COIN;
    /**
     * Hashes of blocks that
     * - are known to be consensus valid, and
     * - buried in the chain, and
     * - fail if the default script verify flags are applied.
     */
    std::map<uint256, uint32_t> script_flag_exceptions;
    /** Block height and hash at which BIP34 becomes active */
    int BIP34Height;
    uint256 BIP34Hash;
    /** Block height at which BIP65 becomes active */
    int BIP65Height;
    /** Block height at which BIP66 becomes active */
    int BIP66Height;
    /** Block height at which CSV (BIP68, BIP112 and BIP113) becomes active */
    int CSVHeight;
    /** Block height at which Segwit (BIP141, BIP143 and BIP147) becomes active.
     * Note that segwit v0 script rules are enforced on all blocks except the
     * BIP 16 exception blocks. */
    int SegwitHeight;
    /** Don't warn about unknown BIP 9 activations below this height.
     * This prevents us from warning about the CSV and segwit activations. */
    int MinBIP9WarningHeight;
    /**
     * Minimum blocks including miner confirmation of the total of 2016 blocks in a retargeting period,
     * (nPowTargetTimespan / nPowTargetSpacing) which is also used for BIP9 deployments.
     * Examples: 1916 for 95%, 1512 for testchains.
     */
    uint32_t nRuleChangeActivationThreshold;
    uint32_t nMinerConfirmationWindow;
    BIP9Deployment vDeployments[MAX_VERSION_BITS_DEPLOYMENTS];
    /** Proof of work parameters */
    uint256 powLimit;
    bool fPowAllowMinDifficultyBlocks;
    bool fPowNoRetargeting;
    int64_t nPowTargetSpacing;
    int64_t nPowTargetTimespan;
    std::chrono::seconds PowTargetSpacing() const
    {
        return std::chrono::seconds{nPowTargetSpacing};
    }
    int64_t DifficultyAdjustmentInterval() const { return nPowTargetTimespan / nPowTargetSpacing; }
    /** The best chain should have at least this much work */
    uint256 nMinimumChainWork;
    /** By default assume that the signatures in ancestors of this block are valid */
    uint256 defaultAssumeValid;

    /**
     * If true, witness commitments contain a payload equal to a Bitcoin Script solution
     * to the signet challenge. See BIP325.
     */
    bool signet_blocks{false};
    std::vector<uint8_t> signet_challenge;

    int DeploymentHeight(BuriedDeployment dep) const
    {
        switch (dep) {
        case DEPLOYMENT_HEIGHTINCB:
            return BIP34Height;
        case DEPLOYMENT_CLTV:
            return BIP65Height;
        case DEPLOYMENT_DERSIG:
            return BIP66Height;
        case DEPLOYMENT_CSV:
            return CSVHeight;
        case DEPLOYMENT_SEGWIT:
            return SegwitHeight;
        } // no default case, so the compiler can warn about missing cases
        return std::numeric_limits<int>::max();
    }

    // !SCASH
    bool fPowRandomX{false};
    uint32_t nRandomXEpochDuration;

    /** Used by the ASERT DAA */
    int nASERTActivationHeight; // Block height at which ASERT DAA becomes active, if asertAnchorParams is set.
    int64_t nASERTHalfLife;
    struct ASERTAnchor {
        int nHeight;
        uint32_t nBits;
        int64_t nPrevBlockTime;
    };
    std::optional<ASERTAnchor> asertAnchorParams;
    // Optional re-anchor: once active height reaches nASERTReanchorHeight, use asertAnchorParams2
    // instead of asertAnchorParams. Lets a genesis-anchored ASERT schedule be reset to a later,
    // real block once enough real chain history exists, without discarding/reindexing the chain --
    // see PoolPayCoin's own CPoolPayMainParams for why this was needed (a large schedule deficit
    // accumulated during the slow, single-miner early-launch period kept difficulty pinned at
    // powLimit far longer than intended once real outside hashrate showed up).
    int nASERTReanchorHeight = 0;
    std::optional<ASERTAnchor> asertAnchorParams2;

    // Rolling anchor: once active height reaches nASERTRollingHeight, the ASERT anchor is no longer a
    // fixed historical point -- it is recomputed every block as the ancestor nASERTRollingWindow blocks
    // behind the current tip (using THAT block's own real nHeight/nBits/parent-time as anchorParams).
    // This bounds how long any single slow/fast stretch can keep distorting the schedule: with a fixed
    // (eternal) anchor, a backlog built up early in the chain's life can keep suppressing/inflating
    // difficulty indefinitely even once real hashrate has long since changed (confirmed happening on
    // PoolPayCoin 2026-12-07: a ~5 day cumulative deficit from slow early mining kept bits pinned at
    // powLimit despite recent blocks running ~2x faster than target). A rolling anchor lets old history
    // naturally age out after nASERTRollingWindow blocks instead of needing a manual re-anchor (which is
    // itself a risky consensus change, see PoolPayCoin's own nASERTReanchorHeight incident history).
    int nASERTRollingHeight = 0;
    int nASERTRollingWindow = 0;

    // WTEMA (weighted target exponential moving average) retarget: once active height reaches
    // nWTEMAHeight, difficulty adjustment switches from ASERT (rolling or eternal) to a simple
    // per-block EMA: newTarget = prevTarget * ((N-1)*spacing + actualInterval) / (N*spacing).
    // Replaces the rolling anchor above -- that fix bounded memory with a HARD cutoff (anchor =
    // ancestor exactly nASERTRollingWindow blocks back, using that one block's own real nBits as a
    // snapshot reference), which turned out to re-inject whatever distortion existed AT that single
    // historical block every time the window slid past it again, causing the same distortion to echo
    // forward every nASERTRollingWindow blocks indefinitely (confirmed on PoolPayCoin 2026-12-12: a
    // one-time gate-transition jump at the rolling anchor's own activation height re-appeared as a
    // ~6-7x difficulty spike, each lasting ~100-150 blocks to settle, exactly nASERTRollingWindow
    // blocks apart, with no sign of decay between repetitions). WTEMA has no anchor point and no
    // snapshot value at all -- each block's target is computed purely from the immediately preceding
    // block's own already-computed target plus the single most recent real inter-block interval, so
    // any one block's influence decays away geometrically (by a factor of (N-1)/N per subsequent
    // block) rather than being held at full weight forever (the original nASERTHalfLife problem) or
    // being snapshotted and replayed later (the rolling-anchor problem). N is chosen so this decay
    // rate matches nASERTHalfLife's intended ~2h reaction time: half_life_blocks ≈ N * ln(2), so for a
    // 60-block (2h at 120s spacing) half-life, N ≈ 60/0.693 ≈ 87 -- verified by simulating real
    // historical block intervals against candidate N values before picking 87, see
    // ppc-asert-unbounded-debt-design-issue.md's follow-up note.
    int nWTEMAHeight = 0;
    int nWTEMAHalfLifeN = 0;

    // !SCASH END
};

} // namespace Consensus

#endif // BITCOIN_CONSENSUS_PARAMS_H
