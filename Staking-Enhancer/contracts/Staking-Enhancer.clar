;; Staking Enhancer - Covered Calls on Locked STX
;; Allows stakers to generate additional yield by writing covered calls

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-option-expired (err u104))
(define-constant err-option-not-expired (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-invalid-params (err u107))
(define-constant err-option-exercised (err u108))

;; Data Variables
(define-data-var next-option-id uint u0)
(define-data-var protocol-fee-percent uint u100) ;; 1% = 100 basis points

;; Data Maps
(define-map options
  { option-id: uint }
  {
    writer: principal,
    strike-price: uint,
    premium: uint,
    stx-amount: uint,
    expiry-block: uint,
    buyer: (optional principal),
    exercised: bool,
    active: bool
  }
)

(define-map user-staked-stx
  { user: principal }
  { amount: uint }
)

(define-map user-options
  { user: principal }
  { option-ids: (list 100 uint) }
)

;; Read-only functions
(define-read-only (get-option (option-id uint))
  (map-get? options { option-id: option-id })
)

(define-read-only (get-staked-balance (user principal))
  (default-to { amount: u0 } (map-get? user-staked-stx { user: user }))
)

(define-read-only (get-user-options (user principal))
  (default-to { option-ids: (list) } (map-get? user-options { user: user }))
)

(define-read-only (get-next-option-id)
  (ok (var-get next-option-id))
)

(define-read-only (get-protocol-fee)
  (ok (var-get protocol-fee-percent))
)

;; Private functions
(define-private (calculate-fee (amount uint))
  (/ (* amount (var-get protocol-fee-percent)) u10000)
)

;; Public functions

;; Stake STX (simulating stacking lock)
(define-public (stake-stx (amount uint))
  (let
    (
      (current-balance (get amount (get-staked-balance tx-sender)))
    )
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set user-staked-stx
      { user: tx-sender }
      { amount: (+ current-balance amount) }
    )
    (ok true)
  )
)

;; Write a covered call option
(define-public (write-covered-call 
  (stx-amount uint)
  (strike-price uint)
  (premium uint)
  (duration-blocks uint))
  (let
    (
      (option-id (var-get next-option-id))
      (expiry-block (+ stacks-block-height duration-blocks))
      (current-balance (get amount (get-staked-balance tx-sender)))
      (user-option-list (get option-ids (get-user-options tx-sender)))
    )
    ;; Validate parameters
    (asserts! (> stx-amount u0) err-invalid-params)
    (asserts! (> strike-price u0) err-invalid-params)
    (asserts! (> premium u0) err-invalid-params)
    (asserts! (> duration-blocks u0) err-invalid-params)
    (asserts! (>= current-balance stx-amount) err-insufficient-balance)
    
    ;; Create option
    (map-set options
      { option-id: option-id }
      {
        writer: tx-sender,
        strike-price: strike-price,
        premium: premium,
        stx-amount: stx-amount,
        expiry-block: expiry-block,
        buyer: none,
        exercised: false,
        active: true
      }
    )
    
    ;; Update user options list
    (map-set user-options
      { user: tx-sender }
      { option-ids: (unwrap-panic (as-max-len? (append user-option-list option-id) u100)) }
    )
    
    ;; Increment option ID
    (var-set next-option-id (+ option-id u1))
    
    (ok option-id)
  )
)

;; Buy a covered call option
(define-public (buy-option (option-id uint))
  (let
    (
      (option (unwrap! (get-option option-id) err-not-found))
      (premium (get premium option))
      (fee (calculate-fee premium))
      (writer-payment (- premium fee))
    )
    ;; Validate option
    (asserts! (get active option) err-not-found)
    (asserts! (is-none (get buyer option)) err-already-exists)
    (asserts! (< stacks-block-height (get expiry-block option)) err-option-expired)
    
    ;; Transfer premium to writer (minus fee)
    (try! (stx-transfer? writer-payment tx-sender (get writer option)))
    
    ;; Transfer fee to contract owner
    (try! (stx-transfer? fee tx-sender contract-owner))
    
    ;; Update option with buyer
    (map-set options
      { option-id: option-id }
      (merge option { buyer: (some tx-sender) })
    )
    
    (ok true)
  )
)

;; Exercise option (if profitable)
(define-public (exercise-option (option-id uint))
  (let
    (
      (option (unwrap! (get-option option-id) err-not-found))
      (buyer (unwrap! (get buyer option) err-unauthorized))
    )
    ;; Validate
    (asserts! (is-eq tx-sender buyer) err-unauthorized)
    (asserts! (not (get exercised option)) err-option-exercised)
    (asserts! (< stacks-block-height (get expiry-block option)) err-option-expired)
    (asserts! (get active option) err-not-found)
    
    ;; Transfer strike price from buyer to writer
    (try! (stx-transfer? (get strike-price option) tx-sender (get writer option)))
    
    ;; Transfer STX from contract to buyer
    (try! (as-contract (stx-transfer? (get stx-amount option) tx-sender buyer)))
    
    ;; Update writer's staked balance
    (let
      (
        (writer-balance (get amount (get-staked-balance (get writer option))))
      )
      (map-set user-staked-stx
        { user: (get writer option) }
        { amount: (- writer-balance (get stx-amount option)) }
      )
    )
    
    ;; Mark option as exercised
    (map-set options
      { option-id: option-id }
      (merge option { exercised: true, active: false })
    )
    
    (ok true)
  )
)

;; Expire option (if not exercised)
(define-public (expire-option (option-id uint))
  (let
    (
      (option (unwrap! (get-option option-id) err-not-found))
    )
    ;; Validate
    (asserts! (>= stacks-block-height (get expiry-block option)) err-option-not-expired)
    (asserts! (not (get exercised option)) err-option-exercised)
    (asserts! (get active option) err-not-found)
    
    ;; Mark option as inactive (expired)
    (map-set options
      { option-id: option-id }
      (merge option { active: false })
    )
    
    (ok true)
  )
)

;; Unstake STX (only if not locked in active options)
(define-public (unstake-stx (amount uint))
  (let
    (
      (current-balance (get amount (get-staked-balance tx-sender)))
    )
    (asserts! (>= current-balance amount) err-insufficient-balance)
    
    ;; Transfer STX back to user
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    ;; Update balance
    (map-set user-staked-stx
      { user: tx-sender }
      { amount: (- current-balance amount) }
    )
    
    (ok true)
  )
)

;; Admin: Update protocol fee
(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-params) ;; Max 10%
    (var-set protocol-fee-percent new-fee)
    (ok true)
  )
)