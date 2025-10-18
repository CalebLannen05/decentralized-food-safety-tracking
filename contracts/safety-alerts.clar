;; Safety Alerts Smart Contract
;; Coordinates rapid food safety alert systems and recall management with affected product identification

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_ALERT_NOT_FOUND (err u404))
(define-constant ERR_INVALID_ALERT_ID (err u400))
(define-constant ERR_INVALID_SEVERITY (err u402))
(define-constant ERR_ALERT_CLOSED (err u403))
(define-constant ERR_CONSUMER_NOT_FOUND (err u405))
(define-constant ERR_ESTABLISHMENT_NOT_FOUND (err u406))
(define-constant ERR_DUPLICATE_NOTIFICATION (err u409))

;; Alert Severity Constants
(define-constant SEVERITY_LOW u1)
(define-constant SEVERITY_MEDIUM u2)
(define-constant SEVERITY_HIGH u3)
(define-constant SEVERITY_CRITICAL u4)

;; Alert Status Constants
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_INVESTIGATING u2)
(define-constant STATUS_CONFIRMED u3)
(define-constant STATUS_RESOLVED u4)
(define-constant STATUS_CLOSED u5)

;; Recall Status Constants
(define-constant RECALL_INITIATED u1)
(define-constant RECALL_IN_PROGRESS u2)
(define-constant RECALL_COMPLETED u3)
(define-constant RECALL_VERIFIED u4)

;; Data Variables
(define-data-var next-alert-id uint u1)
(define-data-var next-recall-id uint u1)
(define-data-var next-notification-id uint u1)
(define-data-var next-consumer-id uint u1)
(define-data-var contract-active bool true)
(define-data-var emergency-mode bool false)

;; Data Maps

;; Safety Alerts Map
(define-map safety-alerts
  { alert-id: uint }
  {
    product-ids: (list 20 uint),
    alert-type: (string-ascii 50),
    severity-level: uint,
    contamination-source: (string-ascii 100),
    affected-locations: (list 10 (string-ascii 100)),
    health-risk-description: (string-ascii 300),
    symptoms: (string-ascii 200),
    created-by: principal,
    created-at: uint,
    status: uint,
    is-public: bool,
    estimated-affected-consumers: uint,
    investigation-notes: (string-ascii 500)
  }
)

;; Product Recalls Map
(define-map product-recalls
  { recall-id: uint }
  {
    alert-id: uint,
    product-ids: (list 20 uint),
    recall-reason: (string-ascii 300),
    recall-status: uint,
    initiated-by: principal,
    initiated-at: uint,
    target-completion-date: uint,
    affected-batch-numbers: (list 10 (string-ascii 50)),
    distribution-locations: (list 20 (string-ascii 100)),
    total-units-recalled: uint,
    units-recovered: uint,
    recall-effectiveness: uint
  }
)

;; Consumer Notifications Map
(define-map consumer-notifications
  { notification-id: uint }
  {
    alert-id: uint,
    consumer-id: uint,
    notification-type: (string-ascii 30),
    message: (string-ascii 500),
    sent-at: uint,
    delivery-method: (string-ascii 20),
    acknowledged: bool,
    acknowledged-at: (optional uint)
  }
)

;; Registered Consumers Map
(define-map registered-consumers
  { consumer-id: uint }
  {
    wallet-address: principal,
    email-hash: (string-ascii 64),
    phone-hash: (string-ascii 64),
    location: (string-ascii 100),
    dietary-preferences: (list 5 (string-ascii 30)),
    alert-preferences: (list 3 uint),
    registered-at: uint,
    active: bool
  }
)

;; Establishment Compliance Map
(define-map establishment-compliance
  { establishment-id: (string-ascii 50) }
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    establishment-type: (string-ascii 30),
    compliance-score: uint,
    last-inspection-date: uint,
    active-violations: uint,
    total-violations: uint,
    certification-status: bool,
    responsible-party: principal
  }
)

