;; title: MarketEscrow
;; version: 1.0.0
;; summary: On-chain escrow protocol for e-commerce transactions
;; description: Holds tokenized funds until both buyer and seller confirm delivery and satisfaction

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ESCROW-NOT-FOUND (err u101))
(define-constant ERR-ESCROW-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-INVALID-STATE (err u104))
(define-constant ERR-ALREADY-CONFIRMED (err u105))
(define-constant ERR-TRANSFER-FAILED (err u106))
(define-constant ERR-CANNOT-CANCEL (err u107))
(define-constant ERR-DISPUTE-ACTIVE (err u108))

;; Escrow states
(define-constant STATE-CREATED u1)
(define-constant STATE-FUNDED u2)
(define-constant STATE-DELIVERED u3)
(define-constant STATE-COMPLETED u4)
(define-constant STATE-CANCELLED u5)
(define-constant STATE-DISPUTED u6)
(define-constant STATE-RESOLVED u7)

;; data vars
(define-data-var escrow-nonce uint u0)
(define-data-var platform-fee-rate uint u25) ;; 0.25% fee (basis points / 100)

;; data maps
(define-map escrows
    uint
    {
        buyer: principal,
        seller: principal,
        amount: uint,
        state: uint,
        buyer-confirmed: bool,
        seller-confirmed: bool,
        created-at: uint,
        description: (string-utf8 256)
    }
)

(define-map user-escrows
    principal
    (list 50 uint)
)

(define-map disputes
    uint
    {
        reason: (string-utf8 512),
        raised-by: principal,
        resolved: bool,
        resolution-note: (string-utf8 512)
    }
)

;; private functions

(define-private (add-escrow-to-user (user principal) (escrow-id uint))
    (let ((current-escrows (default-to (list) (map-get? user-escrows user))))
        (map-set user-escrows user (unwrap! (as-max-len? (append current-escrows escrow-id) u50) false))
        true
    )
)

(define-private (calculate-fee (amount uint))
    (/ (* amount (var-get platform-fee-rate)) u10000)
)

;; public functions

;; Create a new escrow
(define-public (create-escrow (seller principal) (amount uint) (description (string-utf8 256)))
    (let (
        (escrow-id (var-get escrow-nonce))
        (buyer tx-sender)
    )
        ;; Validations
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (is-eq buyer seller)) ERR-NOT-AUTHORIZED)

        ;; Create escrow record
        (map-set escrows escrow-id {
            buyer: buyer,
            seller: seller,
            amount: amount,
            state: STATE-CREATED,
            buyer-confirmed: false,
            seller-confirmed: false,
            created-at: stacks-block-height,
            description: description
        })

        ;; Add to user escrow lists
        (add-escrow-to-user buyer escrow-id)
        (add-escrow-to-user seller escrow-id)

        ;; Increment nonce
        (var-set escrow-nonce (+ escrow-id u1))

        (ok escrow-id)
    )
)

;; Fund the escrow (buyer deposits funds)
(define-public (fund-escrow (escrow-id uint))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (buyer (get buyer escrow))
        (amount (get amount escrow))
    )
        ;; Validations
        (asserts! (is-eq tx-sender buyer) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get state escrow) STATE-CREATED) ERR-INVALID-STATE)

        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

        ;; Update state
        (map-set escrows escrow-id (merge escrow { state: STATE-FUNDED }))

        (ok true)
    )
)

;; Seller confirms delivery
(define-public (confirm-delivery (escrow-id uint))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (seller (get seller escrow))
    )
        ;; Validations
        (asserts! (is-eq tx-sender seller) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get state escrow) STATE-FUNDED) ERR-INVALID-STATE)

        ;; Update state to delivered
        (map-set escrows escrow-id (merge escrow {
            state: STATE-DELIVERED,
            seller-confirmed: true
        }))

        (ok true)
    )
)

;; Buyer confirms satisfaction
(define-public (confirm-satisfaction (escrow-id uint))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (amount (get amount escrow))
        (fee (calculate-fee amount))
        (seller-amount (- amount fee))
    )
        ;; Validations
        (asserts! (is-eq tx-sender buyer) ERR-NOT-AUTHORIZED)
        (asserts! (or (is-eq (get state escrow) STATE-FUNDED)
                      (is-eq (get state escrow) STATE-DELIVERED)) ERR-INVALID-STATE)

        ;; Transfer funds to seller (minus fee)
        (try! (as-contract (stx-transfer? seller-amount tx-sender seller)))

        ;; Transfer fee to contract owner
        (if (> fee u0)
            (try! (as-contract (stx-transfer? fee tx-sender CONTRACT-OWNER)))
            true
        )

        ;; Update state to completed
        (map-set escrows escrow-id (merge escrow {
            state: STATE-COMPLETED,
            buyer-confirmed: true
        }))

        (ok true)
    )
)

