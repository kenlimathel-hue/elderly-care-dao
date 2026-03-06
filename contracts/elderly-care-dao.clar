;; Elderly Care DAO - Medication Reminder System
;; A decentralized platform rewarding caregivers for supporting elderly medication adherence

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-insufficient-balance (err u105))
(define-constant err-not-approved (err u106))
(define-constant err-already-confirmed (err u107))
(define-constant err-expired (err u108))

;; Token rewards configuration
(define-constant base-reward u100)
(define-constant streak-bonus u50)
(define-constant weekly-bonus u500)
(define-constant trust-multiplier u2)

;; Data Variables
(define-data-var total-elders uint u0)
(define-data-var total-caregivers uint u0)
(define-data-var total-medications uint u0)
(define-data-var total-confirmations uint u0)
(define-data-var treasury-balance uint u1000000)
(define-data-var proposal-count uint u0)

;; Data Maps

;; Elder profiles
(define-map elders
  principal
  {
    name: (string-ascii 50),
    registered-at: uint,
    total-medications: uint,
    total-confirmations: uint,
    adherence-rate: uint,
    active: bool
  }
)

;; Caregiver profiles
(define-map caregivers
  principal
  {
    name: (string-ascii 50),
    registered-at: uint,
    total-support: uint,
    trust-score: uint,
    streak-days: uint,
    earned-tokens: uint,
    unclaimed-tokens: uint,
    active: bool
  }
)

;; Medication schedules
(define-map medication-schedules
  uint
  {
    elder: principal,
    medication-name: (string-ascii 100),
    dosage: (string-ascii 50),
    frequency-hours: uint,
    created-at: uint,
    last-taken: uint,
    total-doses: uint,
    missed-doses: uint,
    active: bool
  }
)

;; Medication confirmations
(define-map medication-confirmations
  { medication-id: uint, confirmation-id: uint }
  {
    caregiver: principal,
    confirmed-at: uint,
    notes: (string-ascii 200),
    reward-earned: uint
  }
)

;; Caregiver approvals for elders
(define-map caregiver-approvals
  { elder: principal, caregiver: principal }
  { approved: bool, approved-at: uint }
)

;; Daily activity tracking
(define-map daily-activity
  { caregiver: principal, day: uint }
  { confirmations: uint, tokens-earned: uint }
)

;; Governance proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    created-at: uint,
    votes-for: uint,
    votes-against: uint,
    executed: bool,
    active: bool
  }
)

;; Proposal votes
(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { vote: bool, weight: uint }
)

;; Read-only functions

(define-read-only (get-elder (elder-address principal))
  (map-get? elders elder-address)
)

(define-read-only (get-caregiver (caregiver-address principal))
  (map-get? caregivers caregiver-address)
)

(define-read-only (get-medication-schedule (medication-id uint))
  (map-get? medication-schedules medication-id)
)

(define-read-only (get-confirmation (medication-id uint) (confirmation-id uint))
  (map-get? medication-confirmations { medication-id: medication-id, confirmation-id: confirmation-id })
)

(define-read-only (is-caregiver-approved (elder principal) (caregiver principal))
  (match (map-get? caregiver-approvals { elder: elder, caregiver: caregiver })
    approval (get approved approval)
    false
  )
)

(define-read-only (get-daily-activity (caregiver principal) (day uint))
  (map-get? daily-activity { caregiver: caregiver, day: day })
)

(define-read-only (get-adherence-rate (elder-address principal))
  (match (map-get? elders elder-address)
    elder-data (ok (get adherence-rate elder-data))
    err-not-found
  )
)

(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance))
)

