;; feature-ghostbuster
;; Traps spectral roadmaps haunting your backlog

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-invalid-status (err u204))
(define-constant err-already-voted (err u205))
(define-constant err-voting-closed (err u206))
(define-constant err-invalid-category (err u207))

;; Feature status
(define-constant status-haunting u1)
(define-constant status-investigating u2)
(define-constant status-trapped u3)
(define-constant status-exorcised u4)
(define-constant status-revived u5)

;; Feature categories
(define-constant category-enhancement u1)
(define-constant category-bug-fix u2)
(define-constant category-documentation u3)
(define-constant category-refactoring u4)
(define-constant category-performance u5)

;; Data vars
(define-data-var feature-counter uint u0)
(define-data-var project-counter uint u0)
(define-data-var vote-session-counter uint u0)
(define-data-var cleanup-counter uint u0)

;; Data maps
(define-map features
  { feature-id: uint }
  {
    project-id: uint,
    reporter: principal,
    title: (string-ascii 256),
    description: (string-ascii 1000),
    category: uint,
    reported-at: uint,
    last-activity: uint,
    status: uint,
    upvotes: uint,
    downvotes: uint,
    is-active: bool,
    resolved-at: (optional uint)
  }
)

(define-map projects
  { project-id: uint }
  {
    owner: principal,
    name: (string-ascii 128),
    description: (string-ascii 500),
    created-at: uint,
    total-features: uint,
    trapped-features: uint,
    exorcised-features: uint,
    active: bool
  }
)

(define-map vote-sessions
  { session-id: uint }
  {
    feature-id: uint,
    created-by: principal,
    created-at: uint,
    ends-at: uint,
    total-votes: uint,
    keep-votes: uint,
    remove-votes: uint,
    is-open: bool
  }
)

