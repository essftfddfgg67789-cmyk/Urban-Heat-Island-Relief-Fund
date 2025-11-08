;; title: cooling-project-registry
;; version: 1.0.0
;; summary: Catalog shade, misting, cool roofs, and tree canopy interventions
;; description: Registry contract for managing cooling infrastructure projects,
;;              tracking operator credentials, coverage areas, and project effectiveness

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-project-not-found (err u201))
(define-constant err-project-exists (err u202))
(define-constant err-invalid-coverage (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-project-inactive (err u205))
(define-constant err-invalid-project-type (err u206))
(define-constant err-invalid-effectiveness (err u207))

;; Project type identifiers
(define-constant project-type-shade u1)
(define-constant project-type-misting u2)
(define-constant project-type-cool-roof u3)
(define-constant project-type-tree-canopy u4)

;; data vars
;;
(define-data-var project-counter uint u0)
(define-data-var total-coverage-area uint u0)
(define-data-var registry-paused bool false)

;; data maps
;;

;; Main project registry
(define-map cooling-projects
  uint
  {
    project-id: uint,
    project-name: (string-ascii 100),
    project-type: uint,
    operator: principal,
    location-identifier: (string-ascii 50),
    coverage-area: uint,
    installation-date: uint,
    effectiveness-score: uint,
    is-active: bool,
    last-maintenance: uint,
    total-beneficiaries: uint
  }
)

;; Map projects by operator
(define-map operator-projects
  { operator: principal, index: uint }
  uint
)

;; Track number of projects per operator
(define-map operator-project-count
  principal
  uint
)

;; Map projects by location
(define-map location-projects
  { location: (string-ascii 50), index: uint }
  uint
)

;; Track number of projects per location
(define-map location-project-count
  (string-ascii 50)
  uint
)

;; Track project statistics by type
(define-map project-type-stats
  uint
  {
    total-projects: uint,
    total-coverage: uint,
    average-effectiveness: uint
  }
)

;; Operator credentials and reputation
(define-map operator-credentials
  principal
  {
    registration-date: uint,
    total-projects: uint,
    active-projects: uint,
    average-effectiveness: uint,
    is-verified: bool
  }
)

;; Project maintenance logs
(define-map maintenance-logs
  { project-id: uint, log-index: uint }
  {
    timestamp: uint,
    maintenance-type: (string-ascii 50),
    performed-by: principal,
    notes: (string-ascii 200)
  }
)

;; Track maintenance log count per project
(define-map project-maintenance-count
  uint
  uint
)

;; private functions
;;

;; Validate project type
(define-private (is-valid-project-type (project-type uint))
  (or
    (is-eq project-type project-type-shade)
    (is-eq project-type project-type-misting)
    (is-eq project-type project-type-cool-roof)
    (is-eq project-type project-type-tree-canopy)
  )
)

;; Update project type statistics
(define-private (update-type-stats (project-type uint) (coverage uint) (effectiveness uint))
  (let
    (
      (current-stats (default-to
        { total-projects: u0, total-coverage: u0, average-effectiveness: u0 }
        (map-get? project-type-stats project-type)))
      (new-total-projects (+ (get total-projects current-stats) u1))
      (new-total-coverage (+ (get total-coverage current-stats) coverage))
      (new-avg-effectiveness (/ (+ (* (get average-effectiveness current-stats)
                                     (get total-projects current-stats))
                                  effectiveness)
                               new-total-projects))
    )
    (map-set project-type-stats project-type
      {
        total-projects: new-total-projects,
        total-coverage: new-total-coverage,
        average-effectiveness: new-avg-effectiveness
      }
    )
  )
)

;; public functions
;;

;; Register a new cooling project
(define-public (register-project
  (project-name (string-ascii 100))
  (project-type uint)
  (location (string-ascii 50))
  (coverage-area uint)
  (installation-date uint)
  (effectiveness-score uint))
  (let
    (
      (project-id (+ (var-get project-counter) u1))
      (operator-count (default-to u0 (map-get? operator-project-count tx-sender)))
      (location-count (default-to u0 (map-get? location-project-count location)))
    )
    ;; Validate inputs
    (asserts! (not (var-get registry-paused)) (err u208))
    (asserts! (is-valid-project-type project-type) err-invalid-project-type)
    (asserts! (and (> coverage-area u0) (<= coverage-area u1000000)) err-invalid-coverage)
    (asserts! (and (>= effectiveness-score u0) (<= effectiveness-score u100)) err-invalid-effectiveness)

    ;; Store project data
    (map-set cooling-projects project-id
      {
        project-id: project-id,
        project-name: project-name,
        project-type: project-type,
        operator: tx-sender,
        location-identifier: location,
        coverage-area: coverage-area,
        installation-date: installation-date,
        effectiveness-score: effectiveness-score,
        is-active: true,
        last-maintenance: installation-date,
        total-beneficiaries: u0
      }
    )

    ;; Map project to operator
    (map-set operator-projects
      { operator: tx-sender, index: operator-count }
      project-id
    )
    (map-set operator-project-count tx-sender (+ operator-count u1))

    ;; Map project to location
    (map-set location-projects
      { location: location, index: location-count }
      project-id
    )
    (map-set location-project-count location (+ location-count u1))

    ;; Update operator credentials
    (map-set operator-credentials tx-sender
      (let
        (
          (current-creds (default-to
            { registration-date: installation-date, total-projects: u0, active-projects: u0,
              average-effectiveness: u0, is-verified: false }
            (map-get? operator-credentials tx-sender)))
        )
        {
          registration-date: (get registration-date current-creds),
          total-projects: (+ (get total-projects current-creds) u1),
          active-projects: (+ (get active-projects current-creds) u1),
          average-effectiveness: (/ (+ (* (get average-effectiveness current-creds)
                                         (get total-projects current-creds))
                                      effectiveness-score)
                                   (+ (get total-projects current-creds) u1)),
          is-verified: (get is-verified current-creds)
        }
      )
    )

    ;; Update statistics
    (update-type-stats project-type coverage-area effectiveness-score)
    (var-set project-counter project-id)
    (var-set total-coverage-area (+ (var-get total-coverage-area) coverage-area))

    (ok project-id)
  )
)

;; Update project status
(define-public (update-project-status (project-id uint) (is-active bool))
  (let
    (
      (project (unwrap! (map-get? cooling-projects project-id) err-project-not-found))
    )
    (asserts! (is-eq tx-sender (get operator project)) err-unauthorized)

    (map-set cooling-projects project-id
      (merge project { is-active: is-active })
    )

    (ok true)
  )
)

;; Update effectiveness score
(define-public (update-effectiveness (project-id uint) (new-score uint))
  (let
    (
      (project (unwrap! (map-get? cooling-projects project-id) err-project-not-found))
    )
    (asserts! (is-eq tx-sender (get operator project)) err-unauthorized)
    (asserts! (and (>= new-score u0) (<= new-score u100)) err-invalid-effectiveness)

    (map-set cooling-projects project-id
      (merge project { effectiveness-score: new-score })
    )

    (ok true)
  )
)

;; Log maintenance activity
(define-public (log-maintenance
  (project-id uint)
  (maintenance-type (string-ascii 50))
  (notes (string-ascii 200))
  (timestamp uint))
  (let
    (
      (project (unwrap! (map-get? cooling-projects project-id) err-project-not-found))
      (log-count (default-to u0 (map-get? project-maintenance-count project-id)))
    )
    (asserts! (is-eq tx-sender (get operator project)) err-unauthorized)
    (asserts! (get is-active project) err-project-inactive)

    ;; Store maintenance log
    (map-set maintenance-logs
      { project-id: project-id, log-index: log-count }
      {
        timestamp: timestamp,
        maintenance-type: maintenance-type,
        performed-by: tx-sender,
        notes: notes
      }
    )

    ;; Update maintenance count and last maintenance date
    (map-set project-maintenance-count project-id (+ log-count u1))
    (map-set cooling-projects project-id
      (merge project { last-maintenance: timestamp })
    )

    (ok true)
  )
)

;; Update beneficiary count
(define-public (update-beneficiaries (project-id uint) (count uint))
  (let
    (
      (project (unwrap! (map-get? cooling-projects project-id) err-project-not-found))
    )
    (asserts! (is-eq tx-sender (get operator project)) err-unauthorized)

    (map-set cooling-projects project-id
      (merge project { total-beneficiaries: count })
    )

    (ok true)
  )
)

;; Verify operator (owner only)
(define-public (verify-operator (operator principal))
  (let
    (
      (creds (unwrap! (map-get? operator-credentials operator) err-unauthorized))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)

    (map-set operator-credentials operator
      (merge creds { is-verified: true })
    )

    (ok true)
  )
)

;; Pause registry
(define-public (pause-registry)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set registry-paused true))
  )
)

