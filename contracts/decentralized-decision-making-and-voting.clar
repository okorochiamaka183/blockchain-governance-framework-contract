
;; title: Decentralized Decision Making and Voting Smart Contract
;; version: 1.0.0
;; summary: Smart contract for decentralized governance, proposal management, and voting mechanisms
;; description: This contract provides comprehensive governance capabilities including proposal creation,
;;              voting mechanisms, consensus building, and automated execution of approved decisions.

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u500))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u501))
(define-constant ERR-VOTING-CLOSED (err u502))
(define-constant ERR-ALREADY-VOTED (err u503))
(define-constant ERR-INSUFFICIENT-STAKE (err u504))
(define-constant ERR-INVALID-PARAMETERS (err u505))
(define-constant ERR-EXECUTION-FAILED (err u506))
(define-constant ERR-INVALID-VOTING-PERIOD (err u507))
(define-constant ERR-PROPOSAL-EXPIRED (err u508))

;; Proposal status definitions
(define-constant STATUS-DRAFT "draft")
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-PASSED "passed")
(define-constant STATUS-REJECTED "rejected")
(define-constant STATUS-EXECUTED "executed")
(define-constant STATUS-EXPIRED "expired")

;; Vote types
(define-constant VOTE-YES "yes")
(define-constant VOTE-NO "no")
(define-constant VOTE-ABSTAIN "abstain")

;; Voting mechanisms
(define-constant VOTING-SIMPLE "simple")
(define-constant VOTING-QUADRATIC "quadratic")
(define-constant VOTING-WEIGHTED "weighted")

;; data vars
(define-data-var proposal-counter uint u0)
(define-data-var vote-counter uint u0)
(define-data-var governance-token-supply uint u1000000)
(define-data-var min-proposal-deposit uint u1000)
(define-data-var default-voting-period uint u1008) ;; ~1 week in blocks
(define-data-var quorum-threshold uint u20) ;; 20% minimum participation
(define-data-var contract-paused bool false)

;; data maps
(define-map governance-proposals
  uint
  {
    title: (string-ascii 100),
    description: (string-ascii 1000),
    proposer: principal,
    proposal-type: (string-ascii 50),
    voting-mechanism: (string-ascii 20),
    start-block: uint,
    end-block: uint,
    deposit: uint,
    execution-payload: (optional (string-ascii 500)),
    status: (string-ascii 20),
    total-votes: uint,
    yes-votes: uint,
    no-votes: uint,
    abstain-votes: uint,
    created-at: uint,
    executed-at: (optional uint)
  }
)

(define-map proposal-votes
  {proposal-id: uint, voter: principal}
  {
    vote-type: (string-ascii 10),
    voting-power: uint,
    rationale: (string-ascii 300),
    voted-at: uint,
    delegate: (optional principal)
  }
)

(define-map voting-delegations
  {delegator: principal, proposal-id: uint}
  {
    delegate: principal,
    voting-power: uint,
    delegation-type: (string-ascii 20),
    delegated-at: uint,
    is-active: bool
  }
)

(define-map governance-parameters
  (string-ascii 50)
  {
    value: uint,
    description: (string-ascii 200),
    last-updated: uint,
    updated-by: principal
  }
)

(define-map proposal-execution-results
  uint
  {
    execution-successful: bool,
    execution-timestamp: uint,
    gas-used: uint,
    execution-details: (string-ascii 500),
    executor: principal
  }
)

(define-map stakeholder-voting-power
  principal
  {
    base-power: uint,
    reputation-multiplier: uint,
    delegated-power: uint,
    locked-tokens: uint,
    participation-score: uint,
    last-updated: uint
  }
)

;; public functions

