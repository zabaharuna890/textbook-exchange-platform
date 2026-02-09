;; Decentralized Textbook Exchange Platform
;; A smart contract for secure peer-to-peer digital textbook swaps with access controls

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-params (err u104))
(define-constant err-expired (err u105))
(define-constant err-usage-exceeded (err u106))
(define-constant err-not-available (err u107))
(define-constant err-pending-request (err u108))
(define-constant err-invalid-status (err u109))

;; Data Variables
(define-data-var textbook-id-nonce uint u0)
(define-data-var access-request-id-nonce uint u0)
(define-data-var platform-fee uint u50) ;; Fee in basis points (0.5%)
(define-data-var total-textbooks-registered uint u0)
(define-data-var total-exchanges-completed uint u0)
(define-data-var current-epoch uint u1) ;; Monotonic logical time used for expirations

;; Data Maps

;; Textbook registry - stores all textbook metadata
(define-map textbooks
  { textbook-id: uint }
  {
    owner: principal,
    title: (string-ascii 100),
    author: (string-ascii 100),
    isbn: (string-ascii 20),
    subject: (string-ascii 50),
    publication-year: uint,
    edition: uint,
    available: bool,
    total-pages: uint,
    created-at: uint,
    times-shared: uint
  }
)

;; Access permissions - tracks who has access to which textbooks
(define-map access-permissions
  { textbook-id: uint, accessor: principal }
  {
    granted-at: uint,
    expires-at: uint,
    max-uses: uint,
    uses-remaining: uint,
    active: bool,
    granted-by: principal
  }
)

;; Access requests - pending requests for textbook access
(define-map access-requests
  { request-id: uint }
  {
    textbook-id: uint,
    requester: principal,
    requested-at: uint,
    status: (string-ascii 20),
    message: (string-ascii 200),
    proposed-duration: uint,
    proposed-uses: uint
  }
)

;; User reputation scores
(define-map user-reputation
  { user: principal }
  {
    total-books-shared: uint,
    total-books-accessed: uint,
    successful-exchanges: uint,
    reputation-score: uint,
    joined-at: uint
  }
)

;; Usage logs for audit trail
(define-map usage-logs
  { textbook-id: uint, accessor: principal, log-index: uint }
  {
    accessed-at: uint,
    access-type: (string-ascii 20),
    duration-minutes: uint
  }
)

;; Ownership history
(define-map ownership-history
  { textbook-id: uint, transfer-index: uint }
  {
    from: principal,
    to: principal,
    transferred-at: uint
  }
)

;; Transfer counters per textbook
(define-map transfer-counters
  { textbook-id: uint }
  { count: uint }
)

;; User's textbook index for quick lookup
(define-map user-textbooks
  { owner: principal, index: uint }
  { textbook-id: uint }
)

(define-map user-textbook-count
  { owner: principal }
  { count: uint }
)

;; Private Functions

(define-private (now)
  (var-get current-epoch)
)

(define-private (advance-time (d uint))
  (var-set current-epoch (+ (var-get current-epoch) d))
)

(define-private (is-textbook-owner (textbook-id uint) (user principal))
  (match (map-get? textbooks { textbook-id: textbook-id })
    textbook (is-eq (get owner textbook) user)
    false
  )
)

(define-private (has-valid-access (textbook-id uint) (user principal))
  (match (map-get? access-permissions { textbook-id: textbook-id, accessor: user })
    permission 
      (and 
        (get active permission)
        (> (get uses-remaining permission) u0)
        (< (now) (get expires-at permission))
      )
    false
  )
)

(define-private (increment-textbook-nonce)
  (let ((current-id (var-get textbook-id-nonce)))
    (var-set textbook-id-nonce (+ current-id u1))
    current-id
  )
)

(define-private (increment-request-nonce)
  (let ((current-id (var-get access-request-id-nonce)))
    (var-set access-request-id-nonce (+ current-id u1))
    current-id
  )
)

