;; Falconry Health Tracker
;; Track raptor weight, monitor training progress, schedule veterinary care,
;; document hunting performance, and ensure bird welfare

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-weight (err u103))
(define-constant err-invalid-training-level (err u104))
(define-constant err-raptor-exists (err u105))
(define-constant err-invalid-hunt-result (err u106))

;; Data Variables
(define-data-var raptor-counter uint u0)
(define-data-var weight-entry-counter uint u0)
(define-data-var training-session-counter uint u0)
(define-data-var vet-appointment-counter uint u0)
(define-data-var hunt-log-counter uint u0)

;; Data Maps
(define-map raptors
  { raptor-id: uint }
  {
    owner: principal,
    species: (string-ascii 50),
    name: (string-ascii 50),
    acquisition-date: uint,
    current-weight: uint,
    health-status: (string-ascii 20),
    training-level: uint,
    active: bool
  }
)

(define-map weight-history
  { entry-id: uint }
  {
    raptor-id: uint,
    weight: uint,
    timestamp: uint,
    recorder: principal,
    notes: (string-ascii 200)
  }
)

(define-map training-sessions
  { session-id: uint }
  {
    raptor-id: uint,
    session-date: uint,
    duration: uint,
    activities: (string-ascii 200),
    progress-indicator: uint,
    trainer: principal,
    trainer-notes: (string-ascii 200)
  }
)

(define-map vet-appointments
  { appointment-id: uint }
  {
    raptor-id: uint,
    scheduled-date: uint,
    veterinarian: principal,
    examination-type: (string-ascii 100),
    completed: bool,
    findings: (string-ascii 300)
  }
)

(define-map hunting-logs
  { log-id: uint }
  {
    raptor-id: uint,
    hunt-date: uint,
    duration: uint,
    successful: bool,
    prey-type: (string-ascii 50),
    conditions: (string-ascii 150),
    handler: principal
  }
)

(define-map authorized-users
  { user: principal, raptor-id: uint }
  { authorized: bool }
)

;; Private Functions
(define-private (is-authorized (raptor-id uint) (user principal))
  (let
    (
      (raptor (unwrap! (map-get? raptors { raptor-id: raptor-id }) false))
      (auth-status (default-to { authorized: false }
        (map-get? authorized-users { user: user, raptor-id: raptor-id })))
    )
    (or
      (is-eq user (get owner raptor))
      (is-eq user contract-owner)
      (get authorized auth-status)
    )
  )
)

;; Public Functions

;; Register a new raptor in the system
(define-public (register-raptor (species (string-ascii 50)) (name (string-ascii 50)) (initial-weight uint))
  (let
    (
      (new-id (+ (var-get raptor-counter) u1))
    )
    (asserts! (> initial-weight u0) err-invalid-weight)
    (map-set raptors
      { raptor-id: new-id }
      {
        owner: tx-sender,
        species: species,
        name: name,
        acquisition-date: block-height,
        current-weight: initial-weight,
        health-status: "healthy",
        training-level: u1,
        active: true
      }
    )
    (var-set raptor-counter new-id)
    (ok new-id)
  )
)

;; Record weight measurement
(define-public (record-weight (raptor-id uint) (weight uint) (notes (string-ascii 200)))
  (let
    (
      (entry-id (+ (var-get weight-entry-counter) u1))
      (raptor (unwrap! (map-get? raptors { raptor-id: raptor-id }) err-not-found))
    )
    (asserts! (is-authorized raptor-id tx-sender) err-unauthorized)
    (asserts! (> weight u0) err-invalid-weight)
    (map-set weight-history
      { entry-id: entry-id }
      {
        raptor-id: raptor-id,
        weight: weight,
        timestamp: block-height,
        recorder: tx-sender,
        notes: notes
      }
    )
    (map-set raptors
      { raptor-id: raptor-id }
      (merge raptor { current-weight: weight })
    )
    (var-set weight-entry-counter entry-id)
    (ok entry-id)
  )
)

;; Add training session
(define-public (add-training-session
    (raptor-id uint)
    (duration uint)
    (activities (string-ascii 200))
    (progress uint)
    (notes (string-ascii 200)))
  (let
    (
      (session-id (+ (var-get training-session-counter) u1))
      (raptor (unwrap! (map-get? raptors { raptor-id: raptor-id }) err-not-found))
    )
    (asserts! (is-authorized raptor-id tx-sender) err-unauthorized)
    (asserts! (<= progress u10) err-invalid-training-level)
    (map-set training-sessions
      { session-id: session-id }
      {
        raptor-id: raptor-id,
        session-date: block-height,
        duration: duration,
        activities: activities,
        progress-indicator: progress,
        trainer: tx-sender,
        trainer-notes: notes
      }
    )
    (if (>= progress (get training-level raptor))
      (map-set raptors
        { raptor-id: raptor-id }
        (merge raptor { training-level: progress })
      )
      true
    )
    (var-set training-session-counter session-id)
    (ok session-id)
  )
)