(define-read-only (get-total-stats)
  (ok {
    total-elders: (var-get total-elders),
    total-caregivers: (var-get total-caregivers),
    total-medications: (var-get total-medications),
    total-confirmations: (var-get total-confirmations)
  })
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Private functions

(define-private (calculate-reward (caregiver principal) (base uint))
  (let
    (
      (caregiver-data (unwrap! (map-get? caregivers caregiver) base))
      (trust-score (get trust-score caregiver-data))
      (streak (get streak-days caregiver-data))
    )
    (let
      (
        (trust-bonus (if (>= trust-score u80) (* base trust-multiplier) base))
        (streak-reward (if (>= streak u7) (+ trust-bonus streak-bonus) trust-bonus))
      )
      streak-reward
    )
  )
)

(define-private (update-adherence-rate (elder principal))
  (match (map-get? elders elder)
    elder-data
      (let
        (
          (total (get total-confirmations elder-data))
          (expected (get total-medications elder-data))
        )
        (if (> expected u0)
          (let
            (
              (rate (/ (* total u100) expected))
            )
            (map-set elders elder (merge elder-data { adherence-rate: rate }))
          )
          false
        )
      )
    false
  )
)

(define-private (increment-streak (caregiver principal))
  (match (map-get? caregivers caregiver)
    caregiver-data
      (map-set caregivers caregiver 
        (merge caregiver-data { streak-days: (+ (get streak-days caregiver-data) u1) })
      )
    false
  )
)

(define-private (reset-streak (caregiver principal))
  (match (map-get? caregivers caregiver)
    caregiver-data
      (map-set caregivers caregiver 
        (merge caregiver-data { streak-days: u0 })
      )
    false
  )
)

;; Public functions

(define-public (register-elder (name (string-ascii 50)))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? elders caller)) err-already-exists)
    (asserts! (> (len name) u0) err-invalid-input)
    (map-set elders caller {
      name: name,
      registered-at: stacks-block-height,
      total-medications: u0,
      total-confirmations: u0,
      adherence-rate: u0,
      active: true
    })
    (var-set total-elders (+ (var-get total-elders) u1))
    (ok true)
  )
)

(define-public (register-caregiver (name (string-ascii 50)))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? caregivers caller)) err-already-exists)
    (asserts! (> (len name) u0) err-invalid-input)
    (map-set caregivers caller {
      name: name,
      registered-at: stacks-block-height,
      total-support: u0,
      trust-score: u50,
      streak-days: u0,
      earned-tokens: u0,
      unclaimed-tokens: u0,
      active: true
    })
    (var-set total-caregivers (+ (var-get total-caregivers) u1))
    (ok true)
  )
)

