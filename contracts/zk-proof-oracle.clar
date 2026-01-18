;; zk-proof-oracle
;; Feeds and aggregates off-chain data for zk-proof operations
;; Provides secure data inputs for zero-knowledge proof generation and verification

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-DATA (err u101))
(define-constant ERR-DATA-EXPIRED (err u102))
(define-constant ERR-ORACLE-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-PROOF (err u105))
(define-constant ERR-THRESHOLD-NOT-MET (err u106))
(define-constant ERR-INVALID-TIMESTAMP (err u107))

;; Data expiration threshold (blocks)
(define-constant DATA-EXPIRATION-BLOCKS u144) ;; ~24 hours

;; Data Variables
(define-data-var oracle-count uint u0)
(define-data-var data-feed-count uint u0)
(define-data-var consensus-threshold uint u3)

;; Data Maps
;; Oracle registry
(define-map oracles 
    principal 
    {
        active: bool,
        reputation-score: uint,
        data-submissions: uint,
        registered-at: uint
    }
)

;; Data feeds submitted by oracles
(define-map data-feeds 
    uint 
    {
        oracle: principal,
        data-hash: (buff 32),
        value: uint,
        timestamp: uint,
        block-height: uint,
        verified: bool
    }
)

;; Aggregated data with consensus
(define-map aggregated-data 
    (buff 32)
    {
        value: uint,
        confirmations: uint,
        last-updated: uint,
        valid: bool
    }
)

;; Proof verifications
(define-map proof-verifications 
    (buff 32)
    {
        proof-hash: (buff 32),
        verified: bool,
        verifier: principal,
        timestamp: uint
    }
)

;; Oracle data submission tracking
(define-map oracle-submissions 
    {oracle: principal, data-hash: (buff 32)}
    bool
)

;; Read-only functions

(define-read-only (get-oracle-info (oracle principal))
    (map-get? oracles oracle)
)

(define-read-only (get-data-feed (feed-id uint))
    (map-get? data-feeds feed-id)
)

(define-read-only (get-aggregated-data (data-hash (buff 32)))
    (map-get? aggregated-data data-hash)
)

(define-read-only (get-proof-verification (proof-id (buff 32)))
    (map-get? proof-verifications proof-id)
)

(define-read-only (is-oracle-registered (oracle principal))
    (match (map-get? oracles oracle)
        oracle-data (get active oracle-data)
        false
    )
)

(define-read-only (get-consensus-threshold)
    (ok (var-get consensus-threshold))
)

(define-read-only (is-data-expired (data-block-height uint))
    (> (- stacks-block-height data-block-height) DATA-EXPIRATION-BLOCKS)
)

(define-read-only (has-oracle-submitted (oracle principal) (data-hash (buff 32)))
    (default-to false (map-get? oracle-submissions {oracle: oracle, data-hash: data-hash}))
)

(define-read-only (get-oracle-count)
    (ok (var-get oracle-count))
)

(define-read-only (get-data-feed-count)
    (ok (var-get data-feed-count))
)

;; Public functions

;; Register a new oracle
(define-public (register-oracle)
    (let
        (
            (caller tx-sender)
        )
        (asserts! (is-none (map-get? oracles caller)) ERR-ALREADY-EXISTS)
        (map-set oracles caller {
            active: true,
            reputation-score: u100,
            data-submissions: u0,
            registered-at: stacks-block-height
        })
        (var-set oracle-count (+ (var-get oracle-count) u1))
        (ok true)
    )
)

;; Submit data feed
(define-public (submit-data-feed (data-hash (buff 32)) (value uint))
    (let
        (
            (caller tx-sender)
            (oracle-info (unwrap! (map-get? oracles caller) ERR-NOT-AUTHORIZED))
            (feed-id (var-get data-feed-count))
        )
        (asserts! (get active oracle-info) ERR-NOT-AUTHORIZED)
        (asserts! (not (has-oracle-submitted caller data-hash)) ERR-ALREADY-EXISTS)
        
        ;; Record the data feed
        (map-set data-feeds feed-id {
            oracle: caller,
            data-hash: data-hash,
            value: value,
            timestamp: stacks-block-height,
            block-height: stacks-block-height,
            verified: false
        })
        
        ;; Mark oracle as having submitted this data
        (map-set oracle-submissions {oracle: caller, data-hash: data-hash} true)
        
        ;; Update oracle stats
        (map-set oracles caller (merge oracle-info {
            data-submissions: (+ (get data-submissions oracle-info) u1)
        }))
        
        (var-set data-feed-count (+ feed-id u1))
        (unwrap-panic (aggregate-data data-hash value))
        (ok feed-id)
    )
)

;; Aggregate data from multiple oracles
(define-private (aggregate-data (data-hash (buff 32)) (value uint))
    (let
        (
            (existing-data (default-to 
                {value: value, confirmations: u0, last-updated: stacks-block-height, valid: false} 
                (map-get? aggregated-data data-hash)
            ))
            (new-confirmations (+ (get confirmations existing-data) u1))
            (threshold (var-get consensus-threshold))
        )
        (map-set aggregated-data data-hash {
            value: value,
            confirmations: new-confirmations,
            last-updated: stacks-block-height,
            valid: (>= new-confirmations threshold)
        })
        (ok true)
    )
)

;; Verify a proof using aggregated data
(define-public (verify-proof (proof-id (buff 32)) (proof-hash (buff 32)) (data-hash (buff 32)))
    (let
        (
            (caller tx-sender)
            (data (unwrap! (map-get? aggregated-data data-hash) ERR-INVALID-DATA))
        )
        (asserts! (get valid data) ERR-THRESHOLD-NOT-MET)
        (asserts! (not (is-data-expired (get last-updated data))) ERR-DATA-EXPIRED)
        
        (map-set proof-verifications proof-id {
            proof-hash: proof-hash,
            verified: true,
            verifier: caller,
            timestamp: stacks-block-height
        })
        (ok true)
    )
)

;; Update oracle reputation
(define-public (update-oracle-reputation (oracle principal) (score-delta int))
    (let
        (
            (oracle-info (unwrap! (map-get? oracles oracle) ERR-ORACLE-NOT-FOUND))
            (current-score (get reputation-score oracle-info))
            (new-score (if (>= score-delta 0)
                (+ current-score (to-uint score-delta))
                (if (> current-score (to-uint (* score-delta -1)))
                    (- current-score (to-uint (* score-delta -1)))
                    u0
                )
            ))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set oracles oracle (merge oracle-info {
            reputation-score: new-score
        }))
        (ok new-score)
    )
)

;; Deactivate oracle
(define-public (deactivate-oracle (oracle principal))
    (let
        (
            (oracle-info (unwrap! (map-get? oracles oracle) ERR-ORACLE-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set oracles oracle (merge oracle-info {
            active: false
        }))
        (ok true)
    )
)

;; Update consensus threshold
(define-public (update-consensus-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (> new-threshold u0) ERR-INVALID-DATA)
        (var-set consensus-threshold new-threshold)
        (ok true)
    )
)

