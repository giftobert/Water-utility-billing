;; Water Billing Manager Smart Contract
;; Manages water consumption tracking, tiered rate billing, leak detection, and payment processing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-invalid-reading (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-service-inactive (err u107))
(define-constant err-invalid-tier (err u108))

;; Data Variables
(define-data-var next-account-id uint u1)
(define-data-var next-reading-id uint u1)
(define-data-var next-bill-id uint u1)
(define-data-var next-alert-id uint u1)
(define-data-var leak-threshold-percentage uint u150) ;; 150% of average

;; Data Maps
(define-map accounts
  { account-id: principal }
  {
    meter-id: (string-ascii 50),
    address: (string-utf8 200),
    registration-block: uint,
    service-active: bool,
    balance-due: uint,
    is-delinquent: bool,
    delinquent-since: (optional uint),
    average-consumption: uint
  }
)

(define-map meter-readings
  { reading-id: uint }
  {
    account-id: principal,
    reading-value: uint,
    reading-block: uint,
    previous-reading: uint,
    consumption: uint,
    validator: principal
  }
)

(define-map account-reading-index
  { account-id: principal, index: uint }
  { reading-id: uint }
)

(define-map account-reading-count
  { account-id: principal }
  { count: uint }
)

(define-map billing-records
  { bill-id: uint }
  {
    account-id: principal,
    billing-period-start: uint,
    billing-period-end: uint,
    consumption-gallons: uint,
    amount-due: uint,
    due-date: uint,
    paid: bool,
    payment-date: (optional uint)
  }
)

(define-map rate-tiers
  { tier-level: uint }
  {
    threshold-gallons: uint,
    rate-per-gallon: uint,
    tier-active: bool
  }
)

(define-map leak-alerts
  { alert-id: uint }
  {
    account-id: principal,
    alert-block: uint,
    consumption-amount: uint,
    expected-amount: uint,
    alert-acknowledged: bool,
    notes: (string-utf8 500)
  }
)

(define-map payment-history
  { account-id: principal, payment-index: uint }
  {
    amount: uint,
    payment-block: uint,
    bill-id: (optional uint)
  }
)

(define-map payment-count
  { account-id: principal }
  { count: uint }
)

(define-map authorized-validators
  { validator: principal }
  { authorized: bool }
)

;; Private Functions
(define-private (calculate-tiered-bill (consumption uint))
  (let
    (
      (tier1 (default-to { threshold-gallons: u5000, rate-per-gallon: u100, tier-active: true } 
                          (map-get? rate-tiers { tier-level: u1 })))
      (tier2 (default-to { threshold-gallons: u10000, rate-per-gallon: u150, tier-active: true } 
                          (map-get? rate-tiers { tier-level: u2 })))
      (tier3 (default-to { threshold-gallons: u999999999, rate-per-gallon: u200, tier-active: true } 
                          (map-get? rate-tiers { tier-level: u3 })))
    )
    (if (<= consumption (get threshold-gallons tier1))
      (* consumption (get rate-per-gallon tier1))
      (if (<= consumption (get threshold-gallons tier2))
        (+ (* (get threshold-gallons tier1) (get rate-per-gallon tier1))
           (* (- consumption (get threshold-gallons tier1)) (get rate-per-gallon tier2)))
        (+ (* (get threshold-gallons tier1) (get rate-per-gallon tier1))
           (* (- (get threshold-gallons tier2) (get threshold-gallons tier1)) (get rate-per-gallon tier2))
           (* (- consumption (get threshold-gallons tier2)) (get rate-per-gallon tier3)))
      )
    )
  )
)

(define-private (update-average-consumption (account principal) (new-consumption uint))
  (let
    (
      (account-data (unwrap! (map-get? accounts { account-id: account }) false))
      (current-avg (get average-consumption account-data))
      (new-avg (if (is-eq current-avg u0)
                 new-consumption
                 (/ (+ current-avg new-consumption) u2)))
    )
    (map-set accounts
      { account-id: account }
      (merge account-data { average-consumption: new-avg })
    )
    true
  )
)

;; Public Functions

;; Initialize default rate tiers (owner only)
(define-public (initialize-rate-tiers)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set rate-tiers { tier-level: u1 } 
      { threshold-gallons: u5000, rate-per-gallon: u100, tier-active: true })
    (map-set rate-tiers { tier-level: u2 } 
      { threshold-gallons: u10000, rate-per-gallon: u150, tier-active: true })
    (map-set rate-tiers { tier-level: u3 } 
      { threshold-gallons: u999999999, rate-per-gallon: u200, tier-active: true })
    (ok true)
  )
)

