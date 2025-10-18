;; Food Traceability Smart Contract
;; Manages complete food product tracking from farm to table with contamination prevention and recall management

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_PRODUCT_NOT_FOUND (err u404))
(define-constant ERR_INVALID_PRODUCT_ID (err u400))
(define-constant ERR_INVALID_STATUS (err u402))
(define-constant ERR_DUPLICATE_PRODUCT (err u409))
(define-constant ERR_INVALID_CHECKPOINT (err u403))
(define-constant ERR_TEST_FAILED (err u405))

;; Product Status Constants
(define-constant STATUS_REGISTERED u1)
(define-constant STATUS_IN_PRODUCTION u2)
(define-constant STATUS_PROCESSED u3)
(define-constant STATUS_PACKAGED u4)
(define-constant STATUS_IN_TRANSIT u5)
(define-constant STATUS_DELIVERED u6)
(define-constant STATUS_RECALLED u7)
(define-constant STATUS_CONTAMINATED u8)

;; Data Variables
(define-data-var next-product-id uint u1)
(define-data-var next-event-id uint u1)
(define-data-var next-test-id uint u1)
(define-data-var contract-active bool true)

;; Data Maps

;; Product Information Map
(define-map products
  { product-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    producer: principal,
    batch-number: (string-ascii 50),
    production-date: uint,
    expiry-date: uint,
    origin-location: (string-ascii 100),
    current-status: uint,
    current-location: (string-ascii 100),
    is-recalled: bool,
    contamination-level: uint,
    certification-status: bool,
    created-at: uint
  }
)

;; Supply Chain Events Map
(define-map supply-chain-events
  { event-id: uint }
  {
    product-id: uint,
    event-type: (string-ascii 50),
    location: (string-ascii 100),
    timestamp: uint,
    responsible-party: principal,
    temperature: (optional int),
    humidity: (optional uint),
    notes: (string-ascii 200),
    verified: bool
  }
)

;; Quality Control Checkpoints Map
(define-map quality-checkpoints
  { product-id: uint, checkpoint-id: uint }
  {
    checkpoint-type: (string-ascii 50),
    inspector: principal,
    temperature-check: bool,
    visual-inspection: bool,
    documentation-complete: bool,
    passed: bool,
    notes: (string-ascii 200),
    timestamp: uint
  }
)

;; Safety Test Results Map
(define-map safety-tests
  { test-id: uint }
  {
    product-id: uint,
    test-type: (string-ascii 50),
    laboratory: principal,
    test-date: uint,
    result: (string-ascii 20),
    pathogen-count: uint,
    contamination-detected: bool,
    approved: bool,
    notes: (string-ascii 200)
  }
)

;; Product Event History Map
(define-map product-events
  { product-id: uint }
  { event-ids: (list 50 uint) }
)

;; Authorized Inspectors Map
(define-map authorized-inspectors
  { inspector: principal }
  { 
    name: (string-ascii 100),
    certification: (string-ascii 100),
    active: bool,
    authorized-at: uint
  }
)

;; Public Functions

;; Register new food product
(define-public (register-product (name (string-ascii 100)) 
                                (category (string-ascii 50))
                                (batch-number (string-ascii 50))
                                (production-date uint)
                                (expiry-date uint)
                                (origin-location (string-ascii 100)))
  (let (
    (product-id (var-get next-product-id))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (> (len name) u0) ERR_INVALID_PRODUCT_ID)
    (asserts! (> production-date u0) ERR_INVALID_PRODUCT_ID)
    (asserts! (> expiry-date production-date) ERR_INVALID_PRODUCT_ID)
    
    (map-set products
      { product-id: product-id }
      {
        name: name,
        category: category,
        producer: tx-sender,
        batch-number: batch-number,
        production-date: production-date,
        expiry-date: expiry-date,
        origin-location: origin-location,
        current-status: STATUS_REGISTERED,
        current-location: origin-location,
        is-recalled: false,
        contamination-level: u0,
        certification-status: false,
        created-at: stacks-block-height
      }
    )
    
    (map-set product-events
      { product-id: product-id }
      { event-ids: (list) }
    )
    
    (var-set next-product-id (+ product-id u1))
    (ok product-id)
  )
)

