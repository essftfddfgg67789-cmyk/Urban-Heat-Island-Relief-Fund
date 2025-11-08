;; title: disbursement-escrow
;; version: 1.0.0
;; summary: Trigger payouts to registered operators based on exceedance counts and coverage area
;; description: Escrow contract that manages the funding pool and automatically disburses
;;              grants to cooling project operators when heat thresholds are exceeded

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-insufficient-funds (err u301))
(define-constant err-invalid-amount (err u302))
(define-constant err-unauthorized (err u303))
(define-constant err-already-disbursed (err u304))
(define-constant err-invalid-recipient (err u305))
(define-constant err-escrow-paused (err u306))
(define-constant err-invalid-parameters (err u307))

;; Minimum payout amount in microSTX
(define-constant min-payout-amount u1000000)

;; Base payout rates per event (in microSTX)
(define-constant base-rate-per-event u100000)
(define-constant base-rate-per-coverage u10)

;; data vars
;;
(define-data-var total-pool-balance uint u0)
(define-data-var total-disbursed uint u0)
(define-data-var disbursement-counter uint u0)
(define-data-var escrow-paused bool false)
(define-data-var rate-multiplier uint u100)

;; data maps
;;

;; Track disbursements to operators
(define-map disbursements
  uint
  {
    disbursement-id: uint,
    recipient: principal,
    amount: uint,
    event-count: uint,
    coverage-area: uint,
    severity-score: uint,
    timestamp: uint,
    block-height: uint,
    location: (string-ascii 50)
  }
)

;; Track total disbursements per operator
(define-map operator-disbursements
  principal
  {
    total-received: uint,
    payment-count: uint,
    last-payment-id: uint,
    last-payment-date: uint
  }
)

;; Track disbursements by location
(define-map location-disbursements
  (string-ascii 50)
  {
    total-disbursed: uint,
    disbursement-count: uint,
    last-disbursement-id: uint
  }
)

;; Map to track which events have been disbursed
(define-map event-disbursement-status
  { event-id: uint, recipient: principal }
  bool
)

;; Authorized disbursers (can trigger payouts)
(define-map authorized-disbursers principal bool)

;; Funding sources tracking
(define-map funding-sources
  principal
  {
    total-contributed: uint,
    contribution-count: uint,
    first-contribution: uint
  }
)

;; Daily disbursement limits by location
(define-map daily-disbursement-limits
  { day: uint, location: (string-ascii 50) }
  {
    amount-disbursed: uint,
    count: uint
  }
)

;; private functions
;;

;; Calculate payout amount based on parameters
(define-private (calculate-payout
  (event-count uint)
  (coverage-area uint)
  (severity-score uint))
  (let
    (
      (event-component (* event-count base-rate-per-event))
      (coverage-component (* coverage-area base-rate-per-coverage))
      (severity-multiplier (+ u100 severity-score))
      (base-amount (+ event-component coverage-component))
      (adjusted-amount (/ (* base-amount severity-multiplier) u100))
      (final-amount (/ (* adjusted-amount (var-get rate-multiplier)) u100))
    )
    (if (< final-amount min-payout-amount)
        min-payout-amount
        final-amount)
  )
)

;; Update operator disbursement records
(define-private (update-operator-records
  (recipient principal)
  (amount uint)
  (disbursement-id uint)
  (timestamp uint))
  (map-set operator-disbursements recipient
    (let
      (
        (current-records (default-to
          { total-received: u0, payment-count: u0, last-payment-id: u0, last-payment-date: u0 }
          (map-get? operator-disbursements recipient)))
      )
      {
        total-received: (+ (get total-received current-records) amount),
        payment-count: (+ (get payment-count current-records) u1),
        last-payment-id: disbursement-id,
        last-payment-date: timestamp
      }
    )
  )
)

;; Update location disbursement records
(define-private (update-location-records
  (location (string-ascii 50))
  (amount uint)
  (disbursement-id uint))
  (map-set location-disbursements location
    (let
      (
        (current-records (default-to
          { total-disbursed: u0, disbursement-count: u0, last-disbursement-id: u0 }
          (map-get? location-disbursements location)))
      )
      {
        total-disbursed: (+ (get total-disbursed current-records) amount),
        disbursement-count: (+ (get disbursement-count current-records) u1),
        last-disbursement-id: disbursement-id
      }
    )
  )
)

;; public functions
;;

;; Add funds to the escrow pool
(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)

    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    ;; Update pool balance
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))

    ;; Track funding source
    (map-set funding-sources tx-sender
      (let
        (
          (current-source (default-to
            { total-contributed: u0, contribution-count: u0, first-contribution: stacks-block-height }
            (map-get? funding-sources tx-sender)))
        )
        {
          total-contributed: (+ (get total-contributed current-source) amount),
          contribution-count: (+ (get contribution-count current-source) u1),
          first-contribution: (get first-contribution current-source)
        }
      )
    )

    (ok amount)
  )
)

