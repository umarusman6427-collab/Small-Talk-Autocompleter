;; Awkward Silence Detector Smart Contract
;; Measures conversational latency and injects a safe compliment

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-INITIALIZED (err u101))
(define-constant ERR-NOT-INITIALIZED (err u102))
(define-constant ERR-INVALID-THRESHOLD (err u103))
(define-constant ERR-COMPLIMENT-NOT-FOUND (err u104))
(define-constant ERR-CONVERSATION-NOT-FOUND (err u105))
(define-constant ERR-INVALID-TIMESTAMP (err u106))
(define-constant ERR-USER-NOT-FOUND (err u107))

;; Default silence threshold in blocks (approximately 10 minutes)
(define-constant DEFAULT-SILENCE-THRESHOLD u100)

;; Data Variables
(define-data-var is-initialized bool false)
(define-data-var silence-threshold uint DEFAULT-SILENCE-THRESHOLD)
(define-data-var compliment-counter uint u0)
(define-data-var conversation-counter uint u0)

;; Data Maps
;; Store compliments with their metadata
(define-map compliments
  { compliment-id: uint }
  {
    text: (string-ascii 256),
    severity-level: uint,
    usage-count: uint,
    added-by: principal,
    active: bool
  }
)

;; Track conversations and their latest activity
(define-map conversations
  { conversation-id: uint }
  {
    participants: (list 10 principal),
    last-message-block: uint,
    message-count: uint,
    silence-detected-count: uint,
    created-at: uint
  }
)

;; Track user statistics
(define-map user-stats
  { user: principal }
  {
    total-messages: uint,
    awkward-silences-caused: uint,
    compliments-received: uint,
    reputation-score: uint
  }
)

;; Message history for each conversation
(define-map message-history
  { conversation-id: uint, message-index: uint }
  {
    sender: principal,
    timestamp: uint,
    silence-duration: uint
  }
)

;; Public Functions

;; Initialize the detector with custom parameters
(define-public (initialize-detector (threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get is-initialized)) ERR-ALREADY-INITIALIZED)
    (asserts! (> threshold u0) ERR-INVALID-THRESHOLD)
    (var-set silence-threshold threshold)
    (var-set is-initialized true)
    (ok true)
  )
)

;; Add a new compliment to the library
(define-public (add-compliment (text (string-ascii 256)) (severity uint))
  (let
    (
      (compliment-id (+ (var-get compliment-counter) u1))
    )
    (asserts! (var-get is-initialized) ERR-NOT-INITIALIZED)
    (map-set compliments
      { compliment-id: compliment-id }
      {
        text: text,
        severity-level: severity,
        usage-count: u0,
        added-by: tx-sender,
        active: true
      }
    )
    (var-set compliment-counter compliment-id)
    (ok compliment-id)
  )
)

;; Create a new conversation
(define-public (create-conversation (participants (list 10 principal)))
  (let
    (
      (conversation-id (+ (var-get conversation-counter) u1))
    )
    (asserts! (var-get is-initialized) ERR-NOT-INITIALIZED)
    (map-set conversations
      { conversation-id: conversation-id }
      {
        participants: participants,
        last-message-block: stacks-block-height,
        message-count: u0,
        silence-detected-count: u0,
        created-at: stacks-block-height
      }
    )
    (var-set conversation-counter conversation-id)
    (ok conversation-id)
  )
)

;; Record a message in a conversation
(define-public (record-message (conversation-id uint))
  (let
    (
      (conversation (unwrap! (map-get? conversations { conversation-id: conversation-id }) ERR-CONVERSATION-NOT-FOUND))
      (last-block (get last-message-block conversation))
      (silence-duration (- stacks-block-height last-block))
      (message-count (get message-count conversation))
      (is-silence (>= silence-duration (var-get silence-threshold)))
    )
    (asserts! (var-get is-initialized) ERR-NOT-INITIALIZED)
    
    ;; Update conversation
    (map-set conversations
      { conversation-id: conversation-id }
      (merge conversation {
        last-message-block: stacks-block-height,
        message-count: (+ message-count u1),
        silence-detected-count: (if is-silence 
          (+ (get silence-detected-count conversation) u1)
          (get silence-detected-count conversation)
        )
      })
    )
    
    ;; Record message in history
    (map-set message-history
      { conversation-id: conversation-id, message-index: message-count }
      {
        sender: tx-sender,
        timestamp: stacks-block-height,
        silence-duration: silence-duration
      }
    )
    
    ;; Update user stats
    (update-user-stats tx-sender is-silence)
    
    (ok {
      silence-detected: is-silence,
      silence-duration: silence-duration,
      message-index: message-count
    })
  )
)

;; Check if there's currently an awkward silence
(define-public (check-silence (conversation-id uint))
  (let
    (
      (conversation (unwrap! (map-get? conversations { conversation-id: conversation-id }) ERR-CONVERSATION-NOT-FOUND))
      (silence-duration (- stacks-block-height (get last-message-block conversation)))
      (is-awkward (>= silence-duration (var-get silence-threshold)))
    )
    (ok {
      is-awkward-silence: is-awkward,
      silence-duration: silence-duration,
      threshold: (var-get silence-threshold)
    })
  )
)

;; Get a compliment based on severity level
(define-public (get-compliment (severity uint))
  (let
    (
      (compliment-id (mod (+ severity stacks-block-height) (var-get compliment-counter)))
      (adjusted-id (if (is-eq compliment-id u0) u1 compliment-id))
      (compliment (unwrap! (map-get? compliments { compliment-id: adjusted-id }) ERR-COMPLIMENT-NOT-FOUND))
    )
    (asserts! (get active compliment) ERR-COMPLIMENT-NOT-FOUND)
    
    ;; Update usage count
    (map-set compliments
      { compliment-id: adjusted-id }
      (merge compliment { usage-count: (+ (get usage-count compliment) u1) })
    )
    
    (ok (get text compliment))
  )
)

;; Update silence threshold (owner only)
(define-public (update-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> new-threshold u0) ERR-INVALID-THRESHOLD)
    (var-set silence-threshold new-threshold)
    (ok true)
  )
)

;; Read-only functions

;; Get conversation details
(define-read-only (get-conversation (conversation-id uint))
  (ok (map-get? conversations { conversation-id: conversation-id }))
)

;; Get compliment details
(define-read-only (get-compliment-data (compliment-id uint))
  (ok (map-get? compliments { compliment-id: compliment-id }))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

;; Get current threshold
(define-read-only (get-threshold)
  (ok (var-get silence-threshold))
)

;; Get total compliments
(define-read-only (get-compliment-count)
  (ok (var-get compliment-counter))
)

;; Get total conversations
(define-read-only (get-conversation-count)
  (ok (var-get conversation-counter))
)

;; Private functions

;; Update user statistics
(define-private (update-user-stats (user principal) (caused-silence bool))
  (let
    (
      (current-stats (default-to 
        { total-messages: u0, awkward-silences-caused: u0, compliments-received: u0, reputation-score: u100 }
        (map-get? user-stats { user: user })
      ))
    )
    (map-set user-stats
      { user: user }
      {
        total-messages: (+ (get total-messages current-stats) u1),
        awkward-silences-caused: (if caused-silence 
          (+ (get awkward-silences-caused current-stats) u1)
          (get awkward-silences-caused current-stats)
        ),
        compliments-received: (get compliments-received current-stats),
        reputation-score: (if caused-silence
          (if (> (get reputation-score current-stats) u5) 
            (- (get reputation-score current-stats) u5)
            u0
          )
          (get reputation-score current-stats)
        )
      }
    )
  )
)

;; title: awkward-silence-detector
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

