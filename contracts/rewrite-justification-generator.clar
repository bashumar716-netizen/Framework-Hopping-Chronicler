;; title: rewrite-justification-generator
;; version: 1.0.0
;; summary: Tracks framework rewrite justifications and their evolution
;; description: Documents the increasingly desperate reasons why THIS framework will finally be the one

;; Constants for error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-INPUT (err u201))
(define-constant ERR-JUSTIFICATION-NOT-FOUND (err u202))
(define-constant ERR-ALREADY-RATED (err u203))
(define-constant ERR-INVALID-RATING (err u204))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Justification quality thresholds
(define-constant MIN-QUALITY-SCORE u0)
(define-constant MAX-QUALITY-SCORE u100)
(define-constant LOW-QUALITY u30)
(define-constant MEDIUM-QUALITY u60)
(define-constant HIGH-QUALITY u90)

;; String length limits
(define-constant MIN-JUSTIFICATION-LENGTH u10)
(define-constant MAX-JUSTIFICATION-LENGTH u500)

;; Data variables
(define-data-var total-justifications uint u0)
(define-data-var total-rewrites uint u0)
(define-data-var desperation-index uint u0)

;; Main justification storage
(define-map justifications
  { justification-id: uint }
  {
    author: principal,
    reason: (string-utf8 500),
    from-framework: (string-ascii 50),
    to-framework: (string-ascii 50),
    quality-score: uint,
    originality-score: uint,
    desperation-level: (string-ascii 20),
    timestamp: uint,
    upvotes: uint,
    downvotes: uint,
    outcome-reported: bool
  }
)

;; Track user's justification history
(define-map user-justification-count
  { user: principal }
  { count: uint, avg-quality: uint }
)

;; Track framework migration patterns
(define-map migration-patterns
  { from-framework: (string-ascii 50), to-framework: (string-ascii 50) }
  {
    migration-count: uint,
    avg-quality: uint,
    success-rate: uint
  }
)

;; Track framework popularity
(define-map framework-popularity
  { framework: (string-ascii 50) }
  {
    times-adopted: uint,
    times-abandoned: uint,
    net-sentiment: int
  }
)

;; Track voting history
(define-map justification-votes
  { justification-id: uint, voter: principal }
  { vote-type: (string-ascii 10) }
)

;; Track outcomes of rewrites
(define-map rewrite-outcomes
  { justification-id: uint }
  {
    success: bool,
    time-to-outcome: uint,
    lessons-learned: (string-utf8 300)
  }
)

;; Public function: Add a new justification
(define-public (add-justification (reason (string-utf8 500)) (from-framework (string-ascii 50)) (to-framework (string-ascii 50)))
  (let
    (
      (justification-id (+ (var-get total-justifications) u1))
      (caller tx-sender)
      (current-block stacks-block-height)
      (quality (calculate-quality-score reason))
      (originality (calculate-originality-score caller))
      (desperation (determine-desperation-level quality originality))
    )
    ;; Basic validation
    (asserts! (> (len reason) MIN-JUSTIFICATION-LENGTH) ERR-INVALID-INPUT)
    (asserts! (<= (len reason) MAX-JUSTIFICATION-LENGTH) ERR-INVALID-INPUT)
    
    ;; Store justification
    (map-set justifications
      { justification-id: justification-id }
      {
        author: caller,
        reason: reason,
        from-framework: from-framework,
        to-framework: to-framework,
        quality-score: quality,
        originality-score: originality,
        desperation-level: desperation,
        timestamp: current-block,
        upvotes: u0,
        downvotes: u0,
        outcome-reported: false
      }
    )
    
    ;; Update counters
    (var-set total-justifications justification-id)
    (var-set total-rewrites (+ (var-get total-rewrites) u1))
    
    ;; Update user statistics
    (update-user-justification-stats caller quality)
    
    ;; Update migration patterns
    (update-migration-patterns from-framework to-framework quality)
    
    ;; Update framework popularity
    (update-framework-popularity from-framework to-framework)
    
    ;; Update global desperation index
    (update-desperation-index quality)
    
    (ok justification-id)
  )
)

