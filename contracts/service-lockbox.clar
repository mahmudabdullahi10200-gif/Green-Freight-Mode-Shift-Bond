;; title: service-lockbox
;; version: 1.0.0
;; summary: Shipper green-premium revenues swept to bondholders
;; description: Collects green premiums from shippers and distributes payments to bondholders based on verified emission reductions

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-unauthorized (err u301))
(define-constant err-insufficient-balance (err u302))
(define-constant err-bondholder-exists (err u303))
(define-constant err-bondholder-not-found (err u304))
(define-constant err-invalid-amount (err u305))
(define-constant err-zero-shares (err u306))
(define-constant err-no-distributions (err u307))
(define-constant err-distribution-failed (err u308))

;; minimum deposit amount in microSTX (0.1 STX)
(define-constant min-deposit u100000)

;; data vars
(define-data-var total-deposits uint u0)
(define-data-var total-distributions uint u0)
(define-data-var total-bondholders uint u0)
(define-data-var total-shares uint u0)
(define-data-var distribution-counter uint u0)

;; data maps

;; tracks bondholder information
(define-map bondholders
  principal
  {
    shares: uint,
    total-received: uint,
    joined-at: uint,
    active: bool
  }
)

;; list of all bondholders for distribution
(define-map bondholder-list uint principal)

;; tracks shipper deposits
(define-map shipper-deposits
  principal
  {
    total-deposited: uint,
    deposit-count: uint,
    last-deposit: uint
  }
)

;; tracks distribution events
(define-map distributions
  uint
  {
    total-amount: uint,
    per-share-amount: uint,
    timestamp: uint,
    bondholders-paid: uint
  }
)

;; tracks deposit transactions
(define-map deposit-transactions
  uint
  {
    shipper: principal,
    amount: uint,
    timestamp: uint,
    tonne-km: uint
  }
)

(define-data-var deposit-counter uint u0)

;; public functions

;; register as a bondholder with share allocation
(define-public (register-bondholder (shares uint))
  (let
    (
      (bondholder tx-sender)
      (current-id (var-get total-bondholders))
    )
    ;; validate
    (asserts! (is-none (map-get? bondholders bondholder)) err-bondholder-exists)
    (asserts! (> shares u0) err-zero-shares)
    
    ;; register bondholder
    (map-set bondholders bondholder
      {
        shares: shares,
        total-received: u0,
        joined-at: stacks-block-height,
        active: true
      }
    )
    
    ;; add to list
    (map-set bondholder-list current-id bondholder)
    
    ;; update counters
    (var-set total-bondholders (+ current-id u1))
    (var-set total-shares (+ (var-get total-shares) shares))
    
    (ok true)
  )
)

;; shipper deposits green premium
(define-public (deposit-premium (tonne-km-shifted uint))
  (let
    (
      (amount (stx-get-balance tx-sender))
      (shipper tx-sender)
      (deposit-id (+ (var-get deposit-counter) u1))
      (current-deposits (default-to
        { total-deposited: u0, deposit-count: u0, last-deposit: u0 }
        (map-get? shipper-deposits shipper)
      ))
    )
    ;; validate
    (asserts! (>= amount min-deposit) err-invalid-amount)
    
    ;; transfer funds to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; record transaction
    (map-set deposit-transactions deposit-id
      {
        shipper: shipper,
        amount: amount,
        timestamp: stacks-block-height,
        tonne-km: tonne-km-shifted
      }
    )
    
    ;; update shipper stats
    (map-set shipper-deposits shipper
      {
        total-deposited: (+ (get total-deposited current-deposits) amount),
        deposit-count: (+ (get deposit-count current-deposits) u1),
        last-deposit: stacks-block-height
      }
    )
    
    ;; update counters
    (var-set deposit-counter deposit-id)
    (var-set total-deposits (+ (var-get total-deposits) amount))
    
    (ok deposit-id)
  )
)

;; distribute funds to bondholders (owner or automated)
(define-public (distribute-to-bondholders (amount uint))
  (let
    (
      (distribution-id (+ (var-get distribution-counter) u1))
      (total-shs (var-get total-shares))
      (per-share (if (> total-shs u0) (/ amount total-shs) u0))
    )
    ;; validate
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> total-shs u0) err-zero-shares)
    (asserts! (>= (stx-get-balance (as-contract tx-sender)) amount) err-insufficient-balance)
    
    ;; record distribution
    (map-set distributions distribution-id
      {
        total-amount: amount,
        per-share-amount: per-share,
        timestamp: stacks-block-height,
        bondholders-paid: (var-get total-bondholders)
      }
    )
    
    ;; update counters
    (var-set distribution-counter distribution-id)
    (var-set total-distributions (+ (var-get total-distributions) amount))
    
    (ok distribution-id)
  )
)

;; bondholder claims their share from a distribution
(define-public (claim-distribution (distribution-id uint))
  (let
    (
      (bondholder tx-sender)
      (bondholder-data (unwrap! (map-get? bondholders bondholder) err-bondholder-not-found))
      (distribution (unwrap! (map-get? distributions distribution-id) err-no-distributions))
      (bondholder-shares (get shares bondholder-data))
      (per-share-amt (get per-share-amount distribution))
      (payout (* bondholder-shares per-share-amt))
    )
    ;; validate
    (asserts! (get active bondholder-data) err-unauthorized)
    (asserts! (> payout u0) err-invalid-amount)
    
    ;; transfer payout
    (try! (as-contract (stx-transfer? payout tx-sender bondholder)))
    
    ;; update bondholder stats
    (map-set bondholders bondholder
      (merge bondholder-data { total-received: (+ (get total-received bondholder-data) payout) })
    )
    
    (ok payout)
  )
)

;; deactivate bondholder (owner only)
(define-public (deactivate-bondholder (bondholder principal))
  (let
    (
      (bondholder-data (unwrap! (map-get? bondholders bondholder) err-bondholder-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set bondholders bondholder
      (merge bondholder-data { active: false })
    )
    
    (ok true)
  )
)

;; read only functions

;; get bondholder info
(define-read-only (get-bondholder (bondholder principal))
  (map-get? bondholders bondholder)
)

;; get bondholder at index
(define-read-only (get-bondholder-at-index (index uint))
  (map-get? bondholder-list index)
)

;; get shipper deposit stats
(define-read-only (get-shipper-deposits (shipper principal))
  (map-get? shipper-deposits shipper)
)

;; get distribution details
(define-read-only (get-distribution (distribution-id uint))
  (map-get? distributions distribution-id)
)

;; get deposit transaction
(define-read-only (get-deposit-transaction (deposit-id uint))
  (map-get? deposit-transactions deposit-id)
)

;; get total deposits
(define-read-only (get-total-deposits)
  (var-get total-deposits)
)

;; get total distributions
(define-read-only (get-total-distributions)
  (var-get total-distributions)
)

;; get total bondholders
(define-read-only (get-total-bondholders)
  (var-get total-bondholders)
)

;; get total shares
(define-read-only (get-total-shares)
  (var-get total-shares)
)

;; get contract balance
(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

;; get contract owner
(define-read-only (get-contract-owner)
  contract-owner
)