;; Disburse funds to a cooling project operator
(define-public (disburse-grant
  (recipient principal)
  (event-count uint)
  (coverage-area uint)
  (severity-score uint)
  (location (string-ascii 50))
  (event-id uint)
  (timestamp uint))
  (let
    (
      (disbursement-id (+ (var-get disbursement-counter) u1))
      (payout-amount (calculate-payout event-count coverage-area severity-score))
      (current-balance (var-get total-pool-balance))
      (day (/ timestamp u86400))
    )
    ;; Validate conditions
    (asserts! (not (var-get escrow-paused)) err-escrow-paused)
    (asserts! (default-to false (map-get? authorized-disbursers tx-sender)) err-unauthorized)
    (asserts! (>= current-balance payout-amount) err-insufficient-funds)
    (asserts! (is-none (map-get? event-disbursement-status { event-id: event-id, recipient: recipient }))
              err-already-disbursed)
    (asserts! (and (> event-count u0) (> coverage-area u0)) err-invalid-parameters)

    ;; Mark event as disbursed for this recipient
    (map-set event-disbursement-status
      { event-id: event-id, recipient: recipient }
      true
    )

    ;; Transfer funds to recipient
    (try! (as-contract (stx-transfer? payout-amount tx-sender recipient)))

    ;; Record disbursement
    (map-set disbursements disbursement-id
      {
        disbursement-id: disbursement-id,
        recipient: recipient,
        amount: payout-amount,
        event-count: event-count,
        coverage-area: coverage-area,
        severity-score: severity-score,
        timestamp: timestamp,
        block-height: stacks-block-height,
        location: location
      }
    )

    ;; Update daily limits
    (map-set daily-disbursement-limits
      { day: day, location: location }
      (let
        (
          (daily-stats (default-to
            { amount-disbursed: u0, count: u0 }
            (map-get? daily-disbursement-limits { day: day, location: location })))
        )
        {
          amount-disbursed: (+ (get amount-disbursed daily-stats) payout-amount),
          count: (+ (get count daily-stats) u1)
        }
      )
    )

    ;; Update records
    (update-operator-records recipient payout-amount disbursement-id timestamp)
    (update-location-records location payout-amount disbursement-id)

    ;; Update counters
    (var-set disbursement-counter disbursement-id)
    (var-set total-pool-balance (- current-balance payout-amount))
    (var-set total-disbursed (+ (var-get total-disbursed) payout-amount))

    (ok payout-amount)
  )
)

;; Add authorized disburser
(define-public (add-disburser (disburser principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-disbursers disburser true))
  )
)

;; Remove authorized disburser
(define-public (remove-disburser (disburser principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-disbursers disburser))
  )
)

;; Update rate multiplier (owner only)
(define-public (update-rate-multiplier (new-multiplier uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-multiplier u10) (<= new-multiplier u500)) err-invalid-parameters)
    (ok (var-set rate-multiplier new-multiplier))
  )
)

;; Pause escrow operations
(define-public (pause-escrow)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set escrow-paused true))
  )
)

;; Resume escrow operations
(define-public (resume-escrow)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set escrow-paused false))
  )
)

;; Emergency withdrawal (owner only)
(define-public (emergency-withdraw (amount uint) (recipient principal))
  (let
    (
      (current-balance (var-get total-pool-balance))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount current-balance) err-insufficient-funds)

    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set total-pool-balance (- current-balance amount))

    (ok amount)
  )
)

;; read only functions
;;

;; Get current pool balance
(define-read-only (get-pool-balance)
  (ok (var-get total-pool-balance))
)

;; Get total disbursed amount
(define-read-only (get-total-disbursed)
  (ok (var-get total-disbursed))
)

;; Get disbursement details
(define-read-only (get-disbursement (disbursement-id uint))
  (ok (map-get? disbursements disbursement-id))
)

;; Get operator disbursement history
(define-read-only (get-operator-disbursements (operator principal))
  (ok (map-get? operator-disbursements operator))
)

;; Get location disbursement stats
(define-read-only (get-location-disbursements (location (string-ascii 50)))
  (ok (map-get? location-disbursements location))
)

;; Check if event has been disbursed
(define-read-only (is-event-disbursed (event-id uint) (recipient principal))
  (ok (default-to false (map-get? event-disbursement-status { event-id: event-id, recipient: recipient })))
)

;; Get funding source info
(define-read-only (get-funding-source (funder principal))
  (ok (map-get? funding-sources funder))
)

;; Get daily disbursement stats
(define-read-only (get-daily-stats (day uint) (location (string-ascii 50)))
  (ok (map-get? daily-disbursement-limits { day: day, location: location }))
)

;; Calculate estimated payout
(define-read-only (estimate-payout
  (event-count uint)
  (coverage-area uint)
  (severity-score uint))
  (ok (calculate-payout event-count coverage-area severity-score))
)

;; Get total disbursement count
(define-read-only (get-disbursement-count)
  (ok (var-get disbursement-counter))
)

;; Check if address is authorized disburser
(define-read-only (is-authorized-disburser (disburser principal))
  (ok (default-to false (map-get? authorized-disbursers disburser)))
)

;; Check if escrow is paused
(define-read-only (is-paused)
  (ok (var-get escrow-paused))
)

;; Get current rate multiplier
(define-read-only (get-rate-multiplier)
  (ok (var-get rate-multiplier))
)

;; Get contract owner
(define-read-only (get-owner)
  (ok contract-owner)
)