;; Cancel escrow (only if not yet funded or both parties agree)
(define-public (cancel-escrow (escrow-id uint))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (state (get state escrow))
        (amount (get amount escrow))
    )
        ;; Must be buyer or seller
        (asserts! (or (is-eq tx-sender buyer) (is-eq tx-sender seller)) ERR-NOT-AUTHORIZED)

        ;; Can only cancel if in CREATED or FUNDED state
        (asserts! (or (is-eq state STATE-CREATED) (is-eq state STATE-FUNDED)) ERR-CANNOT-CANCEL)

        ;; If funded, only buyer can cancel (refund)
        (if (is-eq state STATE-FUNDED)
            (begin
                (asserts! (is-eq tx-sender buyer) ERR-NOT-AUTHORIZED)
                (try! (as-contract (stx-transfer? amount tx-sender buyer)))
            )
            true
        )

        ;; Update state
        (map-set escrows escrow-id (merge escrow { state: STATE-CANCELLED }))

        (ok true)
    )
)

;; Raise a dispute
(define-public (raise-dispute (escrow-id uint) (reason (string-utf8 512)))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (state (get state escrow))
    )
        ;; Must be buyer or seller
        (asserts! (or (is-eq tx-sender buyer) (is-eq tx-sender seller)) ERR-NOT-AUTHORIZED)

        ;; Can only dispute if funded or delivered
        (asserts! (or (is-eq state STATE-FUNDED) (is-eq state STATE-DELIVERED)) ERR-INVALID-STATE)

        ;; Create dispute record
        (map-set disputes escrow-id {
            reason: reason,
            raised-by: tx-sender,
            resolved: false,
            resolution-note: u""
        })

        ;; Update escrow state
        (map-set escrows escrow-id (merge escrow { state: STATE-DISPUTED }))

        (ok true)
    )
)

;; Resolve dispute (only contract owner)
(define-public (resolve-dispute (escrow-id uint) (release-to-seller bool) (resolution-note (string-utf8 512)))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (dispute (unwrap! (map-get? disputes escrow-id) ERR-ESCROW-NOT-FOUND))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (amount (get amount escrow))
        (fee (calculate-fee amount))
    )
        ;; Only contract owner can resolve
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

        ;; Must be in disputed state
        (asserts! (is-eq (get state escrow) STATE-DISPUTED) ERR-INVALID-STATE)

        ;; Transfer funds based on resolution
        (if release-to-seller
            (begin
                (try! (as-contract (stx-transfer? (- amount fee) tx-sender seller)))
                (if (> fee u0)
                    (try! (as-contract (stx-transfer? fee tx-sender CONTRACT-OWNER)))
                    true
                )
            )
            (try! (as-contract (stx-transfer? amount tx-sender buyer)))
        )

        ;; Update dispute record
        (map-set disputes escrow-id (merge dispute {
            resolved: true,
            resolution-note: resolution-note
        }))

        ;; Update escrow state
        (map-set escrows escrow-id (merge escrow { state: STATE-RESOLVED }))

        (ok true)
    )
)

;; Update platform fee (only contract owner)
(define-public (set-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-fee u1000) ERR-INVALID-AMOUNT) ;; Max 10%
        (var-set platform-fee-rate new-fee)
        (ok true)
    )
)

;; read only functions

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
    (map-get? escrows escrow-id)
)

;; Get dispute details
(define-read-only (get-dispute (escrow-id uint))
    (map-get? disputes escrow-id)
)

;; Get user's escrows
(define-read-only (get-user-escrows (user principal))
    (default-to (list) (map-get? user-escrows user))
)

;; Get current escrow nonce
(define-read-only (get-escrow-count)
    (var-get escrow-nonce)
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
    (var-get platform-fee-rate)
)

;; Calculate fee for amount
(define-read-only (get-fee-amount (amount uint))
    (calculate-fee amount)
)

;; Check if user is party to escrow
(define-read-only (is-party-to-escrow (escrow-id uint) (user principal))
    (match (map-get? escrows escrow-id)
        escrow (or (is-eq user (get buyer escrow)) (is-eq user (get seller escrow)))
        false
    )
)

;; Get escrow state as string (for UI)
(define-read-only (get-state-name (state uint))
    (if (is-eq state STATE-CREATED) "created"
        (if (is-eq state STATE-FUNDED) "funded"
            (if (is-eq state STATE-DELIVERED) "delivered"
                (if (is-eq state STATE-COMPLETED) "completed"
                    (if (is-eq state STATE-CANCELLED) "cancelled"
                        (if (is-eq state STATE-DISPUTED) "disputed"
                            (if (is-eq state STATE-RESOLVED) "resolved"
                                "unknown")))))))
)
