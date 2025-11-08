;; Topic Escalation Throttle Smart Contract
;; Prevents jumping from 'nice day' to 'economic collapse' in 2 steps

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-ALREADY-INITIALIZED (err u201))
(define-constant ERR-NOT-INITIALIZED (err u202))
(define-constant ERR-TOPIC-NOT-FOUND (err u203))
(define-constant ERR-INVALID-SEVERITY (err u204))
(define-constant ERR-TRANSITION-TOO-STEEP (err u205))
(define-constant ERR-USER-NOT-FOUND (err u206))
(define-constant ERR-INVALID-STEP-LIMIT (err u207))
(define-constant ERR-CONVERSATION-NOT-FOUND (err u208))

;; Maximum allowed severity jump in one step
(define-constant MAX-SEVERITY-JUMP u3)
(define-constant MIN-SEVERITY u1)
(define-constant MAX-SEVERITY u10)

;; Data Variables
(define-data-var is-initialized bool false)
(define-data-var topic-counter uint u0)
(define-data-var conversation-counter uint u0)
(define-data-var max-step-limit uint u2)

;; Data Maps

;; Store topics with severity ratings
(define-map topics
  { topic-id: uint }
  {
    name: (string-ascii 128),
    description: (string-ascii 256),
    severity-level: uint,
    category: (string-ascii 64),
    registered-by: principal,
    active: bool
  }
)

;; Track conversation topic history
(define-map conversation-topics
  { conversation-id: uint }
  {
    participants: (list 10 principal),
    current-topic-id: uint,
    previous-topic-id: uint,
    transition-count: uint,
    violation-count: uint,
    created-at: uint
  }
)

;; Track topic transitions for analysis
(define-map topic-transitions
  { conversation-id: uint, transition-index: uint }
  {
    from-topic-id: uint,
    to-topic-id: uint,
    severity-jump: uint,
    was-allowed: bool,
    transitioned-by: principal,
    timestamp: uint
  }
)

;; User reputation and behavior tracking
(define-map user-behavior
  { user: principal }
  {
    total-transitions: uint,
    smooth-transitions: uint,
    steep-transitions: uint,
    reputation-score: uint,
    warnings-received: uint
  }
)

;; Topic name to ID lookup
(define-map topic-lookup
  { name: (string-ascii 128) }
  { topic-id: uint }
)

;; Public Functions

;; Initialize the throttle system
(define-public (initialize-throttle (step-limit uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get is-initialized)) ERR-ALREADY-INITIALIZED)
    (asserts! (> step-limit u0) ERR-INVALID-STEP-LIMIT)
    (var-set max-step-limit step-limit)
    (var-set is-initialized true)
    (ok true)
  )
)

;; Register a new topic with severity level
(define-public (register-topic (name (string-ascii 128)) (description (string-ascii 256)) (severity uint) (category (string-ascii 64)))
  (let
    (
      (topic-id (+ (var-get topic-counter) u1))
    )
    (asserts! (var-get is-initialized) ERR-NOT-INITIALIZED)
    (asserts! (and (>= severity MIN-SEVERITY) (<= severity MAX-SEVERITY)) ERR-INVALID-SEVERITY)
    
    (map-set topics
      { topic-id: topic-id }
      {
        name: name,
        description: description,
        severity-level: severity,
        category: category,
        registered-by: tx-sender,
        active: true
      }
    )
    
    (map-set topic-lookup
      { name: name }
      { topic-id: topic-id }
    )
    
    (var-set topic-counter topic-id)
    (ok topic-id)
  )
)

;; Start a new conversation with an initial topic
(define-public (start-conversation (participants (list 10 principal)) (initial-topic-id uint))
  (let
    (
      (conversation-id (+ (var-get conversation-counter) u1))
      (topic (unwrap! (map-get? topics { topic-id: initial-topic-id }) ERR-TOPIC-NOT-FOUND))
    )
    (asserts! (var-get is-initialized) ERR-NOT-INITIALIZED)
    (asserts! (get active topic) ERR-TOPIC-NOT-FOUND)
    
    (map-set conversation-topics
      { conversation-id: conversation-id }
      {
        participants: participants,
        current-topic-id: initial-topic-id,
        previous-topic-id: u0,
        transition-count: u0,
        violation-count: u0,
        created-at: stacks-block-height
      }
    )
    
    (var-set conversation-counter conversation-id)
    (ok conversation-id)
  )
)