;; Schedule veterinary appointment
(define-public (schedule-vet-appointment
    (raptor-id uint)
    (scheduled-date uint)
    (veterinarian principal)
    (examination-type (string-ascii 100)))
  (let
    (
      (appointment-id (+ (var-get vet-appointment-counter) u1))
    )
    (asserts! (is-authorized raptor-id tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? raptors { raptor-id: raptor-id })) err-not-found)
    (map-set vet-appointments
      { appointment-id: appointment-id }
      {
        raptor-id: raptor-id,
        scheduled-date: scheduled-date,
        veterinarian: veterinarian,
        examination-type: examination-type,
        completed: false,
        findings: ""
      }
    )
    (var-set vet-appointment-counter appointment-id)
    (ok appointment-id)
  )
)

;; Complete veterinary appointment
(define-public (complete-vet-appointment (appointment-id uint) (findings (string-ascii 300)))
  (let
    (
      (appointment (unwrap! (map-get? vet-appointments { appointment-id: appointment-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get veterinarian appointment)) err-unauthorized)
    (map-set vet-appointments
      { appointment-id: appointment-id }
      (merge appointment { completed: true, findings: findings })
    )
    (ok true)
  )
)

;; Log hunting performance
(define-public (log-hunting-performance
    (raptor-id uint)
    (duration uint)
    (successful bool)
    (prey-type (string-ascii 50))
    (conditions (string-ascii 150)))
  (let
    (
      (log-id (+ (var-get hunt-log-counter) u1))
    )
    (asserts! (is-authorized raptor-id tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? raptors { raptor-id: raptor-id })) err-not-found)
    (map-set hunting-logs
      { log-id: log-id }
      {
        raptor-id: raptor-id,
        hunt-date: block-height,
        duration: duration,
        successful: successful,
        prey-type: prey-type,
        conditions: conditions,
        handler: tx-sender
      }
    )
    (var-set hunt-log-counter log-id)
    (ok log-id)
  )
)

;; Update health status
(define-public (update-health-status (raptor-id uint) (new-status (string-ascii 20)))
  (let
    (
      (raptor (unwrap! (map-get? raptors { raptor-id: raptor-id }) err-not-found))
    )
    (asserts! (is-authorized raptor-id tx-sender) err-unauthorized)
    (map-set raptors
      { raptor-id: raptor-id }
      (merge raptor { health-status: new-status })
    )
    (ok true)
  )
)

;; Authorize user for raptor access
(define-public (authorize-user (raptor-id uint) (user principal))
  (let
    (
      (raptor (unwrap! (map-get? raptors { raptor-id: raptor-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner raptor)) err-unauthorized)
    (map-set authorized-users
      { user: user, raptor-id: raptor-id }
      { authorized: true }
    )
    (ok true)
  )
)

;; Revoke user authorization
(define-public (revoke-user (raptor-id uint) (user principal))
  (let
    (
      (raptor (unwrap! (map-get? raptors { raptor-id: raptor-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner raptor)) err-unauthorized)
    (map-set authorized-users
      { user: user, raptor-id: raptor-id }
      { authorized: false }
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get raptor information
(define-read-only (get-raptor-info (raptor-id uint))
  (ok (unwrap! (map-get? raptors { raptor-id: raptor-id }) err-not-found))
)

;; Get weight entry
(define-read-only (get-weight-entry (entry-id uint))
  (ok (unwrap! (map-get? weight-history { entry-id: entry-id }) err-not-found))
)

;; Get training session
(define-read-only (get-training-session (session-id uint))
  (ok (unwrap! (map-get? training-sessions { session-id: session-id }) err-not-found))
)

;; Get vet appointment
(define-read-only (get-vet-appointment (appointment-id uint))
  (ok (unwrap! (map-get? vet-appointments { appointment-id: appointment-id }) err-not-found))
)

;; Get hunting log
(define-read-only (get-hunting-log (log-id uint))
  (ok (unwrap! (map-get? hunting-logs { log-id: log-id }) err-not-found))
)

;; Get raptor count
(define-read-only (get-raptor-count)
  (ok (var-get raptor-counter))
)

;; Check if user is authorized
(define-read-only (check-authorization (raptor-id uint) (user principal))
  (ok (is-authorized raptor-id user))
)