;; Health Authority Integration Map
(define-map health-authorities
  { authority-id: (string-ascii 50) }
  {
    name: (string-ascii 100),
    jurisdiction: (string-ascii 100),
    contact-principal: principal,
    authority-level: uint,
    active: bool,
    verified: bool,
    registered-at: uint
  }
)

;; Alert Subscription Map
(define-map alert-subscriptions
  { consumer-id: uint, alert-type: (string-ascii 50) }
  { subscribed: bool, created-at: uint }
)

;; Public Functions

;; Create safety alert
(define-public (create-safety-alert (product-ids (list 20 uint))
                                   (alert-type (string-ascii 50))
                                   (severity-level uint)
                                   (contamination-source (string-ascii 100))
                                   (affected-locations (list 10 (string-ascii 100)))
                                   (health-risk-description (string-ascii 300))
                                   (symptoms (string-ascii 200))
                                   (estimated-affected-consumers uint))
  (let (
    (alert-id (var-get next-alert-id))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= severity-level SEVERITY_LOW) (<= severity-level SEVERITY_CRITICAL)) ERR_INVALID_SEVERITY)
    (asserts! (> (len product-ids) u0) ERR_INVALID_ALERT_ID)
    (asserts! (> (len alert-type) u0) ERR_INVALID_ALERT_ID)
    
    (map-set safety-alerts
      { alert-id: alert-id }
      {
        product-ids: product-ids,
        alert-type: alert-type,
        severity-level: severity-level,
        contamination-source: contamination-source,
        affected-locations: affected-locations,
        health-risk-description: health-risk-description,
        symptoms: symptoms,
        created-by: tx-sender,
        created-at: stacks-block-height,
        status: STATUS_ACTIVE,
        is-public: (>= severity-level SEVERITY_HIGH),
        estimated-affected-consumers: estimated-affected-consumers,
        investigation-notes: ""
      }
    )
    
    ;; Activate emergency mode for critical alerts
    (if (is-eq severity-level SEVERITY_CRITICAL)
      (var-set emergency-mode true)
      true
    )
    
    (var-set next-alert-id (+ alert-id u1))
    (ok alert-id)
  )
)

;; Initiate product recall
(define-public (initiate-recall (alert-id uint)
                               (product-ids (list 20 uint))
                               (recall-reason (string-ascii 300))
                               (target-completion-date uint)
                               (affected-batch-numbers (list 10 (string-ascii 50)))
                               (distribution-locations (list 20 (string-ascii 100)))
                               (total-units-recalled uint))
  (let (
    (recall-id (var-get next-recall-id))
    (alert (map-get? safety-alerts { alert-id: alert-id }))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some alert) ERR_ALERT_NOT_FOUND)
    (asserts! (> (len product-ids) u0) ERR_INVALID_ALERT_ID)
    (asserts! (> target-completion-date stacks-block-height) ERR_INVALID_ALERT_ID)
    
    (map-set product-recalls
      { recall-id: recall-id }
      {
        alert-id: alert-id,
        product-ids: product-ids,
        recall-reason: recall-reason,
        recall-status: RECALL_INITIATED,
        initiated-by: tx-sender,
        initiated-at: stacks-block-height,
        target-completion-date: target-completion-date,
        affected-batch-numbers: affected-batch-numbers,
        distribution-locations: distribution-locations,
        total-units-recalled: total-units-recalled,
        units-recovered: u0,
        recall-effectiveness: u0
      }
    )
    
    ;; Update alert status to confirmed
    (map-set safety-alerts
      { alert-id: alert-id }
      (merge (unwrap-panic alert) { status: STATUS_CONFIRMED })
    )
    
    (var-set next-recall-id (+ recall-id u1))
    (ok recall-id)
  )
)