;; Register new customer account
(define-public (register-account (meter-id (string-ascii 50)) (address (string-utf8 200)))
  (let
    (
      (account-id tx-sender)
    )
    (asserts! (is-none (map-get? accounts { account-id: account-id })) err-already-exists)
    (map-set accounts
      { account-id: account-id }
      {
        meter-id: meter-id,
        address: address,
        registration-block: stacks-block-height,
        service-active: true,
        balance-due: u0,
        is-delinquent: false,
        delinquent-since: none,
        average-consumption: u0
      }
    )
    (map-set account-reading-count { account-id: account-id } { count: u0 })
    (map-set payment-count { account-id: account-id } { count: u0 })
    (ok account-id)
  )
)

;; Authorize validator (owner only)
(define-public (authorize-validator (validator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-validators { validator: validator } { authorized: true })
    (ok true)
  )
)

;; Submit meter reading (authorized validators only)
(define-public (submit-reading (account principal) (reading-value uint))
  (let
    (
      (reading-id (var-get next-reading-id))
      (account-data (unwrap! (map-get? accounts { account-id: account }) err-not-found))
      (validator-auth (default-to { authorized: false } 
                                   (map-get? authorized-validators { validator: tx-sender })))
      (reading-count-data (unwrap! (map-get? account-reading-count { account-id: account }) err-not-found))
      (current-count (get count reading-count-data))
      (previous-reading-data (if (> current-count u0)
                               (map-get? account-reading-index 
                                        { account-id: account, index: (- current-count u1) })
                               none))
      (previous-reading-id (match previous-reading-data
                             data (some (get reading-id data))
                             none))
      (previous-reading-value (match previous-reading-id
                                pid (get reading-value 
                                        (unwrap! (map-get? meter-readings { reading-id: pid }) err-not-found))
                                u0))
      (consumption (if (>= reading-value previous-reading-value)
                     (- reading-value previous-reading-value)
                     u0))
    )
    (asserts! (get service-active account-data) err-service-inactive)
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (get authorized validator-auth)) err-unauthorized)
    (asserts! (> reading-value u0) err-invalid-reading)
    
    ;; Store reading
    (map-set meter-readings
      { reading-id: reading-id }
      {
        account-id: account,
        reading-value: reading-value,
        reading-block: stacks-block-height,
        previous-reading: previous-reading-value,
        consumption: consumption,
        validator: tx-sender
      }
    )
    
    ;; Update index
    (map-set account-reading-index
      { account-id: account, index: current-count }
      { reading-id: reading-id }
    )
    
    ;; Update count
    (map-set account-reading-count
      { account-id: account }
      { count: (+ current-count u1) }
    )
    
    ;; Update average consumption
    (if (> consumption u0)
      (update-average-consumption account consumption)
      true
    )
    
    ;; Check for potential leak
    (begin
      (if (and (> consumption u0) (> (get average-consumption account-data) u0))
        (if (> consumption (/ (* (get average-consumption account-data) (var-get leak-threshold-percentage)) u100))
          (begin (unwrap-panic (generate-leak-alert account consumption (get average-consumption account-data))) true)
          true
        )
        true
      )
      true
    )
    
    (var-set next-reading-id (+ reading-id u1))
    (ok reading-id)
  )
)

;; Calculate and create bill
(define-public (calculate-bill (account principal) (period-start uint) (period-end uint) (consumption uint))
  (let
    (
      (bill-id (var-get next-bill-id))
      (account-data (unwrap! (map-get? accounts { account-id: account }) err-not-found))
      (amount (calculate-tiered-bill consumption))
      (due-date (+ stacks-block-height u1440)) ;; ~10 days
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get service-active account-data) err-service-inactive)
    (asserts! (> consumption u0) err-invalid-amount)
    
    (map-set billing-records
      { bill-id: bill-id }
      {
        account-id: account,
        billing-period-start: period-start,
        billing-period-end: period-end,
        consumption-gallons: consumption,
        amount-due: amount,
        due-date: due-date,
        paid: false,
        payment-date: none
      }
    )
    
    ;; Update account balance
    (map-set accounts
      { account-id: account }
      (merge account-data { balance-due: (+ (get balance-due account-data) amount) })
    )
    
    (var-set next-bill-id (+ bill-id u1))
    (ok bill-id)
  )
)

