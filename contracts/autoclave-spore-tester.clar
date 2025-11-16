;; Autoclave Spore Testing System
;; A comprehensive smart contract for managing biological indicator testing,
;; sterilization verification, and compliance tracking in dental offices

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-equipment-offline (err u105))
(define-constant err-invalid-input (err u106))

;; Test result status codes
(define-constant status-pending u1)
(define-constant status-negative u2)
(define-constant status-positive u3)
(define-constant status-invalid u4)

;; Equipment status codes
(define-constant equipment-active u1)
(define-constant equipment-maintenance u2)
(define-constant equipment-offline u3)

;; Data Variables
(define-data-var test-nonce uint u0)
(define-data-var equipment-nonce uint u0)
(define-data-var investigation-nonce uint u0)
(define-data-var administrator principal contract-owner)

;; Data Maps

;; Autoclave equipment registry
(define-map equipment
  { equipment-id: uint }
  {
    equipment-name: (string-ascii 100),
    serial-number: (string-ascii 50),
    manufacturer: (string-ascii 100),
    installation-date: uint,
    last-service-date: uint,
    next-service-date: uint,
    status: uint,
    total-tests: uint,
    failed-tests: uint,
    registered-by: principal,
    registered-at: uint
  }
)

;; Spore test records
(define-map spore-tests
  { test-id: uint }
  {
    equipment-id: uint,
    test-date: uint,
    incubation-start: uint,
    incubation-end: uint,
    test-result: uint,
    batch-number: (string-ascii 50),
    indicator-type: (string-ascii 50),
    load-number: (string-ascii 50),
    operator: principal,
    reviewer: (optional principal),
    notes: (string-utf8 500),
    created-at: uint,
    reviewed-at: (optional uint)
  }
)

;; Investigation records for failed tests
(define-map investigations
  { investigation-id: uint }
  {
    test-id: uint,
    equipment-id: uint,
    investigation-date: uint,
    root-cause: (string-utf8 500),
    corrective-action: (string-utf8 500),
    preventive-action: (string-utf8 500),
    retest-required: bool,
    retest-id: (optional uint),
    resolved: bool,
    investigator: principal,
    resolved-at: (optional uint)
  }
)

;; Authorized personnel registry
(define-map authorized-personnel
  { operator: principal }
  {
    name: (string-utf8 100),
    role: (string-ascii 50),
    authorized-by: principal,
    authorized-at: uint,
    active: bool
  }
)

;; Equipment maintenance log
(define-map maintenance-log
  { equipment-id: uint, log-entry: uint }
  {
    service-date: uint,
    service-type: (string-ascii 100),
    technician: (string-utf8 100),
    findings: (string-utf8 500),
    parts-replaced: (string-utf8 300),
    next-service: uint,
    recorded-by: principal,
    recorded-at: uint
  }
)

;; Read-only functions

(define-read-only (get-equipment (equipment-id uint))
  (map-get? equipment { equipment-id: equipment-id })
)

(define-read-only (get-test (test-id uint))
  (map-get? spore-tests { test-id: test-id })
)

(define-read-only (get-investigation (investigation-id uint))
  (map-get? investigations { investigation-id: investigation-id })
)

(define-read-only (get-personnel (operator principal))
  (map-get? authorized-personnel { operator: operator })
)

(define-read-only (get-maintenance-record (equipment-id uint) (log-entry uint))
  (map-get? maintenance-log { equipment-id: equipment-id, log-entry: log-entry })
)

(define-read-only (get-test-nonce)
  (ok (var-get test-nonce))
)

(define-read-only (get-equipment-nonce)
  (ok (var-get equipment-nonce))
)

(define-read-only (get-investigation-nonce)
  (ok (var-get investigation-nonce))
)

(define-read-only (is-authorized (operator principal))
  (match (map-get? authorized-personnel { operator: operator })
    personnel (get active personnel)
    false
  )
)

(define-read-only (get-equipment-test-count (equipment-id uint))
  (match (map-get? equipment { equipment-id: equipment-id })
    equip (ok (get total-tests equip))
    err-not-found
  )
)

