
;; title: Stakeholder Representation and Participation Smart Contract
;; version: 1.0.0
;; summary: Smart contract for managing stakeholder representation, delegation, and participation in governance
;; description: This contract handles stakeholder registration, reputation systems, delegation mechanisms,
;;              and participation tracking for decentralized governance frameworks.

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u600))
(define-constant ERR-STAKEHOLDER-NOT-FOUND (err u601))
(define-constant ERR-INVALID-PARAMETERS (err u602))
(define-constant ERR-ALREADY-REGISTERED (err u603))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u604))
(define-constant ERR-DELEGATION-NOT-FOUND (err u605))
(define-constant ERR-SELF-DELEGATION (err u606))

;; Stakeholder types
(define-constant STAKEHOLDER-INDIVIDUAL "individual")
(define-constant STAKEHOLDER-ORGANIZATION "organization")
(define-constant STAKEHOLDER-VALIDATOR "validator")
(define-constant STAKEHOLDER-DEVELOPER "developer")

;; Participation levels
(define-constant PARTICIPATION-BRONZE "bronze")
(define-constant PARTICIPATION-SILVER "silver")
(define-constant PARTICIPATION-GOLD "gold")
(define-constant PARTICIPATION-PLATINUM "platinum")

;; data vars
(define-data-var stakeholder-counter uint u0)
(define-data-var delegation-counter uint u0)
(define-data-var total-staked-tokens uint u0)
(define-data-var min-stake-requirement uint u100)
(define-data-var reputation-decay-rate uint u95) ;; 5% decay per period
(define-data-var contract-paused bool false)

;; data maps
(define-map stakeholders
  principal
  {
    stakeholder-id: uint,
    name: (string-ascii 100),
    stakeholder-type: (string-ascii 20),
    stake-amount: uint,
    reputation-score: uint,
    participation-level: (string-ascii 10),
    expertise-areas: (list 10 (string-ascii 30)),
    voting-power: uint,
    delegated-power: uint,
    total-proposals-created: uint,
    total-votes-cast: uint,
    registration-date: uint,
    last-activity: uint,
    is-active: bool,
    verification-status: bool
  }
)

(define-map stakeholder-delegations
  uint
  {
    delegator: principal,
    delegate: principal,
    delegation-amount: uint,
    delegation-type: (string-ascii 30),
    start-block: uint,
    end-block: (optional uint),
    conditions: (list 5 (string-ascii 100)),
    is-active: bool,
    created-at: uint
  }
)

(define-map reputation-history
  {stakeholder: principal, period: uint}
  {
    score: uint,
    activities: (list 10 (string-ascii 50)),
    rewards: uint,
    penalties: uint,
    calculated-at: uint
  }
)

(define-map participation-metrics
  principal
  {
    proposals-submitted: uint,
    votes-cast: uint,
    discussions-participated: uint,
    delegations-received: uint,
    delegations-given: uint,
    governance-score: uint,
    consistency-score: uint,
    impact-score: uint
  }
)

(define-map stakeholder-relationships
  {stakeholder1: principal, stakeholder2: principal}
  {
    relationship-type: (string-ascii 30),
    trust-level: uint,
    collaboration-history: uint,
    established-at: uint
  }
)

(define-map community-groups
  uint
  {
    name: (string-ascii 100),
    description: (string-ascii 300),
    creator: principal,
    members: (list 50 principal),
    expertise-focus: (string-ascii 50),
    voting-weight: uint,
    created-at: uint,
    is-active: bool
  }
)

;; public functions

;; Register as a new stakeholder
(define-public (register-stakeholder 
                (name (string-ascii 100))
                (stakeholder-type (string-ascii 20))
                (stake-amount uint)
                (expertise-areas (list 10 (string-ascii 30))))
  (let ((stakeholder-id (+ (var-get stakeholder-counter) u1)))
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? stakeholders tx-sender)) ERR-ALREADY-REGISTERED)
    (asserts! (>= stake-amount (var-get min-stake-requirement)) ERR-INVALID-PARAMETERS)
    (asserts! (> (len name) u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-valid-stakeholder-type stakeholder-type) ERR-INVALID-PARAMETERS)
    
    (map-set stakeholders tx-sender {
      stakeholder-id: stakeholder-id,
      name: name,
      stakeholder-type: stakeholder-type,
      stake-amount: stake-amount,
      reputation-score: u100, ;; Starting reputation
      participation-level: PARTICIPATION-BRONZE,
      expertise-areas: expertise-areas,
      voting-power: stake-amount,
      delegated-power: u0,
      total-proposals-created: u0,
      total-votes-cast: u0,
      registration-date: block-height,
      last-activity: block-height,
      is-active: true,
      verification-status: false
    })
    
    (map-set participation-metrics tx-sender {
      proposals-submitted: u0,
      votes-cast: u0,
      discussions-participated: u0,
      delegations-received: u0,
      delegations-given: u0,
      governance-score: u50,
      consistency-score: u50,
      impact-score: u50
    })
    
    (var-set stakeholder-counter stakeholder-id)
    (var-set total-staked-tokens (+ (var-get total-staked-tokens) stake-amount))
    (ok stakeholder-id)
  )
)