;; Process payment
(define-public (process-payment (amount uint))
  (let
    (
      (account-id tx-sender)
      (account-data (unwrap! (map-get? accounts { account-id: account-id }) err-not-found))
      (current-balance (get balance-due account-data))
      (payment-count-data (unwrap! (map-get? payment-count { account-id: account-id }) err-not-found))
      (current-payment-count (get count payment-count-data))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount current-balance) err-invalid-amount)
    
    ;; Record payment
    (map-set payment-history
      { account-id: account-id, payment-index: current-payment-count }
      {
        amount: amount,
        payment-block: stacks-block-height,
        bill-id: none
      }
    )
    
    ;; Update payment count
    (map-set payment-count
      { account-id: account-id }
      { count: (+ current-payment-count u1) }
    )
    
    ;; Update balance
    (let
      (
        (new-balance (- current-balance amount))
      )
      (map-set accounts
        { account-id: account-id }
        (merge account-data 
          { 
            balance-due: new-balance,
            is-delinquent: false,
            delinquent-since: none
          }
        )
      )
    )
    
    (ok true)
  )
)

;; Generate leak alert
(define-public (generate-leak-alert (account principal) (consumption uint) (expected uint))
  (let
    (
      (alert-id (var-get next-alert-id))
      (account-data (unwrap! (map-get? accounts { account-id: account }) err-not-found))
    )
    (map-set leak-alerts
      { alert-id: alert-id }
      {
        account-id: account,
        alert-block: stacks-block-height,
        consumption-amount: consumption,
        expected-amount: expected,
        alert-acknowledged: false,
        notes: u"Unusual consumption detected - possible leak"
      }
    )
    
    (var-set next-alert-id (+ alert-id u1))
    (ok alert-id)
  )
)

;; Mark account as delinquent (owner only)
(define-public (mark-delinquent (account principal))
  (let
    (
      (account-data (unwrap! (map-get? accounts { account-id: account }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> (get balance-due account-data) u0) err-invalid-amount)
    
    (map-set accounts
      { account-id: account }
      (merge account-data 
        { 
          is-delinquent: true,
          delinquent-since: (some stacks-block-height),
          service-active: false
        }
      )
    )
    (ok true)
  )
)

;; Restore service after payment (owner only)
(define-public (restore-service (account principal))
  (let
    (
      (account-data (unwrap! (map-get? accounts { account-id: account }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get balance-due account-data) u0) err-insufficient-balance)
    
    (map-set accounts
      { account-id: account }
      (merge account-data 
        { 
          service-active: true,
          is-delinquent: false,
          delinquent-since: none
        }
      )
    )
    (ok true)
  )
)

;; Update rate tier (owner only)
(define-public (update-rate-tier (tier-level uint) (threshold uint) (rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= tier-level u1) (<= tier-level u3)) err-invalid-tier)
    (asserts! (> threshold u0) err-invalid-amount)
    (asserts! (> rate u0) err-invalid-amount)
    
    (map-set rate-tiers
      { tier-level: tier-level }
      { threshold-gallons: threshold, rate-per-gallon: rate, tier-active: true }
    )
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-account-info (account principal))
  (ok (map-get? accounts { account-id: account }))
)

(define-read-only (get-reading (reading-id uint))
  (ok (map-get? meter-readings { reading-id: reading-id }))
)

(define-read-only (get-bill (bill-id uint))
  (ok (map-get? billing-records { bill-id: bill-id }))
)

(define-read-only (get-current-balance (account principal))
  (match (map-get? accounts { account-id: account })
    account-data (ok (get balance-due account-data))
    err-not-found
  )
)

(define-read-only (get-rate-tier (tier-level uint))
  (ok (map-get? rate-tiers { tier-level: tier-level }))
)

(define-read-only (is-delinquent (account principal))
  (match (map-get? accounts { account-id: account })
    account-data (ok (get is-delinquent account-data))
    err-not-found
  )
)

(define-read-only (get-leak-alert (alert-id uint))
  (ok (map-get? leak-alerts { alert-id: alert-id }))
)

(define-read-only (get-account-reading-count (account principal))
  (match (map-get? account-reading-count { account-id: account })
    data (ok (get count data))
    err-not-found
  )
)

(define-read-only (get-payment-history (account principal) (payment-index uint))
  (ok (map-get? payment-history { account-id: account, payment-index: payment-index }))
)

;; title: water-billing-manager
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