;; Add supply chain event
(define-public (add-supply-chain-event (product-id uint)
                                       (event-type (string-ascii 50))
                                       (location (string-ascii 100))
                                       (temperature (optional int))
                                       (humidity (optional uint))
                                       (notes (string-ascii 200)))
  (let (
    (event-id (var-get next-event-id))
    (product (map-get? products { product-id: product-id }))
    (existing-events (default-to { event-ids: (list) } (map-get? product-events { product-id: product-id })))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some product) ERR_PRODUCT_NOT_FOUND)
    (asserts! (> (len event-type) u0) ERR_INVALID_CHECKPOINT)
    
    (map-set supply-chain-events
      { event-id: event-id }
      {
        product-id: product-id,
        event-type: event-type,
        location: location,
        timestamp: stacks-block-height,
        responsible-party: tx-sender,
        temperature: temperature,
        humidity: humidity,
        notes: notes,
        verified: false
      }
    )
    
    ;; Update product current location and status based on event type
    (if (is-eq event-type "HARVESTED")
      (map-set products
        { product-id: product-id }
        (merge (unwrap-panic product) { current-status: STATUS_IN_PRODUCTION, current-location: location })
      )
      (if (is-eq event-type "PROCESSED")
        (map-set products
          { product-id: product-id }
          (merge (unwrap-panic product) { current-status: STATUS_PROCESSED, current-location: location })
        )
        (if (is-eq event-type "PACKAGED")
          (map-set products
            { product-id: product-id }
            (merge (unwrap-panic product) { current-status: STATUS_PACKAGED, current-location: location })
          )
          (if (is-eq event-type "SHIPPED")
            (map-set products
              { product-id: product-id }
              (merge (unwrap-panic product) { current-status: STATUS_IN_TRANSIT, current-location: location })
            )
            (if (is-eq event-type "DELIVERED")
              (map-set products
                { product-id: product-id }
                (merge (unwrap-panic product) { current-status: STATUS_DELIVERED, current-location: location })
              )
              (map-set products
                { product-id: product-id }
                (merge (unwrap-panic product) { current-location: location })
              )
            )
          )
        )
      )
    )
    
    ;; Add event to product history
    (map-set product-events
      { product-id: product-id }
      { event-ids: (unwrap-panic (as-max-len? (append (get event-ids existing-events) event-id) u50)) }
    )
    
    (var-set next-event-id (+ event-id u1))
    (ok event-id)
  )
)