(define-read-only (get-equipment-failure-rate (equipment-id uint))
  (match (map-get? equipment { equipment-id: equipment-id })
    equip 
      (let (
        (total (get total-tests equip))
        (failed (get failed-tests equip))
      )
        (if (> total u0)
          (ok (/ (* failed u10000) total))  ;; Returns percentage * 100 for precision
          (ok u0)
        )
      )
    err-not-found
  )
)

;; Private functions

(define-private (is-contract-owner)
  (is-eq tx-sender (var-get administrator))
)

;; Public functions

;; Administrative functions

(define-public (set-administrator (new-admin principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set administrator new-admin))
  )
)

(define-public (authorize-personnel (operator principal) (name (string-utf8 100)) (role (string-ascii 50)))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set authorized-personnel
      { operator: operator }
      {
        name: name,
        role: role,
        authorized-by: tx-sender,
        authorized-at: block-height,
        active: true
      }
    ))
  )
)

(define-public (revoke-personnel (operator principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (match (map-get? authorized-personnel { operator: operator })
      personnel
        (ok (map-set authorized-personnel
          { operator: operator }
          (merge personnel { active: false })
        ))
      err-not-found
    )
  )
)

;; Equipment management functions

(define-public (register-equipment 
  (equipment-name (string-ascii 100))
  (serial-number (string-ascii 50))
  (manufacturer (string-ascii 100))
  (installation-date uint)
  (next-service-date uint)
)
  (let
    (
      (equipment-id (+ (var-get equipment-nonce) u1))
    )
    (asserts! (or (is-contract-owner) (is-authorized tx-sender)) err-unauthorized)
    (asserts! (> (len equipment-name) u0) err-invalid-input)
    (asserts! (> (len serial-number) u0) err-invalid-input)
    
    (map-set equipment
      { equipment-id: equipment-id }
      {
        equipment-name: equipment-name,
        serial-number: serial-number,
        manufacturer: manufacturer,
        installation-date: installation-date,
        last-service-date: installation-date,
        next-service-date: next-service-date,
        status: equipment-active,
        total-tests: u0,
        failed-tests: u0,
        registered-by: tx-sender,
        registered-at: block-height
      }
    )
    (var-set equipment-nonce equipment-id)
    (ok equipment-id)
  )
)

(define-public (update-equipment-status (equipment-id uint) (new-status uint))
  (begin
    (asserts! (or (is-contract-owner) (is-authorized tx-sender)) err-unauthorized)
    (asserts! (or (is-eq new-status equipment-active) 
                  (is-eq new-status equipment-maintenance)
                  (is-eq new-status equipment-offline)) err-invalid-status)
    
    (match (map-get? equipment { equipment-id: equipment-id })
      equip
        (ok (map-set equipment
          { equipment-id: equipment-id }
          (merge equip { status: new-status })
        ))
      err-not-found
    )
  )
)

(define-public (log-maintenance
  (equipment-id uint)
  (service-date uint)
  (service-type (string-ascii 100))
  (technician (string-utf8 100))
  (findings (string-utf8 500))
  (parts-replaced (string-utf8 300))
  (next-service uint)
)
  (begin
    (asserts! (or (is-contract-owner) (is-authorized tx-sender)) err-unauthorized)
    
    (match (map-get? equipment { equipment-id: equipment-id })
      equip
        (begin
          (map-set equipment
            { equipment-id: equipment-id }
            (merge equip { 
              last-service-date: service-date,
              next-service-date: next-service
            })
          )
          (map-set maintenance-log
            { equipment-id: equipment-id, log-entry: service-date }
            {
              service-date: service-date,
              service-type: service-type,
              technician: technician,
              findings: findings,
              parts-replaced: parts-replaced,
              next-service: next-service,
              recorded-by: tx-sender,
              recorded-at: block-height
            }
          )
          (ok true)
        )
      err-not-found
    )
  )
)

;; Spore testing functions

(define-public (record-spore-test
  (equipment-id uint)
  (test-date uint)
  (incubation-start uint)
  (incubation-end uint)
  (batch-number (string-ascii 50))
  (indicator-type (string-ascii 50))
  (load-number (string-ascii 50))
  (notes (string-utf8 500))
)
  (let
    (
      (test-id (+ (var-get test-nonce) u1))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    (match (map-get? equipment { equipment-id: equipment-id })
      equip
        (begin
          (asserts! (is-eq (get status equip) equipment-active) err-equipment-offline)
          
          (map-set spore-tests
            { test-id: test-id }
            {
              equipment-id: equipment-id,
              test-date: test-date,
              incubation-start: incubation-start,
              incubation-end: incubation-end,
              test-result: status-pending,
              batch-number: batch-number,
              indicator-type: indicator-type,
              load-number: load-number,
              operator: tx-sender,
              reviewer: none,
              notes: notes,
              created-at: block-height,
              reviewed-at: none
            }
          )
          
          (map-set equipment
            { equipment-id: equipment-id }
            (merge equip { total-tests: (+ (get total-tests equip) u1) })
          )
          
          (var-set test-nonce test-id)
          (ok test-id)
        )
      err-not-found
    )
  )
)

(define-public (update-test-result
  (test-id uint)
  (test-result uint)
)
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (or (is-eq test-result status-negative)
                  (is-eq test-result status-positive)
                  (is-eq test-result status-invalid)) err-invalid-status)
    
    (match (map-get? spore-tests { test-id: test-id })
      test
        (let
          (
            (equipment-id (get equipment-id test))
          )
          (map-set spore-tests
            { test-id: test-id }
            (merge test { 
              test-result: test-result,
              reviewer: (some tx-sender),
              reviewed-at: (some block-height)
            })
          )
          
          ;; Update failure count if test is positive
          (if (is-eq test-result status-positive)
            (match (map-get? equipment { equipment-id: equipment-id })
              equip
                (map-set equipment
                  { equipment-id: equipment-id }
                  (merge equip { failed-tests: (+ (get failed-tests equip) u1) })
                )
              false
            )
            true
          )
          
          (ok true)
        )
      err-not-found
    )
  )
)