;; Create a new governance proposal
(define-public (create-proposal 
                (title (string-ascii 100))
                (description (string-ascii 1000))
                (proposal-type (string-ascii 50))
                (voting-mechanism (string-ascii 20))
                (voting-period uint)
                (execution-payload (optional (string-ascii 500))))
  (let (
    (proposal-id (+ (var-get proposal-counter) u1))
    (proposer-stake (get-stakeholder-power tx-sender))
    (end-block (+ block-height voting-period))
  )
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    (asserts! (>= proposer-stake (var-get min-proposal-deposit)) ERR-INSUFFICIENT-STAKE)
    (asserts! (> (len title) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> voting-period u0) ERR-INVALID-VOTING-PERIOD)
    (asserts! (is-valid-voting-mechanism voting-mechanism) ERR-INVALID-PARAMETERS)
    
    (map-set governance-proposals proposal-id {
      title: title,
      description: description,
      proposer: tx-sender,
      proposal-type: proposal-type,
      voting-mechanism: voting-mechanism,
      start-block: block-height,
      end-block: end-block,
      deposit: (var-get min-proposal-deposit),
      execution-payload: execution-payload,
      status: STATUS-ACTIVE,
      total-votes: u0,
      yes-votes: u0,
      no-votes: u0,
      abstain-votes: u0,
      created-at: block-height,
      executed-at: none
    })
    
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

;; Cast a vote on a proposal
(define-public (cast-vote 
                (proposal-id uint)
                (vote-type (string-ascii 10))
                (rationale (string-ascii 300)))
  (let (
    (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (voter-power (get-stakeholder-power tx-sender))
    (vote-weight (calculate-vote-weight proposal-id tx-sender voter-power))
  )
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    (asserts! (< block-height (get end-block proposal)) ERR-VOTING-CLOSED)
    (asserts! (is-eq (get status proposal) STATUS-ACTIVE) ERR-VOTING-CLOSED)
    (asserts! (is-none (map-get? proposal-votes {proposal-id: proposal-id, voter: tx-sender})) ERR-ALREADY-VOTED)
    (asserts! (> voter-power u0) ERR-INSUFFICIENT-STAKE)
    (asserts! (is-valid-vote-type vote-type) ERR-INVALID-PARAMETERS)
    
    ;; Record the vote
    (map-set proposal-votes {proposal-id: proposal-id, voter: tx-sender} {
      vote-type: vote-type,
      voting-power: vote-weight,
      rationale: rationale,
      voted-at: block-height,
      delegate: none
    })
    
    ;; Update proposal vote counts
    (let (
      (new-total (+ (get total-votes proposal) vote-weight))
      (new-yes (if (is-eq vote-type VOTE-YES) (+ (get yes-votes proposal) vote-weight) (get yes-votes proposal)))
      (new-no (if (is-eq vote-type VOTE-NO) (+ (get no-votes proposal) vote-weight) (get no-votes proposal)))
      (new-abstain (if (is-eq vote-type VOTE-ABSTAIN) (+ (get abstain-votes proposal) vote-weight) (get abstain-votes proposal)))
    )
      (map-set governance-proposals proposal-id 
        (merge proposal {
          total-votes: new-total,
          yes-votes: new-yes,
          no-votes: new-no,
          abstain-votes: new-abstain
        }))
    )
    
    ;; Check if proposal should be finalized
    (try! (check-proposal-finalization proposal-id))
    (var-set vote-counter (+ (var-get vote-counter) u1))
    (ok true)
  )
)

;; Delegate voting power to another address
(define-public (delegate-voting-power 
                (proposal-id uint)
                (delegate principal)
                (delegation-type (string-ascii 20)))
  (let (
    (delegator-power (get-stakeholder-power tx-sender))
    (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    (asserts! (< block-height (get end-block proposal)) ERR-VOTING-CLOSED)
    (asserts! (> delegator-power u0) ERR-INSUFFICIENT-STAKE)
    (asserts! (not (is-eq tx-sender delegate)) ERR-INVALID-PARAMETERS)
    
    (map-set voting-delegations {delegator: tx-sender, proposal-id: proposal-id} {
      delegate: delegate,
      voting-power: delegator-power,
      delegation-type: delegation-type,
      delegated-at: block-height,
      is-active: true
    })
    (ok true)
  )
)

;; Execute an approved proposal
(define-public (execute-proposal 
                (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (approval-percentage (calculate-approval-percentage proposal-id))
  )
    (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS-PASSED) ERR-EXECUTION-FAILED)
    (asserts! (>= approval-percentage u50) ERR-EXECUTION-FAILED)
    (asserts! (>= block-height (get end-block proposal)) ERR-VOTING-CLOSED)
    
    ;; Mark proposal as executed
    (map-set governance-proposals proposal-id 
      (merge proposal {status: STATUS-EXECUTED, executed-at: (some block-height)}))
    
    ;; Record execution results
    (map-set proposal-execution-results proposal-id {
      execution-successful: true,
      execution-timestamp: block-height,
      gas-used: u0,
      execution-details: "Proposal executed successfully",
      executor: tx-sender
    })
    (ok true)
  )
)

;; Update governance parameters
(define-public (update-governance-parameter 
                (parameter-name (string-ascii 50))
                (new-value uint)
                (description (string-ascii 200)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    
    (map-set governance-parameters parameter-name {
      value: new-value,
      description: description,
      last-updated: block-height,
      updated-by: tx-sender
    })
    (ok true)
  )
)

;; read only functions

(define-read-only (get-proposal (proposal-id uint))
  (map-get? governance-proposals proposal-id)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes {proposal-id: proposal-id, voter: voter})
)

(define-read-only (get-delegation (delegator principal) (proposal-id uint))
  (map-get? voting-delegations {delegator: delegator, proposal-id: proposal-id})
)

(define-read-only (get-governance-parameter (parameter-name (string-ascii 50)))
  (map-get? governance-parameters parameter-name)
)

(define-read-only (calculate-approval-percentage (proposal-id uint))
  (let ((proposal (unwrap! (map-get? governance-proposals proposal-id) u0)))
    (if (> (get total-votes proposal) u0)
      (/ (* (get yes-votes proposal) u100) (get total-votes proposal))
      u0
    )
  )
)

(define-read-only (get-proposal-status (proposal-id uint))
  (let ((proposal (map-get? governance-proposals proposal-id)))
    (match proposal
      p (get status p)
      "not-found"
    )
  )
)

(define-read-only (get-contract-stats)
  {
    total-proposals: (var-get proposal-counter),
    total-votes: (var-get vote-counter),
    governance-token-supply: (var-get governance-token-supply),
    min-proposal-deposit: (var-get min-proposal-deposit),
    contract-paused: (var-get contract-paused)
  }
)

;; private functions

(define-private (is-valid-voting-mechanism (mechanism (string-ascii 20)))
  (or 
    (is-eq mechanism VOTING-SIMPLE)
    (is-eq mechanism VOTING-QUADRATIC)
    (is-eq mechanism VOTING-WEIGHTED)
  )
)

(define-private (is-valid-vote-type (vote-type (string-ascii 10)))
  (or 
    (is-eq vote-type VOTE-YES)
    (is-eq vote-type VOTE-NO)
    (is-eq vote-type VOTE-ABSTAIN)
  )
)

(define-private (get-stakeholder-power (stakeholder principal))
  (let ((power-info (map-get? stakeholder-voting-power stakeholder)))
    (match power-info
      info (+ (get base-power info) (get delegated-power info))
      u1 ;; Default minimum power
    )
  )
)

(define-private (calculate-vote-weight (proposal-id uint) (voter principal) (base-power uint))
  (let ((proposal (unwrap! (map-get? governance-proposals proposal-id) u0)))
    (if (is-eq (get voting-mechanism proposal) VOTING-QUADRATIC)
      (pow base-power u2)
      base-power
    )
  )
)

(define-private (check-proposal-finalization (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    (approval-rate (calculate-approval-percentage proposal-id))
    (participation-rate (/ (* (get total-votes proposal) u100) (var-get governance-token-supply)))
  )
    (if (and (>= block-height (get end-block proposal))
             (>= participation-rate (var-get quorum-threshold)))
      (let ((new-status (if (>= approval-rate u50) STATUS-PASSED STATUS-REJECTED)))
        (map-set governance-proposals proposal-id 
          (merge proposal {status: new-status}))
        (ok true)
      )
      (ok false)
    )
  )
)