;; Validate and record a topic transition
(define-public (record-topic-transition (conversation-id uint) (new-topic-id uint))
  (let
    (
      (conversation (unwrap! (map-get? conversation-topics { conversation-id: conversation-id }) ERR-CONVERSATION-NOT-FOUND))
      (current-topic-id (get current-topic-id conversation))
      (current-topic (unwrap! (map-get? topics { topic-id: current-topic-id }) ERR-TOPIC-NOT-FOUND))
      (new-topic (unwrap! (map-get? topics { topic-id: new-topic-id }) ERR-TOPIC-NOT-FOUND))
      (current-severity (get severity-level current-topic))
      (new-severity (get severity-level new-topic))
      (severity-jump (if (> new-severity current-severity) 
        (- new-severity current-severity)
        (- current-severity new-severity)
      ))
      (is-allowed (<= severity-jump MAX-SEVERITY-JUMP))
      (transition-count (get transition-count conversation))
    )
    (asserts! (var-get is-initialized) ERR-NOT-INITIALIZED)
    (asserts! (get active new-topic) ERR-TOPIC-NOT-FOUND)
    
    ;; Record the transition
    (map-set topic-transitions
      { conversation-id: conversation-id, transition-index: transition-count }
      {
        from-topic-id: current-topic-id,
        to-topic-id: new-topic-id,
        severity-jump: severity-jump,
        was-allowed: is-allowed,
        transitioned-by: tx-sender,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update conversation if transition is allowed
    (if is-allowed
      (begin
        (map-set conversation-topics
          { conversation-id: conversation-id }
          (merge conversation {
            current-topic-id: new-topic-id,
            previous-topic-id: current-topic-id,
            transition-count: (+ transition-count u1)
          })
        )
        (update-user-behavior tx-sender true)
      )
      (begin
        (map-set conversation-topics
          { conversation-id: conversation-id }
          (merge conversation {
            violation-count: (+ (get violation-count conversation) u1),
            transition-count: (+ transition-count u1)
          })
        )
        (update-user-behavior tx-sender false)
      )
    )
    
    (if is-allowed
      (ok { allowed: true, severity-jump: severity-jump })
      ERR-TRANSITION-TOO-STEEP
    )
  )
)

;; Validate a potential transition without recording it
(define-public (validate-transition (conversation-id uint) (new-topic-id uint))
  (let
    (
      (conversation (unwrap! (map-get? conversation-topics { conversation-id: conversation-id }) ERR-CONVERSATION-NOT-FOUND))
      (current-topic-id (get current-topic-id conversation))
      (current-topic (unwrap! (map-get? topics { topic-id: current-topic-id }) ERR-TOPIC-NOT-FOUND))
      (new-topic (unwrap! (map-get? topics { topic-id: new-topic-id }) ERR-TOPIC-NOT-FOUND))
      (current-severity (get severity-level current-topic))
      (new-severity (get severity-level new-topic))
      (severity-jump (if (> new-severity current-severity) 
        (- new-severity current-severity)
        (- current-severity new-severity)
      ))
      (is-allowed (<= severity-jump MAX-SEVERITY-JUMP))
    )
    (ok {
      allowed: is-allowed,
      severity-jump: severity-jump,
      current-severity: current-severity,
      new-severity: new-severity,
      max-allowed-jump: MAX-SEVERITY-JUMP
    })
  )
)

;; Adjust user reputation score (admin function)
(define-public (adjust-user-score (user principal) (adjustment int))
  (let
    (
      (current-behavior (default-to
        { total-transitions: u0, smooth-transitions: u0, steep-transitions: u0, reputation-score: u100, warnings-received: u0 }
        (map-get? user-behavior { user: user })
      ))
      (current-score (get reputation-score current-behavior))
      (new-score (if (> adjustment 0)
        (+ current-score (to-uint adjustment))
        (if (> current-score (to-uint (* adjustment -1)))
          (- current-score (to-uint (* adjustment -1)))
          u0
        )
      ))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set user-behavior
      { user: user }
      (merge current-behavior { reputation-score: new-score })
    )
    
    (ok new-score)
  )
)

;; Update topic status (admin function)
(define-public (update-topic-status (topic-id uint) (active bool))
  (let
    (
      (topic (unwrap! (map-get? topics { topic-id: topic-id }) ERR-TOPIC-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set topics
      { topic-id: topic-id }
      (merge topic { active: active })
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get topic details
(define-read-only (get-topic (topic-id uint))
  (ok (map-get? topics { topic-id: topic-id }))
)

;; Get topic ID by name
(define-read-only (get-topic-by-name (name (string-ascii 128)))
  (ok (map-get? topic-lookup { name: name }))
)

;; Get conversation details
(define-read-only (get-conversation-details (conversation-id uint))
  (ok (map-get? conversation-topics { conversation-id: conversation-id }))
)

;; Get user behavior stats
(define-read-only (get-user-behavior (user principal))
  (ok (map-get? user-behavior { user: user }))
)

;; Get transition history
(define-read-only (get-transition (conversation-id uint) (transition-index uint))
  (ok (map-get? topic-transitions { conversation-id: conversation-id, transition-index: transition-index }))
)

;; Get total topics registered
(define-read-only (get-topic-count)
  (ok (var-get topic-counter))
)

;; Get total conversations
(define-read-only (get-total-conversations)
  (ok (var-get conversation-counter))
)

;; Private Functions

;; Update user behavior tracking
(define-private (update-user-behavior (user principal) (was-smooth bool))
  (let
    (
      (current-behavior (default-to
        { total-transitions: u0, smooth-transitions: u0, steep-transitions: u0, reputation-score: u100, warnings-received: u0 }
        (map-get? user-behavior { user: user })
      ))
    )
    (map-set user-behavior
      { user: user }
      {
        total-transitions: (+ (get total-transitions current-behavior) u1),
        smooth-transitions: (if was-smooth
          (+ (get smooth-transitions current-behavior) u1)
          (get smooth-transitions current-behavior)
        ),
        steep-transitions: (if was-smooth
          (get steep-transitions current-behavior)
          (+ (get steep-transitions current-behavior) u1)
        ),
        reputation-score: (if was-smooth
          (+ (get reputation-score current-behavior) u2)
          (if (> (get reputation-score current-behavior) u10)
            (- (get reputation-score current-behavior) u10)
            u0
          )
        ),
        warnings-received: (if was-smooth
          (get warnings-received current-behavior)
          (+ (get warnings-received current-behavior) u1)
        )
      }
    )
  )
)

;; title: topic-escalation-throttle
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

