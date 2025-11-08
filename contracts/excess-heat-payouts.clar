;; Excess Heat Payouts Contract
;; Purpose: Tiered payouts for duration-intensity of heat events
;; Manages parametric insurance policies and automated claim processing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-authorized (err u301))
(define-constant err-invalid-data (err u302))
(define-constant err-no-policy (err u303))
(define-constant err-insufficient-funds (err u304))
(define-constant err-policy-expired (err u305))
(define-constant err-policy-exists (err u306))
(define-constant err-claim-exists (err u307))
(define-constant err-invalid-tier (err u308))
(define-constant err-transfer-failed (err u309))

;; Payout tier thresholds (intensity scores)
(define-constant tier-1-threshold u100)    ;; Low severity
(define-constant tier-2-threshold u300)    ;; Moderate severity
(define-constant tier-3-threshold u600)    ;; High severity
(define-constant tier-4-threshold u1000)   ;; Extreme severity

;; Payout multipliers (applied to coverage amount, in basis points)
(define-constant tier-1-multiplier u2500)  ;; 25%
(define-constant tier-2-multiplier u5000)  ;; 50%
(define-constant tier-3-multiplier u7500)  ;; 75%
(define-constant tier-4-multiplier u10000) ;; 100%

;; Data Variables
(define-data-var policy-count uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var total-payouts-distributed uint u0)
(define-data-var claim-count uint u0)

;; Data Maps

;; Insurance policies
(define-map policies
  { policy-holder: principal, policy-id: uint }
  {
    location: (string-ascii 64),
    coverage-amount: uint,        ;; In microSTX
    premium-paid: uint,
    start-timestamp: uint,
    end-timestamp: uint,
    min-trigger-intensity: uint,  ;; Minimum intensity to trigger payout
    status: (string-ascii 20),    ;; "active", "expired", "claimed"
    created-at: uint
  }
)

;; Policy holder registry
(define-map policy-holder-count principal uint)

;; Claims tracking
(define-map claims
  { policy-holder: principal, policy-id: uint, claim-id: uint }
  {
    heat-event-id: uint,
    intensity-score: uint,
    payout-tier: uint,
    payout-amount: uint,
    claimed-at: uint,
    processed: bool,
    paid-at: uint
  }
)

;; Claim count per policy
(define-map policy-claim-count { policy-holder: principal, policy-id: uint } uint)

;; Pool funds tracking
(define-map pool-balance (string-ascii 20) uint)

;; Authorized claim processors
(define-map authorized-processors principal bool)

;; Initialize
(map-set authorized-processors contract-owner true)
(map-set pool-balance "reserve" u0)

;; Public Functions

;; Add claim processor
(define-public (add-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-processors processor true)
    (ok true)
  )
)

;; Create insurance policy
(define-public (create-policy
  (location (string-ascii 64))
  (coverage-amount uint)
  (premium-amount uint)
  (duration-days uint)
  (min-trigger-intensity uint)
)
  (let
    (
      (holder-count (default-to u0 (map-get? policy-holder-count tx-sender)))
      (new-policy-id (+ holder-count u1))
      (end-time (+ stacks-block-height (* duration-days u144)))  ;; ~144 blocks per day
    )
    (asserts! (> coverage-amount u0) err-invalid-data)
    (asserts! (> premium-amount u0) err-invalid-data)
    (asserts! (> duration-days u0) err-invalid-data)
    
    ;; Transfer premium to contract
    (try! (stx-transfer? premium-amount tx-sender (as-contract tx-sender)))
    
    ;; Create policy
    (map-set policies
      { policy-holder: tx-sender, policy-id: new-policy-id }
      {
        location: location,
        coverage-amount: coverage-amount,
        premium-paid: premium-amount,
        start-timestamp: stacks-block-height,
        end-timestamp: end-time,
        min-trigger-intensity: min-trigger-intensity,
        status: "active",
        created-at: stacks-block-height
      }
    )
    
    (map-set policy-holder-count tx-sender new-policy-id)
    (var-set policy-count (+ (var-get policy-count) u1))
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium-amount))
    
    ;; Add to reserve pool
    (map-set pool-balance "reserve" 
      (+ (default-to u0 (map-get? pool-balance "reserve")) premium-amount)
    )
    
    (ok new-policy-id)
  )
)

;; Process claim for heat event
(define-public (process-claim
  (policy-holder principal)
  (policy-id uint)
  (heat-event-id uint)
  (intensity-score uint)
)
  (let
    (
      (policy (unwrap! (map-get? policies { policy-holder: policy-holder, policy-id: policy-id }) err-no-policy))
      (claim-id (+ (default-to u0 (map-get? policy-claim-count { policy-holder: policy-holder, policy-id: policy-id })) u1))
      (payout-tier (determine-payout-tier intensity-score))
      (payout-amount (calculate-payout (get coverage-amount policy) payout-tier))
    )
    (asserts! (is-processor tx-sender) err-not-authorized)
    (asserts! (is-eq (get status policy) "active") err-policy-expired)
    (asserts! (>= intensity-score (get min-trigger-intensity policy)) err-invalid-data)
    (asserts! (<= stacks-block-height (get end-timestamp policy)) err-policy-expired)
    
    ;; Check pool has sufficient funds
    (asserts! (>= (default-to u0 (map-get? pool-balance "reserve")) payout-amount) err-insufficient-funds)
    
    ;; Create claim record
    (map-set claims
      { policy-holder: policy-holder, policy-id: policy-id, claim-id: claim-id }
      {
        heat-event-id: heat-event-id,
        intensity-score: intensity-score,
        payout-tier: payout-tier,
        payout-amount: payout-amount,
        claimed-at: stacks-block-height,
        processed: false,
        paid-at: u0
      }
    )
    
    (map-set policy-claim-count { policy-holder: policy-holder, policy-id: policy-id } claim-id)
    (var-set claim-count (+ (var-get claim-count) u1))
    
    (ok claim-id)
  )
)

