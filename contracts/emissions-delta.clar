;; title: emissions-delta
;; version: 1.0.0
;; summary: Calculates CO2e saved per tonne-km shifted
;; description: Computes emission reductions based on verified shipment data and established emission factors

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-mode (err u201))
(define-constant err-calculation-not-found (err u202))
(define-constant err-invalid-emission-factor (err u203))
(define-constant err-zero-tonne-km (err u204))

;; transport mode constants
(define-constant mode-road u1)
(define-constant mode-rail u2)
(define-constant mode-water u3)

;; emission factors in grams CO2e per tonne-km (multiplied by 1000 for precision)
;; based on industry averages
(define-constant emission-factor-road u62000) ;; 62g CO2e per tonne-km
(define-constant emission-factor-rail u22000) ;; 22g CO2e per tonne-km
(define-constant emission-factor-water u15000) ;; 15g CO2e per tonne-km

;; data vars
(define-data-var calculation-counter uint u0)
(define-data-var total-co2e-saved uint u0)

;; data maps

;; stores emission calculations for each shipment
(define-map emission-calculations
  uint ;; calculation-id
  {
    shipper: principal,
    transport-mode: uint,
    tonne-km: uint,
    baseline-emissions: uint, ;; CO2e if shipped by road
    actual-emissions: uint, ;; CO2e for actual mode
    emissions-saved: uint, ;; difference
    timestamp: uint,
    verified: bool
  }
)

;; tracks calculations by shipper
(define-map shipper-calculations principal (list 200 uint))

;; tracks cumulative savings per shipper
(define-map shipper-savings
  principal
  {
    total-calculations: uint,
    total-tonne-km-shifted: uint,
    total-co2e-saved: uint,
    rail-savings: uint,
    water-savings: uint
  }
)

;; custom emission factors (if updated by owner)
(define-map custom-emission-factors uint uint)

;; public functions

;; calculate emissions for a shipment
(define-public (calculate-emissions
  (shipper principal)
  (transport-mode uint)
  (tonne-km uint)
)
  (let
    (
      (calculation-id (+ (var-get calculation-counter) u1))
      (emission-factor (get-emission-factor transport-mode))
      (baseline-factor emission-factor-road)
      (actual-emissions (/ (* tonne-km emission-factor) u1000))
      (baseline-emissions (/ (* tonne-km baseline-factor) u1000))
      (emissions-saved (if (< actual-emissions baseline-emissions)
                          (- baseline-emissions actual-emissions)
                          u0))
      (current-calcs (default-to (list) (map-get? shipper-calculations shipper)))
      (current-savings (default-to
        { total-calculations: u0, total-tonne-km-shifted: u0, total-co2e-saved: u0, rail-savings: u0, water-savings: u0 }
        (map-get? shipper-savings shipper)
      ))
    )
    
    ;; validate inputs
    (asserts! (or (is-eq transport-mode mode-road)
                  (or (is-eq transport-mode mode-rail)
                      (is-eq transport-mode mode-water)))
              err-invalid-mode)
    (asserts! (> tonne-km u0) err-zero-tonne-km)
    
    ;; store calculation
    (map-set emission-calculations calculation-id
      {
        shipper: shipper,
        transport-mode: transport-mode,
        tonne-km: tonne-km,
        baseline-emissions: baseline-emissions,
        actual-emissions: actual-emissions,
        emissions-saved: emissions-saved,
        timestamp: stacks-block-height,
        verified: true
      }
    )
    
    ;; update shipper calculations list
    (map-set shipper-calculations shipper 
      (unwrap-panic (as-max-len? (append current-calcs calculation-id) u200)))
    
    ;; update shipper savings
    (map-set shipper-savings shipper
      {
        total-calculations: (+ (get total-calculations current-savings) u1),
        total-tonne-km-shifted: (+ (get total-tonne-km-shifted current-savings) 
                                   (if (is-eq transport-mode mode-road) u0 tonne-km)),
        total-co2e-saved: (+ (get total-co2e-saved current-savings) emissions-saved),
        rail-savings: (if (is-eq transport-mode mode-rail)
                         (+ (get rail-savings current-savings) emissions-saved)
                         (get rail-savings current-savings)),
        water-savings: (if (is-eq transport-mode mode-water)
                          (+ (get water-savings current-savings) emissions-saved)
                          (get water-savings current-savings))
      }
    )
    
    ;; update global counters
    (var-set calculation-counter calculation-id)
    (var-set total-co2e-saved (+ (var-get total-co2e-saved) emissions-saved))
    
    (ok {
      calculation-id: calculation-id,
      emissions-saved: emissions-saved,
      baseline-emissions: baseline-emissions,
      actual-emissions: actual-emissions
    })
  )
)

;; set custom emission factor for a mode (owner only)
(define-public (set-emission-factor (mode uint) (factor uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (or (is-eq mode mode-road)
                  (or (is-eq mode mode-rail)
                      (is-eq mode mode-water)))
              err-invalid-mode)
    (asserts! (> factor u0) err-invalid-emission-factor)
    (ok (map-set custom-emission-factors mode factor))
  )
)

;; read only functions

;; get emission factor for a mode (checks custom first, then defaults)
(define-read-only (get-emission-factor (mode uint))
  (match (map-get? custom-emission-factors mode)
    custom-factor custom-factor
    (if (is-eq mode mode-road)
        emission-factor-road
        (if (is-eq mode mode-rail)
            emission-factor-rail
            (if (is-eq mode mode-water)
                emission-factor-water
                u0)))
  )
)

;; get calculation details
(define-read-only (get-calculation (calculation-id uint))
  (map-get? emission-calculations calculation-id)
)

;; get shipper savings summary
(define-read-only (get-shipper-savings (shipper principal))
  (map-get? shipper-savings shipper)
)

;; get shipper's calculation list
(define-read-only (get-shipper-calculations (shipper principal))
  (map-get? shipper-calculations shipper)
)

;; get total calculations
(define-read-only (get-total-calculations)
  (var-get calculation-counter)
)

;; get total CO2e saved across all shipments
(define-read-only (get-total-co2e-saved)
  (var-get total-co2e-saved)
)

;; calculate potential savings for a hypothetical shipment
(define-read-only (calculate-potential-savings
  (from-mode uint)
  (to-mode uint)
  (tonne-km uint)
)
  (let
    (
      (from-factor (get-emission-factor from-mode))
      (to-factor (get-emission-factor to-mode))
      (from-emissions (/ (* tonne-km from-factor) u1000))
      (to-emissions (/ (* tonne-km to-factor) u1000))
    )
    (if (< to-emissions from-emissions)
        (some (- from-emissions to-emissions))
        (some u0))
  )
)

;; get contract owner
(define-read-only (get-contract-owner)
  contract-owner
)

