;; Cross-Platform NFT Bridge Contract
;; Enables secure cross-chain NFT transfers with validation and fee management

;; NFT Trait Definition
(define-trait nft-trait
    (
        (get-last-token-id () (response uint uint))
        (get-token-uri (uint) (response (optional (string-ascii 256)) uint))
        (get-owner (uint) (response (optional principal) uint))
        (transfer (uint principal principal) (response bool uint))
    )
)

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-INVALID-CHAIN (err u102))
(define-constant ERR-INVALID-TOKEN (err u103))
(define-constant ERR-INSUFFICIENT-FEE (err u104))
(define-constant ERR-TRANSFER-EXISTS (err u105))
(define-constant ERR-TRANSFER-NOT-FOUND (err u106))
(define-constant ERR-ALREADY-CLAIMED (err u107))
(define-constant ERR-INVALID-SIGNATURE (err u108))
(define-constant ERR-BRIDGE-PAUSED (err u109))
(define-constant ERR-INVALID-INPUT (err u110))
(define-constant MAX-FEE u1000000000)
(define-constant MAX-CHAIN-ID u1000000)
(define-constant MAX-TOKEN-ID u340282366920938463463374607431768211455)

;; Data Variables
(define-data-var bridge-paused bool false)
(define-data-var bridge-fee uint u1000000)
(define-data-var next-transfer-id uint u1)

;; Data Maps
(define-map authorized-chains uint bool)
(define-map supported-tokens principal bool)
(define-map bridge-transfers uint {
    sender: principal,
    recipient: (buff 64),
    token-contract: principal,
    token-id: uint,
    target-chain: uint,
    fee-paid: uint,
    timestamp: uint,
    claimed: bool
})
(define-map chain-validators uint principal)
(define-map transfer-signatures {transfer-id: uint, validator: principal} bool)

;; Input validation functions
(define-private (is-valid-chain-id (chain-id uint))
    (and (> chain-id u0) (<= chain-id MAX-CHAIN-ID))
)

(define-private (is-valid-fee (fee uint))
    (and (>= fee u0) (<= fee MAX-FEE))
)

(define-private (is-valid-token-id (token-id uint))
    (<= token-id MAX-TOKEN-ID)
)

(define-private (is-valid-recipient (recipient (buff 64)))
    (> (len recipient) u0)
)

(define-private (is-valid-signature (signature (buff 65)))
    (is-eq (len signature) u65)
)

;; Read-only functions
(define-read-only (get-bridge-fee)
    (var-get bridge-fee)
)

(define-read-only (is-bridge-paused)
    (var-get bridge-paused)
)

(define-read-only (is-chain-authorized (chain-id uint))
    (default-to false (map-get? authorized-chains chain-id))
)

(define-read-only (is-token-supported (token-contract principal))
    (default-to false (map-get? supported-tokens token-contract))
)

(define-read-only (get-transfer-info (transfer-id uint))
    (map-get? bridge-transfers transfer-id)
)

(define-read-only (get-next-transfer-id)
    (var-get next-transfer-id)
)

(define-read-only (is-validator-for-chain (chain-id uint) (validator principal))
    (is-eq (some validator) (map-get? chain-validators chain-id))
)

;; Private functions
(define-private (validate-nft-ownership (token-contract <nft-trait>) (token-id uint) (owner principal))
    (match (contract-call? token-contract get-owner token-id)
        success (is-eq (some owner) success)
        error false
    )
)

(define-private (transfer-nft-to-bridge (token-contract <nft-trait>) (token-id uint))
    (contract-call? token-contract transfer token-id tx-sender (as-contract tx-sender))
)

(define-private (release-nft-from-bridge (token-contract <nft-trait>) (token-id uint) (recipient principal))
    (as-contract (contract-call? token-contract transfer token-id tx-sender recipient))
)

;; Admin functions
(define-public (set-bridge-paused (paused bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (var-set bridge-paused paused)
        (ok true)
    )
)

(define-public (set-bridge-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-valid-fee new-fee) ERR-INVALID-INPUT)
        (var-set bridge-fee new-fee)
        (ok true)
    )
)

(define-public (authorize-chain (chain-id uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-valid-chain-id chain-id) ERR-INVALID-INPUT)
        (map-set authorized-chains chain-id true)
        (ok true)
    )
)

(define-public (revoke-chain (chain-id uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-valid-chain-id chain-id) ERR-INVALID-INPUT)
        (map-set authorized-chains chain-id false)
        (ok true)
    )
)