;; Create a delegation to another stakeholder
(define-public (create-delegation 
                (delegate principal)
                (delegation-amount uint)
                (delegation-type (string-ascii 30))
                (duration uint)
                (conditions (list 5 (string-ascii 100))))
  (let (
    (delegation-id (+ (var-get delegation-counter) u1))
    (delegator-info (unwrap! (map-get? stakeholders tx-sender) ERR-STAKEHOLDER-NOT-FOUND))
    (delegate-info (unwrap! (map-get? stakeholders delegate) ERR-STAKEHOLDER-NOT-FOUND))
  )
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    (asserts! (not (is-eq tx-sender delegate)) ERR-SELF-DELEGATION)
    (asserts! (<= delegation-amount (get voting-power delegator-info)) ERR-INVALID-PARAMETERS)
    (asserts! (> delegation-amount u0) ERR-INVALID-PARAMETERS)
    
    (map-set stakeholder-delegations delegation-id {
      delegator: tx-sender,
      delegate: delegate,
      delegation-amount: delegation-amount,
      delegation-type: delegation-type,
      start-block: block-height,
      end-block: (if (> duration u0) (some (+ block-height duration)) none),
      conditions: conditions,
      is-active: true,
      created-at: block-height
    })
    
    ;; Update delegator's voting power
    (map-set stakeholders tx-sender 
      (merge delegator-info {
        voting-power: (- (get voting-power delegator-info) delegation-amount),
        last-activity: block-height
      }))
    
    ;; Update delegate's delegated power
    (map-set stakeholders delegate 
      (merge delegate-info {
        delegated-power: (+ (get delegated-power delegate-info) delegation-amount),
        last-activity: block-height
      }))
    
    ;; Update participation metrics
    (unwrap! (update-delegation-metrics tx-sender delegate) ERR-INVALID-PARAMETERS)
    
    (var-set delegation-counter delegation-id)
    (ok delegation-id)
  )
)

;; Update stakeholder reputation based on activities
(define-public (update-reputation 
                (stakeholder principal)
                (activity-type (string-ascii 50))
                (impact-value uint))
  (let (
    (stakeholder-info (unwrap! (map-get? stakeholders stakeholder) ERR-STAKEHOLDER-NOT-FOUND))
    (current-reputation (get reputation-score stakeholder-info))
    (reputation-change (calculate-reputation-change activity-type impact-value))
    (new-reputation (+ current-reputation reputation-change))
  )
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    
    (map-set stakeholders stakeholder 
      (merge stakeholder-info {
        reputation-score: new-reputation,
        participation-level: (calculate-participation-level new-reputation),
        last-activity: block-height
      }))
    
    ;; Record reputation history
    (map-set reputation-history 
      {stakeholder: stakeholder, period: (/ block-height u1008)}
      {
        score: new-reputation,
        activities: (list activity-type),
        rewards: (if (> reputation-change u0) reputation-change u0),
        penalties: (if (< reputation-change u0) (- u0 reputation-change) u0),
        calculated-at: block-height
      })
    (ok new-reputation)
  )
)

;; Track participation in governance activities
(define-public (track-participation 
                (stakeholder principal)
                (activity-type (string-ascii 30))
                (activity-data uint))
  (let ((metrics (default-to 
    {proposals-submitted: u0, votes-cast: u0, discussions-participated: u0,
     delegations-received: u0, delegations-given: u0, governance-score: u50,
     consistency-score: u50, impact-score: u50}
    (map-get? participation-metrics stakeholder))))
    
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    
    (let (
      (new-metrics (if (is-eq activity-type "proposal")
                    (merge metrics {proposals-submitted: (+ (get proposals-submitted metrics) u1)})
                    (if (is-eq activity-type "vote")
                      (merge metrics {votes-cast: (+ (get votes-cast metrics) u1)})
                      (if (is-eq activity-type "discussion")
                        (merge metrics {discussions-participated: (+ (get discussions-participated metrics) u1)})
                        metrics))))
    )
      (map-set participation-metrics stakeholder new-metrics)
      (ok true)
    )
  )
)