;; Public function: Vote on a justification
(define-public (vote-justification (justification-id uint) (upvote bool))
  (let
    (
      (justification (unwrap! (map-get? justifications { justification-id: justification-id }) ERR-JUSTIFICATION-NOT-FOUND))
      (caller tx-sender)
      (existing-vote (map-get? justification-votes { justification-id: justification-id, voter: caller }))
    )
    ;; Check if already voted
    (asserts! (is-none existing-vote) ERR-ALREADY-RATED)
    
    ;; Update vote count
    (if upvote
      (map-set justifications
        { justification-id: justification-id }
        (merge justification { upvotes: (+ (get upvotes justification) u1) })
      )
      (map-set justifications
        { justification-id: justification-id }
        (merge justification { downvotes: (+ (get downvotes justification) u1) })
      )
    )
    
    ;; Record vote
    (map-set justification-votes
      { justification-id: justification-id, voter: caller }
      { vote-type: (if upvote "upvote" "downvote") }
    )
    
    (ok true)
  )
)

;; Public function: Report outcome of a rewrite
(define-public (report-outcome (justification-id uint) (success bool) (lessons (string-utf8 300)))
  (let
    (
      (justification (unwrap! (map-get? justifications { justification-id: justification-id }) ERR-JUSTIFICATION-NOT-FOUND))
      (caller tx-sender)
      (time-elapsed (- stacks-block-height (get timestamp justification)))
    )
    ;; Check authorization
    (asserts! (is-eq caller (get author justification)) ERR-NOT-AUTHORIZED)
    
    ;; Ensure outcome not already reported
    (asserts! (not (get outcome-reported justification)) ERR-INVALID-INPUT)
    
    ;; Store outcome
    (map-set rewrite-outcomes
      { justification-id: justification-id }
      {
        success: success,
        time-to-outcome: time-elapsed,
        lessons-learned: lessons
      }
    )
    
    ;; Mark as reported
    (map-set justifications
      { justification-id: justification-id }
      (merge justification { outcome-reported: true })
    )
    
    ;; Update migration pattern success rate
    (update-migration-success-rate (get from-framework justification) (get to-framework justification) success)
    
    (ok true)
  )
)

;; Read-only function: Get justification details
(define-read-only (get-justification (justification-id uint))
  (ok (unwrap! (map-get? justifications { justification-id: justification-id }) ERR-JUSTIFICATION-NOT-FOUND))
)

;; Read-only function: Get user statistics
(define-read-only (get-user-stats (user principal))
  (ok (unwrap! (map-get? user-justification-count { user: user }) ERR-JUSTIFICATION-NOT-FOUND))
)

;; Read-only function: Get migration pattern
(define-read-only (get-migration-pattern (from-framework (string-ascii 50)) (to-framework (string-ascii 50)))
  (ok (unwrap! (map-get? migration-patterns { from-framework: from-framework, to-framework: to-framework }) ERR-JUSTIFICATION-NOT-FOUND))
)

;; Read-only function: Get framework popularity
(define-read-only (get-framework-popularity (framework (string-ascii 50)))
  (ok (unwrap! (map-get? framework-popularity { framework: framework }) ERR-JUSTIFICATION-NOT-FOUND))
)

;; Read-only function: Get rewrite outcome
(define-read-only (get-outcome (justification-id uint))
  (ok (unwrap! (map-get? rewrite-outcomes { justification-id: justification-id }) ERR-JUSTIFICATION-NOT-FOUND))
)

;; Read-only function: Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-justifications: (var-get total-justifications),
    total-rewrites: (var-get total-rewrites),
    desperation-index: (var-get desperation-index)
  })
)

;; Read-only function: Calculate quality score based on reason length and content
(define-read-only (calculate-quality-score (reason (string-utf8 500)))
  (let
    (
      (length (len reason))
    )
    ;; Simple heuristic: longer, more detailed reasons get higher scores
    (if (< length u50)
      u20
      (if (< length u150)
        u50
        (if (< length u300)
          u75
          u95
        )
      )
    )
  )
)

;; Read-only function: Calculate originality score
(define-read-only (calculate-originality-score (user principal))
  (let
    (
      (user-stats (default-to { count: u0, avg-quality: u0 } (map-get? user-justification-count { user: user })))
      (justification-count (get count user-stats))
    )
    ;; First justification is most original, subsequent ones less so
    (if (is-eq justification-count u0)
      u100
      (if (< justification-count u3)
        u80
        (if (< justification-count u5)
          u60
          u40
        )
      )
    )
  )
)