(define-private (update-user-reputation (user principal) (books-shared uint) (books-accessed uint) (exchanges uint))
  (let (
    (current-rep (default-to 
      { total-books-shared: u0, total-books-accessed: u0, successful-exchanges: u0, reputation-score: u0, joined-at: (now) }
      (map-get? user-reputation { user: user })
    ))
  )
    (map-set user-reputation
      { user: user }
      {
        total-books-shared: (+ (get total-books-shared current-rep) books-shared),
        total-books-accessed: (+ (get total-books-accessed current-rep) books-accessed),
        successful-exchanges: (+ (get successful-exchanges current-rep) exchanges),
        reputation-score: (calculate-reputation-score 
          (+ (get total-books-shared current-rep) books-shared)
          (+ (get successful-exchanges current-rep) exchanges)
        ),
        joined-at: (get joined-at current-rep)
      }
    )
  )
)

(define-private (calculate-reputation-score (books-shared uint) (successful-exchanges uint))
  (+ (* books-shared u10) (* successful-exchanges u5))
)

;; Public Functions

;; Register a new textbook
(define-public (register-textbook 
  (title (string-ascii 100))
  (author (string-ascii 100))
  (isbn (string-ascii 20))
  (subject (string-ascii 50))
  (publication-year uint)
  (edition uint)
  (total-pages uint)
)
  (begin
    (advance-time u1)
    (let (
      (t (now))
      (textbook-id (increment-textbook-nonce))
      (user-count (default-to { count: u0 } (map-get? user-textbook-count { owner: tx-sender })))
    )
      (asserts! (> (len title) u0) err-invalid-params)
      (asserts! (> (len author) u0) err-invalid-params)
      (asserts! (> total-pages u0) err-invalid-params)
      
      (map-set textbooks
        { textbook-id: textbook-id }
        {
          owner: tx-sender,
          title: title,
          author: author,
          isbn: isbn,
          subject: subject,
          publication-year: publication-year,
          edition: edition,
          available: true,
          total-pages: total-pages,
          created-at: t,
          times-shared: u0
        }
      )
      
      ;; Update user's textbook index
      (map-set user-textbooks
        { owner: tx-sender, index: (get count user-count) }
        { textbook-id: textbook-id }
      )
      
      (map-set user-textbook-count
        { owner: tx-sender }
        { count: (+ (get count user-count) u1) }
      )
      
      (var-set total-textbooks-registered (+ (var-get total-textbooks-registered) u1))
      (update-user-reputation tx-sender u1 u0 u0)
      
      (ok textbook-id)
    )
  )
)

;; Request access to a textbook
(define-public (request-access 
  (textbook-id uint)
  (message (string-ascii 200))
  (duration-blocks uint)
  (requested-uses uint)
)
  (begin
    (advance-time u1)
    (let (
      (t (now))
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
      (request-id (increment-request-nonce))
    )
      (asserts! (get available textbook) err-not-available)
      (asserts! (not (is-eq (get owner textbook) tx-sender)) err-invalid-params)
      (asserts! (> duration-blocks u0) err-invalid-params)
      (asserts! (> requested-uses u0) err-invalid-params)
      (asserts! (<= requested-uses u100) err-invalid-params)
      
      (map-set access-requests
        { request-id: request-id }
        {
          textbook-id: textbook-id,
          requester: tx-sender,
          requested-at: t,
          status: "pending",
          message: message,
          proposed-duration: duration-blocks,
          proposed-uses: requested-uses
        }
      )
      
      (ok request-id)
    )
  )
)

