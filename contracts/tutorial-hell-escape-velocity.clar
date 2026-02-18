;; title: tutorial-hell-escape-velocity
;; version: 1.0.0
;; summary: Tracks time spent learning frameworks vs building features
;; description: Measures developer productivity and calculates escape velocity from tutorial hell

;; Constants for error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-TIME (err u101))
(define-constant ERR-ENTRY-NOT-FOUND (err u102))
(define-constant ERR-INVALID-CALCULATION (err u103))
(define-constant ERR-OVERFLOW (err u104))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Minimum time values in hours
(define-constant MIN-TIME-HOURS u1)
(define-constant MAX-TIME-HOURS u10000)

;; Productivity thresholds (percentage)
(define-constant LOW-PRODUCTIVITY u20)
(define-constant MEDIUM-PRODUCTIVITY u50)
(define-constant HIGH-PRODUCTIVITY u80)

;; Data variables to track global statistics
(define-data-var total-entries uint u0)
(define-data-var total-tutorial-hours uint u0)
(define-data-var total-feature-hours uint u0)
(define-data-var global-productivity-score uint u0)

;; Data structure for time tracking entries
(define-map time-entries
  { entry-id: uint }
  {
    user: principal,
    tutorial-hours: uint,
    feature-hours: uint,
    framework-name: (string-ascii 50),
    productivity-ratio: uint,
    timestamp: uint,
    escape-velocity: uint,
    status: (string-ascii 20)
  }
)

;; Map to track user's entries
(define-map user-entry-count
  { user: principal }
  { count: uint }
)

;; Map to track framework statistics
(define-map framework-stats
  { framework: (string-ascii 50) }
  {
    total-learners: uint,
    avg-tutorial-hours: uint,
    avg-feature-hours: uint,
    avg-productivity: uint
  }
)

;; Map to track user's total time investments
(define-map user-time-totals
  { user: principal }
  {
    total-tutorial-time: uint,
    total-feature-time: uint,
    overall-productivity: uint,
    frameworks-learned: uint
  }
)

;; Public function: Record time spent in tutorials vs building features
(define-public (record-time-entry (tutorial-hours uint) (feature-hours uint) (framework (string-ascii 50)))
  (let
    (
      (entry-id (+ (var-get total-entries) u1))
      (caller tx-sender)
      (current-block stacks-block-height)
      (productivity (calculate-productivity-ratio tutorial-hours feature-hours))
      (velocity (calculate-escape-velocity tutorial-hours feature-hours))
      (entry-status (determine-status productivity))
    )
    ;; Validate inputs
    (asserts! (and (>= tutorial-hours MIN-TIME-HOURS) (<= tutorial-hours MAX-TIME-HOURS)) ERR-INVALID-TIME)
    (asserts! (and (>= feature-hours MIN-TIME-HOURS) (<= feature-hours MAX-TIME-HOURS)) ERR-INVALID-TIME)
    
    ;; Store the entry
    (map-set time-entries
      { entry-id: entry-id }
      {
        user: caller,
        tutorial-hours: tutorial-hours,
        feature-hours: feature-hours,
        framework-name: framework,
        productivity-ratio: productivity,
        timestamp: current-block,
        escape-velocity: velocity,
        status: entry-status
      }
    )
    
    ;; Update user entry count
    (update-user-entry-count caller)
    
    ;; Update global statistics
    (var-set total-entries entry-id)
    (var-set total-tutorial-hours (+ (var-get total-tutorial-hours) tutorial-hours))
    (var-set total-feature-hours (+ (var-get total-feature-hours) feature-hours))
    
    ;; Update user totals
    (update-user-totals caller tutorial-hours feature-hours)
    
    ;; Update framework statistics
    (update-framework-stats framework tutorial-hours feature-hours productivity)
    
    (ok entry-id)
  )
)

;; Public function: Update an existing entry
(define-public (update-time-entry (entry-id uint) (tutorial-hours uint) (feature-hours uint))
  (let
    (
      (entry (unwrap! (map-get? time-entries { entry-id: entry-id }) ERR-ENTRY-NOT-FOUND))
      (caller tx-sender)
      (productivity (calculate-productivity-ratio tutorial-hours feature-hours))
      (velocity (calculate-escape-velocity tutorial-hours feature-hours))
      (entry-status (determine-status productivity))
    )
    ;; Check authorization
    (asserts! (is-eq caller (get user entry)) ERR-NOT-AUTHORIZED)
    
    ;; Validate inputs
    (asserts! (and (>= tutorial-hours MIN-TIME-HOURS) (<= tutorial-hours MAX-TIME-HOURS)) ERR-INVALID-TIME)
    (asserts! (and (>= feature-hours MIN-TIME-HOURS) (<= feature-hours MAX-TIME-HOURS)) ERR-INVALID-TIME)
    
    ;; Update the entry
    (map-set time-entries
      { entry-id: entry-id }
      (merge entry {
        tutorial-hours: tutorial-hours,
        feature-hours: feature-hours,
        productivity-ratio: productivity,
        escape-velocity: velocity,
        status: entry-status
      })
    )
    
    (ok true)
  )
)

