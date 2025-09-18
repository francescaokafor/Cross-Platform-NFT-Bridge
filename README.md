# Cross-Platform NFT Bridge Smart Contract

A secure and robust Clarity smart contract that enables cross-chain NFT transfers with comprehensive validation, fee management, and emergency controls.

## Overview

This contract allows users to bridge NFTs between different blockchain networks by locking NFTs on the source chain and minting/releasing equivalent NFTs on the target chain. The bridge uses a validator system to ensure secure cross-chain communication.

## Features

### Core Functionality
- **NFT Locking**: Securely lock NFTs in the bridge contract during transfer
- **Cross-Chain Validation**: Cryptographic signature validation for cross-chain operations
- **Claim Mechanism**: Secure claiming of bridged NFTs on target chains
- **Fee Management**: Configurable bridge fees with automatic collection

### Security Features
- **Access Control**: Owner-only administrative functions
- **Input Validation**: Comprehensive validation of all user inputs
- **Bridge Pausing**: Emergency pause functionality
- **Emergency Recovery**: Admin-controlled NFT release mechanism

### Administrative Controls
- **Chain Management**: Add/remove authorized chains
- **Token Support**: Manage supported NFT contracts
- **Validator Management**: Set validators for different chains
- **Fee Configuration**: Adjust bridge fees dynamically

## Contract Architecture

### Data Structures
```clarity
bridge-transfers: {
    sender: principal,
    recipient: (buff 64),
    token-contract: principal,
    token-id: uint,
    target-chain: uint,
    fee-paid: uint,
    timestamp: uint,
    claimed: bool
}
```

### Key Maps
- `authorized-chains`: Tracks supported blockchain networks
- `supported-tokens`: Manages approved NFT contracts
- `bridge-transfers`: Records all transfer operations
- `chain-validators`: Maps validators to specific chains
- `transfer-signatures`: Tracks validator signatures

## Usage Guide

### For Users

#### 1. Initiate Bridge Transfer
```clarity
(contract-call? .nft-bridge initiate-bridge-transfer 
    .my-nft-contract 
    u123           ;; token-id
    u2             ;; target-chain-id
    0x1234...      ;; recipient address (64 bytes)
)
```

#### 2. Claim Bridged NFT
```clarity
(contract-call? .nft-bridge claim-bridged-nft 
    u1             ;; transfer-id
    .target-nft-contract
)
```

### For Administrators

#### Setup Chain Authorization
```clarity
;; Authorize a new chain
(contract-call? .nft-bridge authorize-chain u2)

;; Set validator for chain
(contract-call? .nft-bridge set-chain-validator u2 'SP1234...VALIDATOR)
```

#### Manage Supported Tokens
```clarity
;; Add supported NFT contract
(contract-call? .nft-bridge add-supported-token .new-nft-contract)

;; Set bridge fee (1 STX = 1000000 microSTX)
(contract-call? .nft-bridge set-bridge-fee u2000000)
```

### For Validators

#### Validate Transfer
```clarity
(contract-call? .nft-bridge validate-transfer-signature 
    u1             ;; transfer-id
    0x1234...      ;; signature (65 bytes)
)
```

## Error Codes

| Code | Error | Description |
|------|--------|-------------|
| u100 | ERR-OWNER-ONLY | Only contract owner can perform this action |
| u101 | ERR-NOT-AUTHORIZED | Caller not authorized for this operation |
| u102 | ERR-INVALID-CHAIN | Chain not authorized or invalid |
| u103 | ERR-INVALID-TOKEN | Token contract not supported |
| u104 | ERR-INSUFFICIENT-FEE | Bridge fee not paid |
| u105 | ERR-TRANSFER-EXISTS | Transfer already exists |
| u106 | ERR-TRANSFER-NOT-FOUND | Transfer record not found |
| u107 | ERR-ALREADY-CLAIMED | NFT already claimed |
| u108 | ERR-INVALID-SIGNATURE | Invalid validator signature |
| u109 | ERR-BRIDGE-PAUSED | Bridge is paused |
| u110 | ERR-INVALID-INPUT | Invalid input parameters |

## Security Considerations

### Input Validation
- All user inputs are validated against defined limits
- Chain IDs: 1 to 1,000,000
- Token IDs: Within uint256 range
- Fees: 0 to 1 billion STX
- Signatures: Exactly 65 bytes
- Recipients: Non-empty 64-byte buffers

### Access Control
- Administrative functions restricted to contract owner
- Validator functions restricted to authorized validators
- Emergency functions for critical situations

### Anti-Exploit Measures
- Double-claiming prevention
- Signature replay protection
- Fee validation and collection
- NFT ownership verification

## Deployment Requirements

### Prerequisites
1. Clarity compiler/interpreter
2. Stacks testnet/mainnet access
3. STX tokens for deployment and fees

### NFT Contract Requirements
NFTs must implement the required trait:
```clarity
(define-trait nft-trait
    (
        (get-last-token-id () (response uint uint))
        (get-token-uri (uint) (response (optional (string-ascii 256)) uint))
        (get-owner (uint) (response (optional principal) uint))
        (transfer (uint principal principal) (response bool uint))
    )
)
```

## Configuration Limits

- **Maximum Chain ID**: 1,000,000
- **Maximum Bridge Fee**: 1,000,000,000 µSTX (1,000 STX)
- **Signature Length**: Exactly 65 bytes
- **Recipient Address**: 64 bytes
- **Maximum Token ID**: uint256 maximum value

## Emergency Procedures

### Bridge Pause
In case of security issues:
```clarity
(contract-call? .nft-bridge set-bridge-paused true)
```

### Emergency NFT Release
To recover locked NFTs:
```clarity
(contract-call? .nft-bridge emergency-release-nft u1 .nft-contract)
```

## Testing

Ensure thorough testing of:
1. Normal bridge operations
2. Edge cases and error conditions
3. Administrative functions
4. Emergency procedures
5. Input validation
6. Access control mechanisms

