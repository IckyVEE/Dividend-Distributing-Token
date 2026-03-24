;; DividendEngine - An on-chain dividend distribution protocol

;; Registered dividend pools
(define-map dividend-pools
    { pool-id: uint }
    {
        pool-owner: principal,
        pool-title: (string-utf8 100),
        pool-summary: (string-utf8 500),
        earnings-fingerprint: (buff 32),
        registered-at: uint,
        dividend-rate: uint,
        payout-cycle-days: uint,
        pool-open: bool
    }
)

;; Holder shares in each pool
(define-map holder-positions
    { pool-id: uint, holder: principal }
    { position-bps: uint }
)

;; Payout history per pool/holder
(define-map payout-ledger
    { pool-id: uint, recipient: principal }
    {
        next-payout-block: uint,
        payout-tier: (string-utf8 20),
        last-payout-amount: uint
    }
)

;; Counter for pools
(define-data-var pool-count uint u0)

;; Errors
(define-constant ERR-OWNER-ONLY u1)
(define-constant ERR-POOL-EXISTS u2)
(define-constant ERR-POOL-MISSING u3)
(define-constant ERR-PARAM-INVALID u4)
(define-constant ERR-POOL-CLOSED u5)
(define-constant ERR-PAYOUT-FAILED u6)
(define-constant ERR-POSITION-OVERFLOW u7)
(define-constant ERR-RATE-ZERO u8)
(define-constant ERR-CYCLE-ZERO u9)
(define-constant ERR-POOL-ID-BAD u10)
(define-constant ERR-HOLDER-NULL u11)

;; Read-only

(define-read-only (fetch-pool (pool-id uint))
    (match (map-get? dividend-pools { pool-id: pool-id })
        pool (ok pool)
        (err ERR-POOL-MISSING)
    )
)

(define-read-only (fetch-payout-record (pool-id uint) (recipient principal))
    (match (map-get? payout-ledger { pool-id: pool-id, recipient: recipient })
        record (ok record)
        (err ERR-POOL-MISSING)
    )
)

(define-read-only (fetch-position (pool-id uint) (holder principal))
    (match (map-get? holder-positions { pool-id: pool-id, holder: holder })
        pos (ok pos)
        (err ERR-POOL-MISSING)
    )
)

(define-read-only (is-eligible-for-payout (pool-id uint) (recipient principal))
    (match (map-get? payout-ledger { pool-id: pool-id, recipient: recipient })
        record (< block-height (get next-payout-block record))
        false
    )
)

(define-read-only (registered-pools)
    (var-get pool-count)
)

(define-read-only (pool-id-valid (pool-id uint))
    (and
        (>= pool-id u1)
        (<= pool-id (var-get pool-count))
    )
)

;; Public

;; Open a new dividend pool
(define-public (open-dividend-pool
    (pool-title (string-utf8 100))
    (pool-summary (string-utf8 500))
    (earnings-fingerprint (buff 32))
    (dividend-rate uint)
    (payout-cycle-days uint))

    (let
        ((pool-id (+ (var-get pool-count) u1)))

        (asserts! (> dividend-rate u0) (err ERR-RATE-ZERO))
        (asserts! (> payout-cycle-days u0) (err ERR-CYCLE-ZERO))

        (map-set dividend-pools
            { pool-id: pool-id }
            {
                pool-owner: tx-sender,
                pool-title: pool-title,
                pool-summary: pool-summary,
                earnings-fingerprint: earnings-fingerprint,
                registered-at: block-height,
                dividend-rate: dividend-rate,
                payout-cycle-days: payout-cycle-days,
                pool-open: true
            }
        )

        (map-set holder-positions
            { pool-id: pool-id, holder: tx-sender }
            { position-bps: u10000 }
        )

        (var-set pool-count pool-id)
        (ok pool-id)
    )
)

;; Enroll recipient for dividend payouts
(define-public (enroll-recipient (pool-id uint) (payout-tier (string-utf8 20)))
    (begin
        (asserts! (pool-id-valid pool-id) (err ERR-POOL-ID-BAD))

        (let
            ((pool (unwrap! (map-get? dividend-pools { pool-id: pool-id }) (err ERR-POOL-MISSING)))
             (rate (get dividend-rate pool))
             (cycle (get payout-cycle-days pool))
             (owner (get pool-owner pool))
             (is-open (get pool-open pool))
             (next-payout (+ block-height (* cycle u144))))

            (asserts! is-open (err ERR-POOL-CLOSED))

            (map-set payout-ledger
                { pool-id: pool-id, recipient: tx-sender }
                {
                    next-payout-block: next-payout,
                    payout-tier: payout-tier,
                    last-payout-amount: rate
                }
            )

            (unwrap! (stx-transfer? rate tx-sender owner) (err ERR-PAYOUT-FAILED))

            (ok true)
        )
    )
)

;; Trigger dividend distribution round
(define-public (trigger-distribution (pool-id uint) (round-amount uint))
    (begin
        (asserts! (pool-id-valid pool-id) (err ERR-POOL-ID-BAD))

        (let
            ((pool (unwrap! (map-get? dividend-pools { pool-id: pool-id }) (err ERR-POOL-MISSING))))

            (asserts! (is-eq tx-sender (get pool-owner pool)) (err ERR-OWNER-ONLY))

            (ok true)
        )
    )
)

;; Edit pool parameters
(define-public (edit-pool-params
    (pool-id uint)
    (pool-title (string-utf8 100))
    (pool-summary (string-utf8 500))
    (dividend-rate uint)
    (payout-cycle-days uint)
    (pool-open bool))

    (begin
        (asserts! (pool-id-valid pool-id) (err ERR-POOL-ID-BAD))
        (asserts! (> dividend-rate u0) (err ERR-RATE-ZERO))
        (asserts! (> payout-cycle-days u0) (err ERR-CYCLE-ZERO))

        (let
            ((pool (unwrap! (map-get? dividend-pools { pool-id: pool-id }) (err ERR-POOL-MISSING))))

            (asserts! (is-eq tx-sender (get pool-owner pool)) (err ERR-OWNER-ONLY))

            (map-set dividend-pools
                { pool-id: pool-id }
                (merge pool
                    {
                        pool-title: pool-title,
                        pool-summary: pool-summary,
                        dividend-rate: dividend-rate,
                        payout-cycle-days: payout-cycle-days,
                        pool-open: pool-open
                    }
                )
            )

            (ok true)
        )
    )
)

;; Transfer pool ownership
(define-public (transfer-pool-ownership (pool-id uint) (successor principal))
    (begin
        (asserts! (pool-id-valid pool-id) (err ERR-POOL-ID-BAD))
        (asserts! (not (is-eq successor 'SP000000000000000000002Q6VF78)) (err ERR-HOLDER-NULL))

        (let
            ((pool (unwrap! (map-get? dividend-pools { pool-id: pool-id }) (err ERR-POOL-MISSING))))

            (asserts! (is-eq tx-sender (get pool-owner pool)) (err ERR-OWNER-ONLY))

            (map-set dividend-pools
                { pool-id: pool-id }
                (merge pool { pool-owner: successor })
            )

            (ok true)
        )
    )
)