(define-public (add-supported-token (token-contract principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (map-set supported-tokens token-contract true)
        (ok true)
    )
)

(define-public (remove-supported-token (token-contract principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (map-set supported-tokens token-contract false)
        (ok true)
    )
)

(define-public (set-chain-validator (chain-id uint) (validator principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-valid-chain-id chain-id) ERR-INVALID-INPUT)
        (map-set chain-validators chain-id validator)
        (ok true)
    )
)

;; Core bridge functions
(define-public (initiate-bridge-transfer 
    (token-contract <nft-trait>) 
    (token-id uint) 
    (target-chain uint) 
    (recipient (buff 64)))
    (let (
        (current-id (var-get next-transfer-id))
        (fee (var-get bridge-fee))
    )
        ;; Input validations
        (asserts! (is-valid-token-id token-id) ERR-INVALID-INPUT)
        (asserts! (is-valid-chain-id target-chain) ERR-INVALID-INPUT)
        (asserts! (is-valid-recipient recipient) ERR-INVALID-INPUT)
        
        ;; Business logic validations
        (asserts! (not (var-get bridge-paused)) ERR-BRIDGE-PAUSED)
        (asserts! (is-chain-authorized target-chain) ERR-INVALID-CHAIN)
        (asserts! (is-token-supported (contract-of token-contract)) ERR-INVALID-TOKEN)
        (asserts! (validate-nft-ownership token-contract token-id tx-sender) ERR-NOT-AUTHORIZED)
        
        ;; Collect bridge fee
        (try! (stx-transfer? fee tx-sender CONTRACT-OWNER))
        
        ;; Lock NFT in bridge
        (try! (transfer-nft-to-bridge token-contract token-id))
        
        ;; Record transfer
        (map-set bridge-transfers current-id {
            sender: tx-sender,
            recipient: recipient,
            token-contract: (contract-of token-contract),
            token-id: token-id,
            target-chain: target-chain,
            fee-paid: fee,
            timestamp: block-height,
            claimed: false
        })
        
        ;; Increment transfer ID
        (var-set next-transfer-id (+ current-id u1))
        
        (ok current-id)
    )
)

(define-public (validate-transfer-signature (transfer-id uint) (validator-signature (buff 65)))
    (let (
        (transfer-info (unwrap! (map-get? bridge-transfers transfer-id) ERR-TRANSFER-NOT-FOUND))
        (validator (unwrap! (map-get? chain-validators (get target-chain transfer-info)) ERR-INVALID-CHAIN))
    )
        ;; Input validation
        (asserts! (is-valid-signature validator-signature) ERR-INVALID-INPUT)
        
        ;; Authorization validation
        (asserts! (is-eq tx-sender validator) ERR-NOT-AUTHORIZED)
        
        ;; Mark signature as valid
        (map-set transfer-signatures {transfer-id: transfer-id, validator: validator} true)
        (ok true)
    )
)

(define-public (claim-bridged-nft 
    (transfer-id uint) 
    (token-contract <nft-trait>))
    (let (
        (transfer-info (unwrap! (map-get? bridge-transfers transfer-id) ERR-TRANSFER-NOT-FOUND))
        (validator (unwrap! (map-get? chain-validators (get target-chain transfer-info)) ERR-INVALID-CHAIN))
        (is-signed (default-to false (map-get? transfer-signatures {transfer-id: transfer-id, validator: validator})))
    )
        ;; Validations
        (asserts! (not (get claimed transfer-info)) ERR-ALREADY-CLAIMED)
        (asserts! is-signed ERR-INVALID-SIGNATURE)
        (asserts! (is-eq (contract-of token-contract) (get token-contract transfer-info)) ERR-INVALID-TOKEN)
        
        ;; Release NFT from bridge
        (try! (release-nft-from-bridge token-contract (get token-id transfer-info) tx-sender))
        
        ;; Mark as claimed
        (map-set bridge-transfers transfer-id 
            (merge transfer-info {claimed: true}))
        
        (ok true)
    )
)

(define-public (emergency-release-nft 
    (transfer-id uint) 
    (token-contract <nft-trait>))
    (let (
        (transfer-info (unwrap! (map-get? bridge-transfers transfer-id) ERR-TRANSFER-NOT-FOUND))
    )
        ;; Only owner can emergency release and only to original sender
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-eq (contract-of token-contract) (get token-contract transfer-info)) ERR-INVALID-TOKEN)
        
        ;; Release NFT back to original sender
        (try! (release-nft-from-bridge token-contract (get token-id transfer-info) (get sender transfer-info)))
        
        ;; Mark as claimed to prevent double spending
        (map-set bridge-transfers transfer-id 
            (merge transfer-info {claimed: true}))
        
        (ok true)
    )
)

;; Fee withdrawal
(define-public (withdraw-fees (amount uint) (recipient principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (is-valid-fee amount) ERR-INVALID-INPUT)
        (as-contract (stx-transfer? amount tx-sender recipient))
    )
)