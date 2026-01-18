## Overview

This PR introduces the zk-proof-oracle contract, implementing a comprehensive oracle system for zero-knowledge proof data aggregation on the Stacks blockchain.

## Changes

### Contract Implementation

**zk-proof-oracle.clar** (262 lines)

The contract provides a decentralized oracle system that:

- Manages oracle registration and reputation tracking
- Aggregates data submissions from multiple oracle sources
- Implements consensus-based validation with configurable thresholds
- Enables proof verification using aggregated on-chain data
- Tracks data freshness with block-height-based expiration

### Key Features

#### Oracle Management
- Oracle registration system with reputation scoring
- Active/inactive status control
- Submission tracking and statistics
- Owner-controlled oracle deactivation

#### Data Aggregation
- Multi-source data submission with hash-based identification
- Consensus threshold mechanism (default: 3 confirmations)
- Prevention of duplicate submissions per oracle
- Automatic validation when threshold is met

#### Proof Verification
- Verification of zero-knowledge proofs using aggregated data
- Data expiration checks (144 blocks ~24 hours)
- Consensus requirement enforcement
- Immutable verification records

#### Administrative Controls
- Consensus threshold adjustment
- Oracle reputation management
- Oracle deactivation capability

## Technical Details

- **Language**: Clarity
- **Lines of Code**: 262
- **Data Maps**: 5 (oracles, data-feeds, aggregated-data, proof-verifications, oracle-submissions)
- **Public Functions**: 7
- **Read-Only Functions**: 9
- **Security**: Owner-only administrative functions, duplicate prevention, data validation

## Testing

Contract passes `clarinet check` with no errors. All syntax is valid and follows Clarity best practices.

## Security Considerations

- Uses `CONTRACT-OWNER` constant for administrative access control
- Implements comprehensive error handling with 8 distinct error codes
- Prevents double-submission attacks through tracking
- Validates data freshness to prevent stale data usage
- Enforces consensus thresholds before marking data as valid