;; Record quality checkpoint
(define-public (record-quality-checkpoint (product-id uint)
                                         (checkpoint-id uint)
                                         (checkpoint-type (string-ascii 50))
                                         (temperature-check bool)
                                         (visual-inspection bool)
                                         (documentation-complete bool)
                                         (notes (string-ascii 200)))
  (let (
    (product (map-get? products { product-id: product-id }))
    (inspector-auth (map-get? authorized-inspectors { inspector: tx-sender }))
    (all-passed (and temperature-check (and visual-inspection documentation-complete)))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some product) ERR_PRODUCT_NOT_FOUND)
    (asserts! (or (is-some inspector-auth) (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    
    (map-set quality-checkpoints
      { product-id: product-id, checkpoint-id: checkpoint-id }
      {
        checkpoint-type: checkpoint-type,
        inspector: tx-sender,
        temperature-check: temperature-check,
        visual-inspection: visual-inspection,
        documentation-complete: documentation-complete,
        passed: all-passed,
        notes: notes,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update product certification status if all checks pass
    (if all-passed
      (map-set products
        { product-id: product-id }
        (merge (unwrap-panic product) { certification-status: true })
      )
      (map-set products
        { product-id: product-id }
        (merge (unwrap-panic product) { certification-status: false })
      )
    )
    
    (ok all-passed)
  )
)

;; Log safety test results
(define-public (log-safety-test (product-id uint)
                               (test-type (string-ascii 50))
                               (result (string-ascii 20))
                               (pathogen-count uint)
                               (contamination-detected bool)
                               (notes (string-ascii 200)))
  (let (
    (test-id (var-get next-test-id))
    (product (map-get? products { product-id: product-id }))
    (approved (and (not contamination-detected) (is-eq result "PASSED")))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some product) ERR_PRODUCT_NOT_FOUND)
    (asserts! (> (len test-type) u0) ERR_INVALID_CHECKPOINT)
    
    (map-set safety-tests
      { test-id: test-id }
      {
        product-id: product-id,
        test-type: test-type,
        laboratory: tx-sender,
        test-date: stacks-block-height,
        result: result,
        pathogen-count: pathogen-count,
        contamination-detected: contamination-detected,
        approved: approved,
        notes: notes
      }
    )
    
    ;; Update product contamination status
    (if contamination-detected
      (map-set products
        { product-id: product-id }
        (merge (unwrap-panic product) {
          current-status: STATUS_CONTAMINATED,
          contamination-level: pathogen-count,
          certification-status: false
        })
      )
      (map-set products
        { product-id: product-id }
        (merge (unwrap-panic product) { contamination-level: u0 })
      )
    )
    
    (var-set next-test-id (+ test-id u1))
    
    (if contamination-detected
      ERR_TEST_FAILED
      (ok test-id)
    )
  )
)

;; Authorize inspector
(define-public (authorize-inspector (inspector principal)
                                   (name (string-ascii 100))
                                   (certification (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    
    (map-set authorized-inspectors
      { inspector: inspector }
      {
        name: name,
        certification: certification,
        active: true,
        authorized-at: stacks-block-height
      }
    )
    
    (ok true)
  )
)

;; Recall product
(define-public (recall-product (product-id uint) (reason (string-ascii 200)))
  (let (
    (product (map-get? products { product-id: product-id }))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some product) ERR_PRODUCT_NOT_FOUND)
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) 
                  (is-eq tx-sender (get producer (unwrap-panic product)))) ERR_NOT_AUTHORIZED)
    
    (map-set products
      { product-id: product-id }
      (merge (unwrap-panic product) {
        current-status: STATUS_RECALLED,
        is-recalled: true
      })
    )
    
    ;; Add recall event
    (unwrap-panic (add-supply-chain-event product-id "RECALLED" "RECALL_CENTER" none none reason))
    
    (ok true)
  )
)

;; Read-only functions

;; Get product information
(define-read-only (get-product (product-id uint))
  (map-get? products { product-id: product-id })
)

;; Get supply chain event
(define-read-only (get-supply-chain-event (event-id uint))
  (map-get? supply-chain-events { event-id: event-id })
)

;; Get product events
(define-read-only (get-product-events (product-id uint))
  (map-get? product-events { product-id: product-id })
)

;; Get quality checkpoint
(define-read-only (get-quality-checkpoint (product-id uint) (checkpoint-id uint))
  (map-get? quality-checkpoints { product-id: product-id, checkpoint-id: checkpoint-id })
)

;; Get safety test result
(define-read-only (get-safety-test (test-id uint))
  (map-get? safety-tests { test-id: test-id })
)

;; Check if inspector is authorized
(define-read-only (is-authorized-inspector (inspector principal))
  (match (map-get? authorized-inspectors { inspector: inspector })
    auth (get active auth)
    false
  )
)

;; Get contract status
(define-read-only (get-contract-status)
  {
    active: (var-get contract-active),
    next-product-id: (var-get next-product-id),
    next-event-id: (var-get next-event-id),
    next-test-id: (var-get next-test-id),
    owner: CONTRACT_OWNER
  }
)

;; Private functions

;; Emergency contract pause (owner only)
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set contract-active false)
    (ok true)
  )
)

;; Resume contract (owner only)
(define-public (resume-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set contract-active true)
    (ok true)
  )
)