;; Read-only function: Get entry details
(define-read-only (get-entry (entry-id uint))
  (ok (unwrap! (map-get? time-entries { entry-id: entry-id }) ERR-ENTRY-NOT-FOUND))
)

;; Read-only function: Get user's entry count
(define-read-only (get-user-entry-count (user principal))
  (ok (default-to { count: u0 } (map-get? user-entry-count { user: user })))
)

;; Read-only function: Get user's time totals
(define-read-only (get-user-totals (user principal))
  (ok (unwrap! (map-get? user-time-totals { user: user }) ERR-ENTRY-NOT-FOUND))
)

;; Read-only function: Get framework statistics
(define-read-only (get-framework-stats (framework (string-ascii 50)))
  (ok (unwrap! (map-get? framework-stats { framework: framework }) ERR-ENTRY-NOT-FOUND))
)

;; Read-only function: Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-entries: (var-get total-entries),
    total-tutorial-hours: (var-get total-tutorial-hours),
    total-feature-hours: (var-get total-feature-hours),
    global-productivity: (calculate-global-productivity)
  })
)

;; Read-only function: Calculate productivity ratio (feature hours / total hours * 100)
(define-read-only (calculate-productivity-ratio (tutorial-hours uint) (feature-hours uint))
  (let
    (
      (total-hours (+ tutorial-hours feature-hours))
    )
    (if (is-eq total-hours u0)
      u0
      (/ (* feature-hours u100) total-hours)
    )
  )
)

;; Read-only function: Calculate escape velocity
(define-read-only (calculate-escape-velocity (tutorial-hours uint) (feature-hours uint))
  (if (is-eq tutorial-hours u0)
    u100
    (/ (* feature-hours u100) tutorial-hours)
  )
)

;; Read-only function: Determine status based on productivity
(define-read-only (determine-status (productivity uint))
  (if (<= productivity LOW-PRODUCTIVITY)
    "tutorial-hell"
    (if (<= productivity MEDIUM-PRODUCTIVITY)
      "escaping"
      "productive"
    )
  )
)

;; Read-only function: Calculate global productivity
(define-read-only (calculate-global-productivity)
  (let
    (
      (total-tutorial (var-get total-tutorial-hours))
      (total-feature (var-get total-feature-hours))
      (total-hours (+ total-tutorial total-feature))
    )
    (if (is-eq total-hours u0)
      u0
      (/ (* total-feature u100) total-hours)
    )
  )
)

;; Private function: Update user entry count
(define-private (update-user-entry-count (user principal))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? user-entry-count { user: user })))
      (new-count (+ (get count current-count) u1))
    )
    (map-set user-entry-count
      { user: user }
      { count: new-count }
    )
  )
)

;; Private function: Update user totals
(define-private (update-user-totals (user principal) (tutorial-hours uint) (feature-hours uint))
  (let
    (
      (current-totals (default-to 
        { total-tutorial-time: u0, total-feature-time: u0, overall-productivity: u0, frameworks-learned: u0 }
        (map-get? user-time-totals { user: user })
      ))
      (new-tutorial-total (+ (get total-tutorial-time current-totals) tutorial-hours))
      (new-feature-total (+ (get total-feature-time current-totals) feature-hours))
      (new-frameworks (+ (get frameworks-learned current-totals) u1))
      (new-productivity (calculate-productivity-ratio new-tutorial-total new-feature-total))
    )
    (map-set user-time-totals
      { user: user }
      {
        total-tutorial-time: new-tutorial-total,
        total-feature-time: new-feature-total,
        overall-productivity: new-productivity,
        frameworks-learned: new-frameworks
      }
    )
  )
)

;; Private function: Update framework statistics
(define-private (update-framework-stats (framework (string-ascii 50)) (tutorial-hours uint) (feature-hours uint) (productivity uint))
  (let
    (
      (current-stats (default-to
        { total-learners: u0, avg-tutorial-hours: u0, avg-feature-hours: u0, avg-productivity: u0 }
        (map-get? framework-stats { framework: framework })
      ))
      (new-learner-count (+ (get total-learners current-stats) u1))
      (new-avg-tutorial (/ (+ (* (get avg-tutorial-hours current-stats) (get total-learners current-stats)) tutorial-hours) new-learner-count))
      (new-avg-feature (/ (+ (* (get avg-feature-hours current-stats) (get total-learners current-stats)) feature-hours) new-learner-count))
      (new-avg-productivity (/ (+ (* (get avg-productivity current-stats) (get total-learners current-stats)) productivity) new-learner-count))
    )
    (map-set framework-stats
      { framework: framework }
      {
        total-learners: new-learner-count,
        avg-tutorial-hours: new-avg-tutorial,
        avg-feature-hours: new-avg-feature,
        avg-productivity: new-avg-productivity
      }
    )
  )
)