(define-map user-votes
  { session-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

(define-map project-features
  { project-id: uint, index: uint }
  { feature-id: uint }
)

(define-map cleanup-history
  { cleanup-id: uint }
  {
    project-id: uint,
    performed-by: principal,
    performed-at: uint,
    features-cleaned: uint,
    criteria: (string-ascii 256)
  }
)

;; Read-only functions
(define-read-only (get-feature (feature-id uint))
  (map-get? features { feature-id: feature-id })
)

(define-read-only (get-project (project-id uint))
  (map-get? projects { project-id: project-id })
)

(define-read-only (get-vote-session (session-id uint))
  (map-get? vote-sessions { session-id: session-id })
)

(define-read-only (get-user-vote (session-id uint) (voter principal))
  (map-get? user-votes { session-id: session-id, voter: voter })
)

(define-read-only (get-feature-counter)
  (ok (var-get feature-counter))
)

(define-read-only (get-project-counter)
  (ok (var-get project-counter))
)

(define-read-only (get-vote-session-counter)
  (ok (var-get vote-session-counter))
)

(define-read-only (get-cleanup-history (cleanup-id uint))
  (map-get? cleanup-history { cleanup-id: cleanup-id })
)

(define-read-only (get-project-feature (project-id uint) (index uint))
  (map-get? project-features { project-id: project-id, index: index })
)

;; Public functions
(define-public (create-project 
  (name (string-ascii 128))
  (description (string-ascii 500)))
  (let
    (
      (new-id (+ (var-get project-counter) u1))
    )
    (map-set projects
      { project-id: new-id }
      {
        owner: tx-sender,
        name: name,
        description: description,
        created-at: stacks-block-height,
        total-features: u0,
        trapped-features: u0,
        exorcised-features: u0,
        active: true
      }
    )
    (var-set project-counter new-id)
    (ok new-id)
  )
)

(define-public (report-ghost-feature
  (project-id uint)
  (title (string-ascii 256))
  (description (string-ascii 1000))
  (category uint))
  (let
    (
      (new-id (+ (var-get feature-counter) u1))
      (project (unwrap! (get-project project-id) err-not-found))
      (project-total (get total-features project))
    )
    (asserts! (<= category category-performance) err-invalid-category)
    (asserts! (>= category category-enhancement) err-invalid-category)
    (asserts! (get active project) err-unauthorized)
    
    (map-set features
      { feature-id: new-id }
      {
        project-id: project-id,
        reporter: tx-sender,
        title: title,
        description: description,
        category: category,
        reported-at: stacks-block-height,
        last-activity: stacks-block-height,
        status: status-haunting,
        upvotes: u0,
        downvotes: u0,
        is-active: true,
        resolved-at: none
      }
    )
    
    (map-set project-features
      { project-id: project-id, index: project-total }
      { feature-id: new-id }
    )
    
    (map-set projects
      { project-id: project-id }
      (merge project { total-features: (+ project-total u1) })
    )
    
    (var-set feature-counter new-id)
    (ok new-id)
  )
)

(define-public (investigate-feature (feature-id uint))
  (let
    (
      (feature (unwrap! (get-feature feature-id) err-not-found))
      (project (unwrap! (get-project (get project-id feature)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    (asserts! (is-eq (get status feature) status-haunting) err-invalid-status)
    
    (map-set features
      { feature-id: feature-id }
      (merge feature { 
        status: status-investigating,
        last-activity: stacks-block-height
      })
    )
    (ok true)
  )
)

(define-public (trap-feature (feature-id uint))
  (let
    (
      (feature (unwrap! (get-feature feature-id) err-not-found))
      (project (unwrap! (get-project (get project-id feature)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    (asserts! (is-eq (get status feature) status-investigating) err-invalid-status)
    
    (map-set features
      { feature-id: feature-id }
      (merge feature { 
        status: status-trapped,
        last-activity: stacks-block-height
      })
    )
    
    (map-set projects
      { project-id: (get project-id feature) }
      (merge project { trapped-features: (+ (get trapped-features project) u1) })
    )
    
    (ok true)
  )
)

(define-public (exorcise-feature (feature-id uint))
  (let
    (
      (feature (unwrap! (get-feature feature-id) err-not-found))
      (project (unwrap! (get-project (get project-id feature)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    (asserts! (is-eq (get status feature) status-trapped) err-invalid-status)
    
    (map-set features
      { feature-id: feature-id }
      (merge feature { 
        status: status-exorcised,
        last-activity: stacks-block-height,
        is-active: false,
        resolved-at: (some stacks-block-height)
      })
    )
    
    (map-set projects
      { project-id: (get project-id feature) }
      (merge project { exorcised-features: (+ (get exorcised-features project) u1) })
    )
    
    (ok true)
  )
)

(define-public (revive-feature (feature-id uint))
  (let
    (
      (feature (unwrap! (get-feature feature-id) err-not-found))
      (project (unwrap! (get-project (get project-id feature)) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    
    (map-set features
      { feature-id: feature-id }
      (merge feature { 
        status: status-revived,
        last-activity: stacks-block-height,
        is-active: true
      })
    )
    (ok true)
  )
)

(define-public (create-vote-session (feature-id uint) (duration uint))
  (let
    (
      (feature (unwrap! (get-feature feature-id) err-not-found))
      (project (unwrap! (get-project (get project-id feature)) err-not-found))
      (new-session-id (+ (var-get vote-session-counter) u1))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    
    (map-set vote-sessions
      { session-id: new-session-id }
      {
        feature-id: feature-id,
        created-by: tx-sender,
        created-at: stacks-block-height,
        ends-at: (+ stacks-block-height duration),
        total-votes: u0,
        keep-votes: u0,
        remove-votes: u0,
        is-open: true
      }
    )
    
    (var-set vote-session-counter new-session-id)
    (ok new-session-id)
  )
)

(define-public (vote-on-feature (session-id uint) (keep bool))
  (let
    (
      (session (unwrap! (get-vote-session session-id) err-not-found))
      (existing-vote (get-user-vote session-id tx-sender))
    )
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (get is-open session) err-voting-closed)
    (asserts! (< stacks-block-height (get ends-at session)) err-voting-closed)
    
    (map-set user-votes
      { session-id: session-id, voter: tx-sender }
      { vote: keep, voted-at: stacks-block-height }
    )
    
    (map-set vote-sessions
      { session-id: session-id }
      (merge session {
        total-votes: (+ (get total-votes session) u1),
        keep-votes: (if keep (+ (get keep-votes session) u1) (get keep-votes session)),
        remove-votes: (if (not keep) (+ (get remove-votes session) u1) (get remove-votes session))
      })
    )
    
    (ok true)
  )
)

(define-public (close-vote-session (session-id uint))
  (let
    (
      (session (unwrap! (get-vote-session session-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get created-by session)) err-unauthorized)
    (asserts! (get is-open session) err-voting-closed)
    
    (map-set vote-sessions
      { session-id: session-id }
      (merge session { is-open: false })
    )
    (ok true)
  )
)

(define-public (perform-cleanup 
  (project-id uint)
  (criteria (string-ascii 256))
  (count uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
      (new-cleanup-id (+ (var-get cleanup-counter) u1))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    
    (map-set cleanup-history
      { cleanup-id: new-cleanup-id }
      {
        project-id: project-id,
        performed-by: tx-sender,
        performed-at: stacks-block-height,
        features-cleaned: count,
        criteria: criteria
      }
    )
    
    (var-set cleanup-counter new-cleanup-id)
    (ok new-cleanup-id)
  )
)

(define-public (toggle-project-status (project-id uint))
  (let
    (
      (project (unwrap! (get-project project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner project)) err-unauthorized)
    
    (map-set projects
      { project-id: project-id }
      (merge project { active: (not (get active project)) })
    )
    (ok true)
  )
)