;; Resume registry
(define-public (resume-registry)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set registry-paused false))
  )
)

;; read only functions
;;

;; Get project details
(define-read-only (get-project (project-id uint))
  (ok (map-get? cooling-projects project-id))
)

;; Get operator credentials
(define-read-only (get-operator-credentials (operator principal))
  (ok (map-get? operator-credentials operator))
)

;; Get project by operator and index
(define-read-only (get-operator-project (operator principal) (index uint))
  (ok (map-get? operator-projects { operator: operator, index: index }))
)

;; Get project by location and index
(define-read-only (get-location-project (location (string-ascii 50)) (index uint))
  (ok (map-get? location-projects { location: location, index: index }))
)

;; Get project type statistics
(define-read-only (get-type-stats (project-type uint))
  (ok (map-get? project-type-stats project-type))
)

;; Get maintenance log
(define-read-only (get-maintenance-log (project-id uint) (log-index uint))
  (ok (map-get? maintenance-logs { project-id: project-id, log-index: log-index }))
)

;; Get total projects
(define-read-only (get-total-projects)
  (ok (var-get project-counter))
)

;; Get total coverage area
(define-read-only (get-total-coverage)
  (ok (var-get total-coverage-area))
)

;; Get operator project count
(define-read-only (get-operator-count (operator principal))
  (ok (default-to u0 (map-get? operator-project-count operator)))
)

;; Get location project count
(define-read-only (get-location-count (location (string-ascii 50)))
  (ok (default-to u0 (map-get? location-project-count location)))
)

;; Check if registry is paused
(define-read-only (is-paused)
  (ok (var-get registry-paused))
)

;; Get contract owner
(define-read-only (get-owner)
  (ok contract-owner)
)