;; Register consumer for notifications
(define-public (register-consumer (email-hash (string-ascii 64))
                                 (phone-hash (string-ascii 64))
                                 (location (string-ascii 100))
                                 (dietary-preferences (list 5 (string-ascii 30)))
                                 (alert-preferences (list 3 uint)))
  (let (
    (consumer-id (var-get next-consumer-id))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (> (len email-hash) u0) ERR_INVALID_ALERT_ID)
    (asserts! (> (len location) u0) ERR_INVALID_ALERT_ID)
    
    (map-set registered-consumers
      { consumer-id: consumer-id }
      {
        wallet-address: tx-sender,
        email-hash: email-hash,
        phone-hash: phone-hash,
        location: location,
        dietary-preferences: dietary-preferences,
        alert-preferences: alert-preferences,
        registered-at: stacks-block-height,
        active: true
      }
    )
    
    (var-set next-consumer-id (+ consumer-id u1))
    (ok consumer-id)
  )
)

;; Send notification to consumers
(define-public (notify-consumers (alert-id uint)
                                (consumer-ids (list 50 uint))
                                (notification-type (string-ascii 30))
                                (message (string-ascii 500))
                                (delivery-method (string-ascii 20)))
  (let (
    (alert (map-get? safety-alerts { alert-id: alert-id }))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some alert) ERR_ALERT_NOT_FOUND)
    (asserts! (> (len consumer-ids) u0) ERR_INVALID_ALERT_ID)
    (asserts! (> (len message) u0) ERR_INVALID_ALERT_ID)
    
    ;; Send notifications to each consumer
    (ok (map send-notification consumer-ids))
  )
)

;; Update alert status
(define-public (update-alert-status (alert-id uint)
                                   (new-status uint)
                                   (investigation-notes (string-ascii 500)))
  (let (
    (alert (map-get? safety-alerts { alert-id: alert-id }))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some alert) ERR_ALERT_NOT_FOUND)
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) 
                  (is-eq tx-sender (get created-by (unwrap-panic alert)))) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= new-status STATUS_ACTIVE) (<= new-status STATUS_CLOSED)) ERR_INVALID_SEVERITY)
    
    (map-set safety-alerts
      { alert-id: alert-id }
      (merge (unwrap-panic alert) {
        status: new-status,
        investigation-notes: investigation-notes
      })
    )
    
    ;; Deactivate emergency mode if critical alert is resolved
    (if (and (is-eq new-status STATUS_RESOLVED) 
             (is-eq (get severity-level (unwrap-panic alert)) SEVERITY_CRITICAL))
      (var-set emergency-mode false)
      true
    )
    
    (ok true)
  )
)

;; Update recall progress
(define-public (update-recall-progress (recall-id uint)
                                      (units-recovered uint)
                                      (new-status uint))
  (let (
    (recall (map-get? product-recalls { recall-id: recall-id }))
    (effectiveness (if (> (get total-units-recalled (unwrap-panic recall)) u0)
                    (/ (* units-recovered u100) (get total-units-recalled (unwrap-panic recall)))
                    u0))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some recall) ERR_ALERT_NOT_FOUND)
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-eq tx-sender (get initiated-by (unwrap-panic recall)))) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= new-status RECALL_INITIATED) (<= new-status RECALL_VERIFIED)) ERR_INVALID_SEVERITY)
    
    (map-set product-recalls
      { recall-id: recall-id }
      (merge (unwrap-panic recall) {
        units-recovered: units-recovered,
        recall-status: new-status,
        recall-effectiveness: effectiveness
      })
    )
    
    (ok effectiveness)
  )
)

;; Register establishment for compliance monitoring
(define-public (register-establishment (establishment-id (string-ascii 50))
                                      (name (string-ascii 100))
                                      (location (string-ascii 100))
                                      (establishment-type (string-ascii 30)))
  (begin
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (> (len establishment-id) u0) ERR_INVALID_ALERT_ID)
    (asserts! (> (len name) u0) ERR_INVALID_ALERT_ID)
    
    (map-set establishment-compliance
      { establishment-id: establishment-id }
      {
        name: name,
        location: location,
        establishment-type: establishment-type,
        compliance-score: u100,
        last-inspection-date: u0,
        active-violations: u0,
        total-violations: u0,
        certification-status: true,
        responsible-party: tx-sender
      }
    )
    
    (ok true)
  )
)

