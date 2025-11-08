;; title: heat-index-oracle
;; version: 1.0.0
;; summary: Wet-bulb globe temperature and nighttime minima exceedance tracking
;; description: Oracle contract that monitors and records heat stress metrics,
;;              tracking threshold exceedances for automated relief fund disbursement

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-temperature (err u101))
(define-constant err-invalid-threshold (err u102))
(define-constant err-event-not-found (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-already-authorized (err u105))

;; Temperature thresholds in Celsius * 10 (for decimal precision)
;; Example: 320 = 32.0 degrees Celsius
(define-constant default-wbgt-threshold u320)
(define-constant default-nighttime-threshold u260)

;; data vars
;;
(define-data-var wbgt-threshold uint default-wbgt-threshold)
(define-data-var nighttime-threshold uint default-nighttime-threshold)
(define-data-var event-counter uint u0)
(define-data-var total-exceedances uint u0)
(define-data-var oracle-paused bool false)

;; data maps
;;

;; Map to track authorized data reporters
(define-map authorized-reporters principal bool)

;; Map to store exceedance events
(define-map exceedance-events
  uint
  {
    event-id: uint,
    wbgt-temperature: uint,
    nighttime-temperature: uint,
    severity-score: uint,
    block-height: uint,
    timestamp: uint,
    location-identifier: (string-ascii 50),
    reporter: principal
  }
)

;; Map to track daily exceedance counts by location
(define-map daily-exceedance-counts
  { day: uint, location: (string-ascii 50) }
  { count: uint, max-severity: uint }
)

;; Map to store historical heat statistics
(define-map location-statistics
  (string-ascii 50)
  {
    total-events: uint,
    highest-wbgt: uint,
    highest-nighttime: uint,
    last-event-id: uint
  }
)

;; private functions
;;

;; Calculate severity score based on temperature exceedance
(define-private (calculate-severity (temperature uint) (threshold uint))
  (let
    (
      (exceedance (if (> temperature threshold)
                      (- temperature threshold)
                      u0))
    )
    ;; Severity increases exponentially: base score + (exceedance squared / 10)
    (+ u10 (/ (* exceedance exceedance) u10))
  )
)

;; public functions
;;

;; Initialize contract by authorizing the deployer as first reporter
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-reporters contract-owner true))
  )
)

;; Add authorized reporter (contract owner only)
(define-public (add-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-reporters reporter)) err-already-authorized)
    (ok (map-set authorized-reporters reporter true))
  )
)

;; Remove authorized reporter (contract owner only)
(define-public (remove-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-reporters reporter))
  )
)

;; Update WBGT threshold
(define-public (update-wbgt-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-threshold u200) (<= new-threshold u500)) err-invalid-threshold)
    (ok (var-set wbgt-threshold new-threshold))
  )
)

;; Update nighttime temperature threshold
(define-public (update-nighttime-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-threshold u150) (<= new-threshold u400)) err-invalid-threshold)
    (ok (var-set nighttime-threshold new-threshold))
  )
)

;; Pause oracle operations
(define-public (pause-oracle)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set oracle-paused true))
  )
)

;; Resume oracle operations
(define-public (resume-oracle)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set oracle-paused false))
  )
)

;; Record a heat exceedance event
(define-public (record-exceedance
  (wbgt uint)
  (nighttime uint)
  (location (string-ascii 50))
  (timestamp uint))
  (let
    (
      (current-wbgt-threshold (var-get wbgt-threshold))
      (current-nighttime-threshold (var-get nighttime-threshold))
      (event-id (+ (var-get event-counter) u1))
      (is-wbgt-exceeded (>= wbgt current-wbgt-threshold))
      (is-nighttime-exceeded (>= nighttime current-nighttime-threshold))
      (wbgt-severity (calculate-severity wbgt current-wbgt-threshold))
      (nighttime-severity (calculate-severity nighttime current-nighttime-threshold))
      (total-severity (+ wbgt-severity nighttime-severity))
      (day (/ timestamp u86400))
    )
    ;; Validate inputs
    (asserts! (not (var-get oracle-paused)) (err u106))
    (asserts! (default-to false (map-get? authorized-reporters tx-sender)) err-unauthorized)
    (asserts! (and (<= wbgt u600) (<= nighttime u600)) err-invalid-temperature)
    (asserts! (or is-wbgt-exceeded is-nighttime-exceeded) (err u107))

    ;; Store the exceedance event
    (map-set exceedance-events event-id
      {
        event-id: event-id,
        wbgt-temperature: wbgt,
        nighttime-temperature: nighttime,
        severity-score: total-severity,
        block-height: stacks-block-height,
        timestamp: timestamp,
        location-identifier: location,
        reporter: tx-sender
      }
    )

    ;; Update daily counts
    (map-set daily-exceedance-counts
      { day: day, location: location }
      (let
        (
          (current-stats (default-to { count: u0, max-severity: u0 }
                                     (map-get? daily-exceedance-counts { day: day, location: location })))
        )
        {
          count: (+ (get count current-stats) u1),
          max-severity: (if (> total-severity (get max-severity current-stats))
                           total-severity
                           (get max-severity current-stats))
        }
      )
    )

    ;; Update location statistics
    (map-set location-statistics location
      (let
        (
          (current-stats (default-to
            { total-events: u0, highest-wbgt: u0, highest-nighttime: u0, last-event-id: u0 }
            (map-get? location-statistics location)))
        )
        {
          total-events: (+ (get total-events current-stats) u1),
          highest-wbgt: (if (> wbgt (get highest-wbgt current-stats)) wbgt (get highest-wbgt current-stats)),
          highest-nighttime: (if (> nighttime (get highest-nighttime current-stats))
                                nighttime
                                (get highest-nighttime current-stats)),
          last-event-id: event-id
        }
      )
    )

    ;; Update counters
    (var-set event-counter event-id)
    (var-set total-exceedances (+ (var-get total-exceedances) u1))

    (ok event-id)
  )
)

;; read only functions
;;

;; Get current thresholds
(define-read-only (get-thresholds)
  {
    wbgt: (var-get wbgt-threshold),
    nighttime: (var-get nighttime-threshold)
  }
)

;; Get exceedance event by ID
(define-read-only (get-event (event-id uint))
  (ok (map-get? exceedance-events event-id))
)

;; Get daily exceedance count for location
(define-read-only (get-daily-count (day uint) (location (string-ascii 50)))
  (ok (map-get? daily-exceedance-counts { day: day, location: location }))
)

;; Get location statistics
(define-read-only (get-location-stats (location (string-ascii 50)))
  (ok (map-get? location-statistics location))
)

;; Get total event count
(define-read-only (get-total-events)
  (ok (var-get event-counter))
)

;; Get total exceedances
(define-read-only (get-total-exceedances)
  (ok (var-get total-exceedances))
)

;; Check if address is authorized reporter
(define-read-only (is-authorized (reporter principal))
  (ok (default-to false (map-get? authorized-reporters reporter)))
)

;; Check if oracle is paused
(define-read-only (is-paused)
  (ok (var-get oracle-paused))
)

;; Get contract owner
(define-read-only (get-owner)
  (ok contract-owner)
)

