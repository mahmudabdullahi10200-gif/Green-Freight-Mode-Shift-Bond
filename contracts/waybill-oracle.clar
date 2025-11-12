;; title: waybill-oracle
;; version: 1.0.0
;; summary: EDI/waybill attestations of shipment legs and modes
;; description: Records and validates freight shipment data including transport modes, distances, and cargo weights

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-invalid-mode (err u102))
(define-constant err-shipment-exists (err u103))
(define-constant err-shipment-not-found (err u104))
(define-constant err-invalid-weight (err u105))
(define-constant err-invalid-distance (err u106))

;; transport mode constants
(define-constant mode-road u1)
(define-constant mode-rail u2)
(define-constant mode-water u3)

;; data vars
(define-data-var shipment-counter uint u0)
(define-data-var total-tonne-km uint u0)

;; data maps
;; tracks authorized oracles who can submit waybill data
(define-map authorized-oracles principal bool)

;; stores shipment details
(define-map shipments
  uint
  {
    shipper: principal,
    origin: (string-ascii 50),
    destination: (string-ascii 50),
    transport-mode: uint,
    weight-tonnes: uint,
    distance-km: uint,
    tonne-km: uint,
    waybill-hash: (buff 32),
    timestamp: uint,
    oracle: principal,
    verified: bool
  }
)

;; tracks shipments by shipper
(define-map shipper-shipments principal (list 200 uint))

;; tracks cumulative stats per shipper
(define-map shipper-stats
  principal
  {
    total-shipments: uint,
    total-tonne-km: uint,
    rail-tonne-km: uint,
    water-tonne-km: uint,
    road-tonne-km: uint
  }
)

;; public functions

;; authorize a new oracle
(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-oracles oracle true))
  )
)

;; revoke oracle authorization
(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-oracles oracle false))
  )
)

;; submit a new shipment record
(define-public (submit-shipment
  (shipper principal)
  (origin (string-ascii 50))
  (destination (string-ascii 50))
  (transport-mode uint)
  (weight-tonnes uint)
  (distance-km uint)
  (waybill-hash (buff 32))
)
  (let
    (
      (shipment-id (+ (var-get shipment-counter) u1))
      (calculated-tonne-km (* weight-tonnes distance-km))
      (current-shipments (default-to (list) (map-get? shipper-shipments shipper)))
      (current-stats (default-to
        { total-shipments: u0, total-tonne-km: u0, rail-tonne-km: u0, water-tonne-km: u0, road-tonne-km: u0 }
        (map-get? shipper-stats shipper)
      ))
    )
    ;; validate oracle authorization
    (asserts! (default-to false (map-get? authorized-oracles tx-sender)) err-unauthorized)
    
    ;; validate transport mode
    (asserts! (or (is-eq transport-mode mode-road)
                  (or (is-eq transport-mode mode-rail)
                      (is-eq transport-mode mode-water)))
              err-invalid-mode)
    
    ;; validate weight and distance
    (asserts! (> weight-tonnes u0) err-invalid-weight)
    (asserts! (> distance-km u0) err-invalid-distance)
    
    ;; store shipment
    (map-set shipments shipment-id
      {
        shipper: shipper,
        origin: origin,
        destination: destination,
        transport-mode: transport-mode,
        weight-tonnes: weight-tonnes,
        distance-km: distance-km,
        tonne-km: calculated-tonne-km,
        waybill-hash: waybill-hash,
        timestamp: stacks-block-height,
        oracle: tx-sender,
        verified: true
      }
    )
    
    ;; update shipper shipments list
    (map-set shipper-shipments shipper (unwrap-panic (as-max-len? (append current-shipments shipment-id) u200)))
    
    ;; update shipper stats
    (map-set shipper-stats shipper
      {
        total-shipments: (+ (get total-shipments current-stats) u1),
        total-tonne-km: (+ (get total-tonne-km current-stats) calculated-tonne-km),
        rail-tonne-km: (if (is-eq transport-mode mode-rail)
                          (+ (get rail-tonne-km current-stats) calculated-tonne-km)
                          (get rail-tonne-km current-stats)),
        water-tonne-km: (if (is-eq transport-mode mode-water)
                           (+ (get water-tonne-km current-stats) calculated-tonne-km)
                           (get water-tonne-km current-stats)),
        road-tonne-km: (if (is-eq transport-mode mode-road)
                          (+ (get road-tonne-km current-stats) calculated-tonne-km)
                          (get road-tonne-km current-stats))
      }
    )
    
    ;; update global counters
    (var-set shipment-counter shipment-id)
    (var-set total-tonne-km (+ (var-get total-tonne-km) calculated-tonne-km))
    
    (ok shipment-id)
  )
)

;; read only functions

;; check if an oracle is authorized
(define-read-only (is-authorized-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

;; get shipment details
(define-read-only (get-shipment (shipment-id uint))
  (map-get? shipments shipment-id)
)

;; get shipper statistics
(define-read-only (get-shipper-stats (shipper principal))
  (map-get? shipper-stats shipper)
)

;; get shipper's shipment list
(define-read-only (get-shipper-shipments (shipper principal))
  (map-get? shipper-shipments shipper)
)

;; get total shipments count
(define-read-only (get-total-shipments)
  (var-get shipment-counter)
)

;; get total tonne-kilometers tracked
(define-read-only (get-total-tonne-km)
  (var-get total-tonne-km)
)

;; get contract owner
(define-read-only (get-contract-owner)
  contract-owner
)