;; Record compliance violation
(define-public (record-violation (establishment-id (string-ascii 50))
                                (violation-severity uint)
                                (violation-description (string-ascii 200)))
  (let (
    (establishment (map-get? establishment-compliance { establishment-id: establishment-id }))
    (score-reduction (* violation-severity u5))
    (new-score (if (> (get compliance-score (unwrap-panic establishment)) score-reduction)
                 (- (get compliance-score (unwrap-panic establishment)) score-reduction)
                 u0))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some establishment) ERR_ESTABLISHMENT_NOT_FOUND)
    (asserts! (and (>= violation-severity u1) (<= violation-severity u5)) ERR_INVALID_SEVERITY)
    
    (map-set establishment-compliance
      { establishment-id: establishment-id }
      (merge (unwrap-panic establishment) {
        compliance-score: new-score,
        active-violations: (+ (get active-violations (unwrap-panic establishment)) u1),
        total-violations: (+ (get total-violations (unwrap-panic establishment)) u1),
        certification-status: (>= new-score u70)
      })
    )
    
    (ok new-score)
  )
)

;; Acknowledge notification
(define-public (acknowledge-notification (notification-id uint))
  (let (
    (notification (map-get? consumer-notifications { notification-id: notification-id }))
  )
    (asserts! (var-get contract-active) ERR_NOT_AUTHORIZED)
    (asserts! (is-some notification) ERR_CONSUMER_NOT_FOUND)
    
    (map-set consumer-notifications
      { notification-id: notification-id }
      (merge (unwrap-panic notification) {
        acknowledged: true,
        acknowledged-at: (some stacks-block-height)
      })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get safety alert
(define-read-only (get-safety-alert (alert-id uint))
  (map-get? safety-alerts { alert-id: alert-id })
)

;; Get product recall
(define-read-only (get-product-recall (recall-id uint))
  (map-get? product-recalls { recall-id: recall-id })
)

;; Get consumer information
(define-read-only (get-consumer (consumer-id uint))
  (map-get? registered-consumers { consumer-id: consumer-id })
)

;; Get establishment compliance
(define-read-only (get-establishment-compliance (establishment-id (string-ascii 50)))
  (map-get? establishment-compliance { establishment-id: establishment-id })
)

;; Get consumer notification
(define-read-only (get-consumer-notification (notification-id uint))
  (map-get? consumer-notifications { notification-id: notification-id })
)

;; Check emergency mode status
(define-read-only (is-emergency-mode)
  (var-get emergency-mode)
)

;; Get contract status
(define-read-only (get-contract-status)
  {
    active: (var-get contract-active),
    emergency-mode: (var-get emergency-mode),
    next-alert-id: (var-get next-alert-id),
    next-recall-id: (var-get next-recall-id),
    next-notification-id: (var-get next-notification-id),
    next-consumer-id: (var-get next-consumer-id),
    owner: CONTRACT_OWNER
  }
)

;; Private functions

;; Send individual notification (private helper)
(define-private (send-notification (consumer-id uint))
  (let (
    (notification-id (var-get next-notification-id))
  )
    (map-set consumer-notifications
      { notification-id: notification-id }
      {
        alert-id: u0, ;; This would be set by the calling function
        consumer-id: consumer-id,
        notification-type: "SAFETY_ALERT",
        message: "Food safety alert notification",
        sent-at: stacks-block-height,
        delivery-method: "BLOCKCHAIN",
        acknowledged: false,
        acknowledged-at: none
      }
    )
    (var-set next-notification-id (+ notification-id u1))
    notification-id
  )
)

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

;; Deactivate emergency mode (owner only)
(define-public (deactivate-emergency-mode)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set emergency-mode false)
    (ok true)
  )
)