;; Approve access request
(define-public (approve-access-request (request-id uint))
  (begin
    (advance-time u1)
    (let (
      (t (now))
      (request (unwrap! (map-get? access-requests { request-id: request-id }) err-not-found))
      (textbook (unwrap! (map-get? textbooks { textbook-id: (get textbook-id request) }) err-not-found))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      (asserts! (is-eq (get status request) "pending") err-invalid-status)
      
      ;; Grant access
      (map-set access-permissions
        { textbook-id: (get textbook-id request), accessor: (get requester request) }
        {
          granted-at: t,
          expires-at: (+ t (get proposed-duration request)),
          max-uses: (get proposed-uses request),
          uses-remaining: (get proposed-uses request),
          active: true,
          granted-by: tx-sender
        }
      )
      
      ;; Update request status
      (map-set access-requests
        { request-id: request-id }
        (merge request { status: "approved" })
      )
      
      ;; Update statistics
      (map-set textbooks
        { textbook-id: (get textbook-id request) }
        (merge textbook { times-shared: (+ (get times-shared textbook) u1) })
      )
      
      (var-set total-exchanges-completed (+ (var-get total-exchanges-completed) u1))
      (update-user-reputation (get requester request) u0 u1 u1)
      (update-user-reputation tx-sender u0 u0 u1)
      
      (ok true)
    )
  )
)

;; Deny access request
(define-public (deny-access-request (request-id uint))
  (begin
    (advance-time u1)
    (let (
      (request (unwrap! (map-get? access-requests { request-id: request-id }) err-not-found))
      (textbook (unwrap! (map-get? textbooks { textbook-id: (get textbook-id request) }) err-not-found))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      (asserts! (is-eq (get status request) "pending") err-invalid-status)
      
      (map-set access-requests
        { request-id: request-id }
        (merge request { status: "denied" })
      )
      
      (ok true)
    )
  )
)

;; Record usage of a textbook
(define-public (record-usage 
  (textbook-id uint)
  (access-type (string-ascii 20))
  (duration-minutes uint)
)
  (begin
    (advance-time u1)
    (let (
      (t (now))
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
      (permission (unwrap! (map-get? access-permissions { textbook-id: textbook-id, accessor: tx-sender }) err-unauthorized))
    )
      (asserts! (get active permission) err-unauthorized)
      (asserts! (< t (get expires-at permission)) err-expired)
      (asserts! (> (get uses-remaining permission) u0) err-usage-exceeded)
      
      ;; Update permission usage
      (map-set access-permissions
        { textbook-id: textbook-id, accessor: tx-sender }
        (merge permission { uses-remaining: (- (get uses-remaining permission) u1) })
      )
      
      ;; Log usage
      (map-set usage-logs
        { textbook-id: textbook-id, accessor: tx-sender, log-index: (- (get max-uses permission) (get uses-remaining permission)) }
        {
          accessed-at: t,
          access-type: access-type,
          duration-minutes: duration-minutes
        }
      )
      
      (ok true)
    )
  )
)

;; Revoke access permission
(define-public (revoke-access (textbook-id uint) (accessor principal))
  (begin
    (advance-time u1)
    (let (
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
      (permission (unwrap! (map-get? access-permissions { textbook-id: textbook-id, accessor: accessor }) err-not-found))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      
      (map-set access-permissions
        { textbook-id: textbook-id, accessor: accessor }
        (merge permission { active: false, uses-remaining: u0 })
      )
      
      (ok true)
    )
  )
)

;; Update textbook availability
(define-public (update-availability (textbook-id uint) (available bool))
  (begin
    (advance-time u1)
    (let (
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      
      (map-set textbooks
        { textbook-id: textbook-id }
        (merge textbook { available: available })
      )
      
      (ok true)
    )
  )
)

;; Transfer textbook ownership
(define-public (transfer-ownership (textbook-id uint) (new-owner principal))
  (begin
    (advance-time u1)
    (let (
      (t (now))
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
      (tc (default-to { count: u0 } (map-get? transfer-counters { textbook-id: textbook-id })))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      (asserts! (not (is-eq new-owner tx-sender)) err-invalid-params)
      
      ;; Record transfer in history
      (map-set ownership-history
        { textbook-id: textbook-id, transfer-index: (get count tc) }
        {
          from: tx-sender,
          to: new-owner,
          transferred-at: t
        }
      )
      
      ;; Increment transfer counter
      (map-set transfer-counters { textbook-id: textbook-id } { count: (+ (get count tc) u1) })
      
      ;; Update textbook owner
      (map-set textbooks
        { textbook-id: textbook-id }
        (merge textbook { owner: new-owner })
      )
      
      (ok true)
    )
  )
)

;; Update textbook metadata
(define-public (update-textbook-info
  (textbook-id uint)
  (title (string-ascii 100))
  (author (string-ascii 100))
  (subject (string-ascii 50))
)
  (begin
    (advance-time u1)
    (let (
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      (asserts! (> (len title) u0) err-invalid-params)
      
      (map-set textbooks
        { textbook-id: textbook-id }
        (merge textbook { title: title, author: author, subject: subject })
      )
      
      (ok true)
    )
  )
)

;; Extend access duration
(define-public (extend-access (textbook-id uint) (accessor principal) (additional-blocks uint))
  (begin
    (advance-time u1)
    (let (
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
      (permission (unwrap! (map-get? access-permissions { textbook-id: textbook-id, accessor: accessor }) err-not-found))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      (asserts! (get active permission) err-invalid-status)
      (asserts! (> additional-blocks u0) err-invalid-params)
      
      (map-set access-permissions
        { textbook-id: textbook-id, accessor: accessor }
        (merge permission { expires-at: (+ (get expires-at permission) additional-blocks) })
      )
      
      (ok true)
    )
  )
)

;; Add more usage allowance
(define-public (add-usage-allowance (textbook-id uint) (accessor principal) (additional-uses uint))
  (begin
    (advance-time u1)
    (let (
      (textbook (unwrap! (map-get? textbooks { textbook-id: textbook-id }) err-not-found))
      (permission (unwrap! (map-get? access-permissions { textbook-id: textbook-id, accessor: accessor }) err-not-found))
    )
      (asserts! (is-eq (get owner textbook) tx-sender) err-unauthorized)
      (asserts! (get active permission) err-invalid-status)
      (asserts! (> additional-uses u0) err-invalid-params)
      
      (map-set access-permissions
        { textbook-id: textbook-id, accessor: accessor }
        (merge permission { 
          uses-remaining: (+ (get uses-remaining permission) additional-uses),
          max-uses: (+ (get max-uses permission) additional-uses)
        })
      )
      
      (ok true)
    )
  )
)

;; Read-only Functions

(define-read-only (get-textbook (textbook-id uint))
  (ok (map-get? textbooks { textbook-id: textbook-id }))
)

(define-read-only (get-access-permission (textbook-id uint) (accessor principal))
  (ok (map-get? access-permissions { textbook-id: textbook-id, accessor: accessor }))
)

(define-read-only (get-access-request (request-id uint))
  (ok (map-get? access-requests { request-id: request-id }))
)

(define-read-only (get-user-reputation (user principal))
  (ok (map-get? user-reputation { user: user }))
)

(define-read-only (get-usage-log (textbook-id uint) (accessor principal) (log-index uint))
  (ok (map-get? usage-logs { textbook-id: textbook-id, accessor: accessor, log-index: log-index }))
)

(define-read-only (get-ownership-history (textbook-id uint) (transfer-index uint))
  (ok (map-get? ownership-history { textbook-id: textbook-id, transfer-index: transfer-index }))
)

(define-read-only (get-user-textbook (owner principal) (index uint))
  (ok (map-get? user-textbooks { owner: owner, index: index }))
)

(define-read-only (get-user-textbook-count (owner principal))
  (ok (default-to { count: u0 } (map-get? user-textbook-count { owner: owner })))
)

(define-read-only (get-platform-stats)
  (ok {
    total-textbooks: (var-get total-textbooks-registered),
    total-exchanges: (var-get total-exchanges-completed),
    platform-fee: (var-get platform-fee)
  })
)

(define-read-only (check-access (textbook-id uint) (user principal))
  (ok (has-valid-access textbook-id user))
)

(define-read-only (is-owner (textbook-id uint) (user principal))
  (ok (is-textbook-owner textbook-id user))
)

(define-read-only (get-current-textbook-id)
  (ok (var-get textbook-id-nonce))
)

(define-read-only (get-current-request-id)
  (ok (var-get access-request-id-nonce))
)

(define-read-only (get-transfer-count (textbook-id uint))
  (ok (default-to { count: u0 } (map-get? transfer-counters { textbook-id: textbook-id })))
)

;; title: textbook-exchange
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