;; Revoke an active delegation
(define-public (revoke-delegation 
                (delegation-id uint))
  (let (
    (delegation (unwrap! (map-get? stakeholder-delegations delegation-id) ERR-DELEGATION-NOT-FOUND))
    (delegator-info (unwrap! (map-get? stakeholders (get delegator delegation)) ERR-STAKEHOLDER-NOT-FOUND))
    (delegate-info (unwrap! (map-get? stakeholders (get delegate delegation)) ERR-STAKEHOLDER-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get delegator delegation)) ERR-UNAUTHORIZED)
    (asserts! (get is-active delegation) ERR-DELEGATION-NOT-FOUND)
    
    ;; Mark delegation as inactive
    (map-set stakeholder-delegations delegation-id 
      (merge delegation {is-active: false, end-block: (some block-height)}))
    
    ;; Restore voting power to delegator
    (map-set stakeholders (get delegator delegation)
      (merge delegator-info {
        voting-power: (+ (get voting-power delegator-info) (get delegation-amount delegation)),
        last-activity: block-height
      }))
    
    ;; Remove delegated power from delegate
    (map-set stakeholders (get delegate delegation)
      (merge delegate-info {
        delegated-power: (- (get delegated-power delegate-info) (get delegation-amount delegation)),
        last-activity: block-height
      }))
    
    (ok true)
  )
)

;; Update stakeholder profile
(define-public (update-stakeholder-profile 
                (name (string-ascii 100))
                (expertise-areas (list 10 (string-ascii 30))))
  (let ((stakeholder-info (unwrap! (map-get? stakeholders tx-sender) ERR-STAKEHOLDER-NOT-FOUND)))
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAMETERS)
    
    (map-set stakeholders tx-sender 
      (merge stakeholder-info {
        name: name,
        expertise-areas: expertise-areas,
        last-activity: block-height
      }))
    (ok true)
  )
)

;; read only functions

(define-read-only (get-stakeholder (stakeholder principal))
  (map-get? stakeholders stakeholder)
)

(define-read-only (get-delegation (delegation-id uint))
  (map-get? stakeholder-delegations delegation-id)
)

(define-read-only (get-participation-metrics (stakeholder principal))
  (map-get? participation-metrics stakeholder)
)

(define-read-only (get-reputation-history (stakeholder principal) (period uint))
  (map-get? reputation-history {stakeholder: stakeholder, period: period})
)

(define-read-only (calculate-total-voting-power (stakeholder principal))
  (let ((stakeholder-info (map-get? stakeholders stakeholder)))
    (match stakeholder-info
      info (+ (get voting-power info) (get delegated-power info))
      u0
    )
  )
)

(define-read-only (get-contract-stats)
  {
    total-stakeholders: (var-get stakeholder-counter),
    total-delegations: (var-get delegation-counter),
    total-staked-tokens: (var-get total-staked-tokens),
    min-stake-requirement: (var-get min-stake-requirement),
    contract-paused: (var-get contract-paused)
  }
)

;; private functions

(define-private (is-valid-stakeholder-type (stakeholder-type (string-ascii 20)))
  (or 
    (is-eq stakeholder-type STAKEHOLDER-INDIVIDUAL)
    (is-eq stakeholder-type STAKEHOLDER-ORGANIZATION)
    (is-eq stakeholder-type STAKEHOLDER-VALIDATOR)
    (is-eq stakeholder-type STAKEHOLDER-DEVELOPER)
  )
)

(define-private (calculate-participation-level (reputation uint))
  (if (>= reputation u1000)
    PARTICIPATION-PLATINUM
    (if (>= reputation u500)
      PARTICIPATION-GOLD
      (if (>= reputation u200)
        PARTICIPATION-SILVER
        PARTICIPATION-BRONZE
      )
    )
  )
)

(define-private (calculate-reputation-change (activity-type (string-ascii 50)) (impact-value uint))
  (if (is-eq activity-type "proposal-creation")
    (/ impact-value u10)
    (if (is-eq activity-type "vote-cast")
      u1
      (if (is-eq activity-type "delegation-received")
        u5
        u2
      )
    )
  )
)

(define-private (update-delegation-metrics (delegator principal) (delegate principal))
  (let (
    (delegator-metrics (default-to 
      {proposals-submitted: u0, votes-cast: u0, discussions-participated: u0,
       delegations-received: u0, delegations-given: u0, governance-score: u50,
       consistency-score: u50, impact-score: u50}
      (map-get? participation-metrics delegator)))
    (delegate-metrics (default-to 
      {proposals-submitted: u0, votes-cast: u0, discussions-participated: u0,
       delegations-received: u0, delegations-given: u0, governance-score: u50,
       consistency-score: u50, impact-score: u50}
      (map-get? participation-metrics delegate)))
  )
    ;; Update delegator metrics
    (map-set participation-metrics delegator 
      (merge delegator-metrics {delegations-given: (+ (get delegations-given delegator-metrics) u1)}))
    
    ;; Update delegate metrics
    (map-set participation-metrics delegate 
      (merge delegate-metrics {delegations-received: (+ (get delegations-received delegate-metrics) u1)}))
    (ok true)
  )
)

