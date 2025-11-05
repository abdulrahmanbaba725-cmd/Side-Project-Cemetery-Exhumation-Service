;; readme-archaeology-kit
;; Carbon-dates TODOs and migrates hopes to issues

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-priority (err u105))

;; Status constants
(define-constant status-discovered u1)
(define-constant status-cataloged u2)
(define-constant status-migrated u3)
(define-constant status-archived u4)

;; Priority levels
(define-constant priority-low u1)
(define-constant priority-medium u2)
(define-constant priority-high u3)
(define-constant priority-critical u4)

;; Data vars
(define-data-var todo-counter uint u0)
(define-data-var repository-counter uint u0)
(define-data-var migration-counter uint u0)

;; Data maps
(define-map todos
  { todo-id: uint }
  {
    repository-id: uint,
    discoverer: principal,
    content: (string-ascii 500),
    file-path: (string-ascii 256),
    line-number: uint,
    discovered-at: uint,
    status: uint,
    priority: uint,
    issue-number: (optional uint),
    archived-at: (optional uint)
  }
)

(define-map repositories
  { repository-id: uint }
  {
    owner: principal,
    name: (string-ascii 128),
    url: (string-ascii 256),
    registered-at: uint,
    total-todos: uint,
    migrated-todos: uint,
    active: bool
  }
)

(define-map migrations
  { migration-id: uint }
  {
    todo-id: uint,
    repository-id: uint,
    migrated-by: principal,
    migrated-at: uint,
    issue-number: uint,
    issue-url: (string-ascii 256)
  }
)

(define-map repository-todos
  { repository-id: uint, index: uint }
  { todo-id: uint }
)

(define-map user-discoveries
  { user: principal, index: uint }
  { todo-id: uint }
)

;; Read-only functions
(define-read-only (get-todo (todo-id uint))
  (map-get? todos { todo-id: todo-id })
)

(define-read-only (get-repository (repository-id uint))
  (map-get? repositories { repository-id: repository-id })
)

(define-read-only (get-migration (migration-id uint))
  (map-get? migrations { migration-id: migration-id })
)

(define-read-only (get-todo-counter)
  (ok (var-get todo-counter))
)

(define-read-only (get-repository-counter)
  (ok (var-get repository-counter))
)

(define-read-only (get-migration-counter)
  (ok (var-get migration-counter))
)

(define-read-only (get-repository-todo (repository-id uint) (index uint))
  (map-get? repository-todos { repository-id: repository-id, index: index })
)

(define-read-only (get-user-discovery (user principal) (index uint))
  (map-get? user-discoveries { user: user, index: index })
)

;; Public functions
(define-public (register-repository (name (string-ascii 128)) (url (string-ascii 256)))
  (let
    (
      (new-id (+ (var-get repository-counter) u1))
    )
    (map-set repositories
      { repository-id: new-id }
      {
        owner: tx-sender,
        name: name,
        url: url,
        registered-at: stacks-block-height,
        total-todos: u0,
        migrated-todos: u0,
        active: true
      }
    )
    (var-set repository-counter new-id)
    (ok new-id)
  )
)

(define-public (discover-todo 
  (repository-id uint)
  (content (string-ascii 500))
  (file-path (string-ascii 256))
  (line-number uint)
  (priority uint))
  (let
    (
      (new-id (+ (var-get todo-counter) u1))
      (repo (unwrap! (get-repository repository-id) err-not-found))
      (repo-total (get total-todos repo))
    )
    (asserts! (<= priority priority-critical) err-invalid-priority)
    (asserts! (>= priority priority-low) err-invalid-priority)
    
    (map-set todos
      { todo-id: new-id }
      {
        repository-id: repository-id,
        discoverer: tx-sender,
        content: content,
        file-path: file-path,
        line-number: line-number,
        discovered-at: stacks-block-height,
        status: status-discovered,
        priority: priority,
        issue-number: none,
        archived-at: none
      }
    )
    
    (map-set repository-todos
      { repository-id: repository-id, index: repo-total }
      { todo-id: new-id }
    )
    
    (map-set repositories
      { repository-id: repository-id }
      (merge repo { total-todos: (+ repo-total u1) })
    )
    
    (var-set todo-counter new-id)
    (ok new-id)
  )
)

(define-public (catalog-todo (todo-id uint))
  (let
    (
      (todo (unwrap! (get-todo todo-id) err-not-found))
    )
    (asserts! (is-eq (get status todo) status-discovered) err-invalid-status)
    
    (map-set todos
      { todo-id: todo-id }
      (merge todo { status: status-cataloged })
    )
    (ok true)
  )
)

(define-public (migrate-todo-to-issue 
  (todo-id uint)
  (issue-number uint)
  (issue-url (string-ascii 256)))
  (let
    (
      (todo (unwrap! (get-todo todo-id) err-not-found))
      (repo (unwrap! (get-repository (get repository-id todo)) err-not-found))
      (new-migration-id (+ (var-get migration-counter) u1))
    )
    (asserts! (or 
      (is-eq tx-sender (get owner repo))
      (is-eq tx-sender (get discoverer todo))
    ) err-unauthorized)
    
    (map-set todos
      { todo-id: todo-id }
      (merge todo { 
        status: status-migrated,
        issue-number: (some issue-number)
      })
    )
    
    (map-set migrations
      { migration-id: new-migration-id }
      {
        todo-id: todo-id,
        repository-id: (get repository-id todo),
        migrated-by: tx-sender,
        migrated-at: stacks-block-height,
        issue-number: issue-number,
        issue-url: issue-url
      }
    )
    
    (map-set repositories
      { repository-id: (get repository-id todo) }
      (merge repo { migrated-todos: (+ (get migrated-todos repo) u1) })
    )
    
    (var-set migration-counter new-migration-id)
    (ok new-migration-id)
  )
)

(define-public (archive-todo (todo-id uint))
  (let
    (
      (todo (unwrap! (get-todo todo-id) err-not-found))
      (repo (unwrap! (get-repository (get repository-id todo)) err-not-found))
    )
    (asserts! (or
      (is-eq tx-sender (get owner repo))
      (is-eq tx-sender (get discoverer todo))
    ) err-unauthorized)
    
    (map-set todos
      { todo-id: todo-id }
      (merge todo { 
        status: status-archived,
        archived-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

(define-public (update-todo-priority (todo-id uint) (new-priority uint))
  (let
    (
      (todo (unwrap! (get-todo todo-id) err-not-found))
      (repo (unwrap! (get-repository (get repository-id todo)) err-not-found))
    )
    (asserts! (<= new-priority priority-critical) err-invalid-priority)
    (asserts! (>= new-priority priority-low) err-invalid-priority)
    (asserts! (or
      (is-eq tx-sender (get owner repo))
      (is-eq tx-sender (get discoverer todo))
    ) err-unauthorized)
    
    (map-set todos
      { todo-id: todo-id }
      (merge todo { priority: new-priority })
    )
    (ok true)
  )
)

(define-public (toggle-repository-status (repository-id uint))
  (let
    (
      (repo (unwrap! (get-repository repository-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner repo)) err-unauthorized)
    
    (map-set repositories
      { repository-id: repository-id }
      (merge repo { active: (not (get active repo)) })
    )
    (ok true)
  )
)