;; Read-only function: Determine desperation level
(define-read-only (determine-desperation-level (quality uint) (originality uint))
  (let
    (
      (combined-score (/ (+ quality originality) u2))
    )
    (if (>= combined-score HIGH-QUALITY)
      "rational"
      (if (>= combined-score MEDIUM-QUALITY)
        "hopeful"
        "desperate"
      )
    )
  )
)

;; Private function: Update user justification statistics
(define-private (update-user-justification-stats (user principal) (quality uint))
  (let
    (
      (current-stats (default-to { count: u0, avg-quality: u0 } (map-get? user-justification-count { user: user })))
      (new-count (+ (get count current-stats) u1))
      (current-avg (get avg-quality current-stats))
      (new-avg (/ (+ (* current-avg (get count current-stats)) quality) new-count))
    )
    (map-set user-justification-count
      { user: user }
      { count: new-count, avg-quality: new-avg }
    )
  )
)

;; Private function: Update migration patterns
(define-private (update-migration-patterns (from-framework (string-ascii 50)) (to-framework (string-ascii 50)) (quality uint))
  (let
    (
      (current-pattern (default-to 
        { migration-count: u0, avg-quality: u0, success-rate: u0 }
        (map-get? migration-patterns { from-framework: from-framework, to-framework: to-framework })
      ))
      (new-count (+ (get migration-count current-pattern) u1))
      (current-avg (get avg-quality current-pattern))
      (new-avg (/ (+ (* current-avg (get migration-count current-pattern)) quality) new-count))
    )
    (map-set migration-patterns
      { from-framework: from-framework, to-framework: to-framework }
      {
        migration-count: new-count,
        avg-quality: new-avg,
        success-rate: (get success-rate current-pattern)
      }
    )
  )
)

;; Private function: Update framework popularity
(define-private (update-framework-popularity (from-framework (string-ascii 50)) (to-framework (string-ascii 50)))
  (begin
    ;; Update abandoned framework
    (let
      (
        (from-stats (default-to
          { times-adopted: u0, times-abandoned: u0, net-sentiment: 0 }
          (map-get? framework-popularity { framework: from-framework })
        ))
      )
      (map-set framework-popularity
        { framework: from-framework }
        {
          times-adopted: (get times-adopted from-stats),
          times-abandoned: (+ (get times-abandoned from-stats) u1),
          net-sentiment: (- (get net-sentiment from-stats) 1)
        }
      )
    )
    
    ;; Update adopted framework
    (let
      (
        (to-stats (default-to
          { times-adopted: u0, times-abandoned: u0, net-sentiment: 0 }
          (map-get? framework-popularity { framework: to-framework })
        ))
      )
      (map-set framework-popularity
        { framework: to-framework }
        {
          times-adopted: (+ (get times-adopted to-stats) u1),
          times-abandoned: (get times-abandoned to-stats),
          net-sentiment: (+ (get net-sentiment to-stats) 1)
        }
      )
    )
  )
)

;; Private function: Update desperation index
(define-private (update-desperation-index (quality uint))
  (let
    (
      (current-index (var-get desperation-index))
      (current-justifications (var-get total-justifications))
      ;; Lower quality = higher desperation
      (desperation-contribution (- u100 quality))
      (new-index (/ (+ (* current-index current-justifications) desperation-contribution) (+ current-justifications u1)))
    )
    (var-set desperation-index new-index)
  )
)

;; Private function: Update migration success rate
(define-private (update-migration-success-rate (from-framework (string-ascii 50)) (to-framework (string-ascii 50)) (success bool))
  (let
    (
      (current-pattern (unwrap-panic (map-get? migration-patterns { from-framework: from-framework, to-framework: to-framework })))
      (migration-count (get migration-count current-pattern))
      (current-success-rate (get success-rate current-pattern))
      (success-value (if success u100 u0))
      (new-success-rate (/ (+ (* current-success-rate (- migration-count u1)) success-value) migration-count))
    )
    (map-set migration-patterns
      { from-framework: from-framework, to-framework: to-framework }
      (merge current-pattern { success-rate: new-success-rate })
    )
  )
)