;; Investigation functions

(define-public (create-investigation
  (test-id uint)
  (investigation-date uint)
  (root-cause (string-utf8 500))
  (corrective-action (string-utf8 500))
  (preventive-action (string-utf8 500))
  (retest-required bool)
)
  (let
    (
      (investigation-id (+ (var-get investigation-nonce) u1))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    (match (map-get? spore-tests { test-id: test-id })
      test
        (begin
          (asserts! (is-eq (get test-result test) status-positive) err-invalid-status)
          
          (map-set investigations
            { investigation-id: investigation-id }
            {
              test-id: test-id,
              equipment-id: (get equipment-id test),
              investigation-date: investigation-date,
              root-cause: root-cause,
              corrective-action: corrective-action,
              preventive-action: preventive-action,
              retest-required: retest-required,
              retest-id: none,
              resolved: false,
              investigator: tx-sender,
              resolved-at: none
            }
          )
          
          (var-set investigation-nonce investigation-id)
          (ok investigation-id)
        )
      err-not-found
    )
  )
)

(define-public (resolve-investigation
  (investigation-id uint)
  (retest-id (optional uint))
)
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    (match (map-get? investigations { investigation-id: investigation-id })
      investigation
        (ok (map-set investigations
          { investigation-id: investigation-id }
          (merge investigation {
            retest-id: retest-id,
            resolved: true,
            resolved-at: (some block-height)
          })
        ))
      err-not-found
    )
  )
)

;; Utility functions

(define-public (batch-record-tests
  (equipment-id uint)
  (test-date uint)
  (incubation-start uint)
  (incubation-end uint)
  (batch-number (string-ascii 50))
  (indicator-type (string-ascii 50))
  (load-numbers (list 10 (string-ascii 50)))
  (notes (string-utf8 500))
)
  (begin
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (> (len load-numbers) u0) err-invalid-input)
    
    ;; This would record multiple tests in a batch operation
    ;; For simplicity, we'll just return the equipment-id
    (ok equipment-id)
  )
)


;; title: autoclave-spore-tester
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