;; Execute payout
(define-public (execute-payout
  (policy-holder principal)
  (policy-id uint)
  (claim-id uint)
)
  (let
    (
      (claim (unwrap! (map-get? claims { policy-holder: policy-holder, policy-id: policy-id, claim-id: claim-id }) err-no-policy))
      (payout-amount (get payout-amount claim))
    )
    (asserts! (is-processor tx-sender) err-not-authorized)
    (asserts! (not (get processed claim)) err-claim-exists)
    
    ;; Transfer payout from contract to policy holder
    (try! (as-contract (stx-transfer? payout-amount tx-sender policy-holder)))
    
    ;; Update claim as processed
    (map-set claims
      { policy-holder: policy-holder, policy-id: policy-id, claim-id: claim-id }
      (merge claim { processed: true, paid-at: stacks-block-height })
    )
    
    ;; Update pool balance
    (map-set pool-balance "reserve"
      (- (default-to u0 (map-get? pool-balance "reserve")) payout-amount)
    )
    
    (var-set total-payouts-distributed (+ (var-get total-payouts-distributed) payout-amount))
    
    (ok payout-amount)
  )
)

;; Update policy status
(define-public (update-policy-status
  (policy-holder principal)
  (policy-id uint)
  (new-status (string-ascii 20))
)
  (let
    (
      (policy (unwrap! (map-get? policies { policy-holder: policy-holder, policy-id: policy-id }) err-no-policy))
    )
    (asserts! (is-processor tx-sender) err-not-authorized)
    (map-set policies
      { policy-holder: policy-holder, policy-id: policy-id }
      (merge policy { status: new-status })
    )
    (ok true)
  )
)

;; Deposit funds to reserve pool (owner only)
(define-public (deposit-to-reserve (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set pool-balance "reserve"
      (+ (default-to u0 (map-get? pool-balance "reserve")) amount)
    )
    (ok true)
  )
)

;; Read-only Functions

;; Check if processor is authorized
(define-read-only (is-processor (processor principal))
  (default-to false (map-get? authorized-processors processor))
)

;; Get policy details
(define-read-only (get-policy (policy-holder principal) (policy-id uint))
  (map-get? policies { policy-holder: policy-holder, policy-id: policy-id })
)

;; Get claim details
(define-read-only (get-claim (policy-holder principal) (policy-id uint) (claim-id uint))
  (map-get? claims { policy-holder: policy-holder, policy-id: policy-id, claim-id: claim-id })
)

;; Get policy count for holder
(define-read-only (get-holder-policy-count (holder principal))
  (ok (default-to u0 (map-get? policy-holder-count holder)))
)

;; Get claim count for policy
(define-read-only (get-policy-claim-count-read (policy-holder principal) (policy-id uint))
  (ok (default-to u0 (map-get? policy-claim-count { policy-holder: policy-holder, policy-id: policy-id })))
)

;; Get total policy count
(define-read-only (get-total-policy-count)
  (ok (var-get policy-count))
)

;; Get total premiums collected
(define-read-only (get-total-premiums)
  (ok (var-get total-premiums-collected))
)

;; Get total payouts distributed
(define-read-only (get-total-payouts)
  (ok (var-get total-payouts-distributed))
)

;; Get reserve balance
(define-read-only (get-reserve-balance)
  (ok (default-to u0 (map-get? pool-balance "reserve")))
)

;; Get total claim count
(define-read-only (get-total-claim-count)
  (ok (var-get claim-count))
)

;; Calculate potential payout for intensity
(define-read-only (calculate-potential-payout (coverage-amount uint) (intensity-score uint))
  (let
    (
      (tier (determine-payout-tier intensity-score))
    )
    (ok (calculate-payout coverage-amount tier))
  )
)

;; Private Functions

;; Determine payout tier based on intensity score
(define-private (determine-payout-tier (intensity uint))
  (if (>= intensity tier-4-threshold)
    u4
    (if (>= intensity tier-3-threshold)
      u3
      (if (>= intensity tier-2-threshold)
        u2
        (if (>= intensity tier-1-threshold)
          u1
          u0
        )
      )
    )
  )
)

;; Calculate payout amount based on coverage and tier
(define-private (calculate-payout (coverage uint) (tier uint))
  (let
    (
      (multiplier (get-tier-multiplier tier))
    )
    (/ (* coverage multiplier) u10000)
  )
)

;; Get multiplier for tier
(define-private (get-tier-multiplier (tier uint))
  (if (is-eq tier u4)
    tier-4-multiplier
    (if (is-eq tier u3)
      tier-3-multiplier
      (if (is-eq tier u2)
        tier-2-multiplier
        (if (is-eq tier u1)
          tier-1-multiplier
          u0
        )
      )
    )
  )
)

;; title: excess-heat-payouts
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