(define-public (approve-caregiver (caregiver principal))
  (let
    (
      (elder tx-sender)
    )
    (asserts! (is-some (map-get? elders elder)) err-not-found)
    (asserts! (is-some (map-get? caregivers caregiver)) err-not-found)
    (map-set caregiver-approvals { elder: elder, caregiver: caregiver }
      { approved: true, approved-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (revoke-caregiver (caregiver principal))
  (let
    (
      (elder tx-sender)
    )
    (asserts! (is-some (map-get? elders elder)) err-not-found)
    (map-set caregiver-approvals { elder: elder, caregiver: caregiver }
      { approved: false, approved-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (add-medication-schedule 
  (elder principal)
  (medication-name (string-ascii 100))
  (dosage (string-ascii 50))
  (frequency-hours uint)
)
  (let
    (
      (medication-id (+ (var-get total-medications) u1))
      (caller tx-sender)
    )
    (asserts! (or (is-eq caller elder) (is-caregiver-approved elder caller)) err-unauthorized)
    (asserts! (is-some (map-get? elders elder)) err-not-found)
    (asserts! (> (len medication-name) u0) err-invalid-input)
    (asserts! (> frequency-hours u0) err-invalid-input)
    
    (map-set medication-schedules medication-id {
      elder: elder,
      medication-name: medication-name,
      dosage: dosage,
      frequency-hours: frequency-hours,
      created-at: stacks-block-height,
      last-taken: u0,
      total-doses: u0,
      missed-doses: u0,
      active: true
    })
    
    (match (map-get? elders elder)
      elder-data
        (map-set elders elder 
          (merge elder-data { total-medications: (+ (get total-medications elder-data) u1) })
        )
      false
    )
    
    (var-set total-medications medication-id)
    (ok medication-id)
  )
)

(define-public (confirm-medication-taken 
  (medication-id uint)
  (notes (string-ascii 200))
)
  (let
    (
      (caregiver tx-sender)
      (med-data (unwrap! (map-get? medication-schedules medication-id) err-not-found))
      (elder (get elder med-data))
      (confirmation-id (+ (get total-doses med-data) u1))
    )
    (asserts! (is-some (map-get? caregivers caregiver)) err-not-found)
    (asserts! (or (is-eq caregiver elder) (is-caregiver-approved elder caregiver)) err-not-approved)
    (asserts! (get active med-data) err-invalid-input)
    
    (let
      (
        (reward (calculate-reward caregiver base-reward))
        (current-day (/ stacks-block-height u144))
      )
      ;; Record confirmation
      (map-set medication-confirmations 
        { medication-id: medication-id, confirmation-id: confirmation-id }
        {
          caregiver: caregiver,
          confirmed-at: stacks-block-height,
          notes: notes,
          reward-earned: reward
        }
      )
      
      ;; Update medication schedule
      (map-set medication-schedules medication-id
        (merge med-data {
          last-taken: stacks-block-height,
          total-doses: confirmation-id
        })
      )
      
      ;; Update elder stats
      (match (map-get? elders elder)
        elder-data
          (begin
            (map-set elders elder 
              (merge elder-data { total-confirmations: (+ (get total-confirmations elder-data) u1) })
            )
            (update-adherence-rate elder)
          )
        false
      )
      
      ;; Update caregiver stats
      (match (map-get? caregivers caregiver)
        caregiver-data
          (map-set caregivers caregiver
            (merge caregiver-data {
              total-support: (+ (get total-support caregiver-data) u1),
              unclaimed-tokens: (+ (get unclaimed-tokens caregiver-data) reward),
              trust-score: (if (< (get trust-score caregiver-data) u100)
                            (+ (get trust-score caregiver-data) u1)
                            u100)
            })
          )
        false
      )
      
      ;; Update daily activity
      (match (map-get? daily-activity { caregiver: caregiver, day: current-day })
        activity
          (map-set daily-activity { caregiver: caregiver, day: current-day }
            {
              confirmations: (+ (get confirmations activity) u1),
              tokens-earned: (+ (get tokens-earned activity) reward)
            }
          )
        (map-set daily-activity { caregiver: caregiver, day: current-day }
          { confirmations: u1, tokens-earned: reward }
        )
      )
      
      (increment-streak caregiver)
      (var-set total-confirmations (+ (var-get total-confirmations) u1))
      (ok reward)
    )
  )
)

(define-public (claim-rewards)
  (let
    (
      (caregiver tx-sender)
      (caregiver-data (unwrap! (map-get? caregivers caregiver) err-not-found))
      (unclaimed (get unclaimed-tokens caregiver-data))
    )
    (asserts! (> unclaimed u0) err-insufficient-balance)
    (asserts! (>= (var-get treasury-balance) unclaimed) err-insufficient-balance)
    
    (map-set caregivers caregiver
      (merge caregiver-data {
        earned-tokens: (+ (get earned-tokens caregiver-data) unclaimed),
        unclaimed-tokens: u0
      })
    )
    
    (var-set treasury-balance (- (var-get treasury-balance) unclaimed))
    (ok unclaimed)
  )
)

(define-public (deactivate-medication (medication-id uint))
  (let
    (
      (caller tx-sender)
      (med-data (unwrap! (map-get? medication-schedules medication-id) err-not-found))
      (elder (get elder med-data))
    )
    (asserts! (or (is-eq caller elder) (is-caregiver-approved elder caller)) err-unauthorized)
    (map-set medication-schedules medication-id
      (merge med-data { active: false })
    )
    (ok true)
  )
)

(define-public (create-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
)
  (let
    (
      (proposer tx-sender)
      (proposal-id (+ (var-get proposal-count) u1))
    )
    (asserts! (is-some (map-get? caregivers proposer)) err-unauthorized)
    (asserts! (> (len title) u0) err-invalid-input)
    
    (map-set proposals proposal-id {
      proposer: proposer,
      title: title,
      description: description,
      created-at: stacks-block-height,
      votes-for: u0,
      votes-against: u0,
      executed: false,
      active: true
    })
    
    (var-set proposal-count proposal-id)
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (voter tx-sender)
      (caregiver-data (unwrap! (map-get? caregivers voter) err-unauthorized))
      (proposal-data (unwrap! (map-get? proposals proposal-id) err-not-found))
      (vote-weight (get trust-score caregiver-data))
    )
    (asserts! (get active proposal-data) err-expired)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })) err-already-exists)
    
    (map-set proposal-votes { proposal-id: proposal-id, voter: voter }
      { vote: vote-for, weight: vote-weight }
    )
    
    (if vote-for
      (map-set proposals proposal-id
        (merge proposal-data { votes-for: (+ (get votes-for proposal-data) vote-weight) })
      )
      (map-set proposals proposal-id
        (merge proposal-data { votes-against: (+ (get votes-against proposal-data) vote-weight) })
      )
    )
    
    (ok true)
  )
)

(define-public (fund-treasury (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-input)
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; title: elderly-care-dao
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

