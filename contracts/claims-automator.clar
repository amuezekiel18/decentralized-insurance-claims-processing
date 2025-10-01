;; Insurance Claims Automator
;; A decentralized platform for automated insurance claim processing
;; using AI verification, IoT sensors, and satellite data

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_CLAIM_NOT_FOUND (err u101))
(define-constant ERR_CLAIM_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_CLAIM_STATUS (err u103))
(define-constant ERR_INSUFFICIENT_FUNDS (err u104))
(define-constant ERR_FRAUD_DETECTED (err u105))
(define-constant ERR_INVALID_DAMAGE_ASSESSMENT (err u106))

;; Claim Status Constants
(define-constant STATUS_SUBMITTED u1)
(define-constant STATUS_AI_PROCESSING u2)
(define-constant STATUS_IOT_VERIFICATION u3)
(define-constant STATUS_SATELLITE_VERIFICATION u4)
(define-constant STATUS_FRAUD_REVIEW u5)
(define-constant STATUS_APPROVED u6)
(define-constant STATUS_REJECTED u7)
(define-constant STATUS_PAID u8)

;; Data Variables
(define-data-var claim-id-counter uint u0)
(define-data-var total-claims-processed uint u0)
(define-data-var total-payouts uint u0)
(define-data-var fraud-detection-threshold uint u85) ;; 85% confidence threshold
(define-data-var ai-assessment-weight uint u40)
(define-data-var iot-verification-weight uint u30)
(define-data-var satellite-data-weight uint u30)

;; Data Maps
(define-map claims
    { claim-id: uint }
    {
        claimant: principal,
        policy-id: (string-ascii 50),
        claim-type: (string-ascii 20),
        amount-claimed: uint,
        damage-description: (string-utf8 500),
        status: uint,
        timestamp: uint,
        ai-assessment-score: uint,
        iot-verification-score: uint,
        satellite-verification-score: uint,
        fraud-risk-score: uint,
        final-payout: uint
    }
)

(define-map policy-holders
    { holder: principal }
    {
        policy-id: (string-ascii 50),
        premium-paid: uint,
        coverage-amount: uint,
        active: bool,
        claim-history: (list 50 uint)
    }
)

(define-map ai-assessors
    { assessor-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        accuracy-rating: uint,
        total-assessments: uint,
        active: bool
    }
)

(define-map iot-sensors
    { sensor-id: (string-ascii 50) }
    {
        location: (string-ascii 100),
        sensor-type: (string-ascii 50),
        reliability-score: uint,
        active: bool
    }
)

(define-map fraud-patterns
    { pattern-id: uint }
    {
        pattern-description: (string-utf8 200),
        risk-level: uint,
        detection-count: uint
    }
)

;; Private Functions
(define-private (calculate-composite-score (ai-score uint) (iot-score uint) (satellite-score uint))
    (let (
        (ai-weighted (* ai-score (var-get ai-assessment-weight)))
        (iot-weighted (* iot-score (var-get iot-verification-weight)))
        (satellite-weighted (* satellite-score (var-get satellite-data-weight)))
    )
    (/ (+ ai-weighted iot-weighted satellite-weighted) u100)
    )
)

(define-private (detect-fraud-patterns (claim-id uint) (claimant principal))
    (let (
        (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) u0))
        (holder-data (default-to 
            { policy-id: "", premium-paid: u0, coverage-amount: u0, active: false, claim-history: (list) }
            (map-get? policy-holders { holder: claimant })
        ))
        (claim-frequency (len (get claim-history holder-data)))
        (amount-ratio (/ (get amount-claimed claim-data) (if (> (get coverage-amount holder-data) u1) (get coverage-amount holder-data) u1)))
    )
    (if (> claim-frequency u5) 
        u90 ;; High frequency claims
        (if (> amount-ratio u80) 
            u85 ;; High amount claims
            (if (< (get premium-paid holder-data) u1000) 
                u75 ;; Low premium payers
                u20 ;; Low fraud risk
            )
        )
    )
    )
)

(define-private (process-payout (claim-id uint))
    (let (
        (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) false))
        (composite-score (calculate-composite-score 
            (get ai-assessment-score claim-data)
            (get iot-verification-score claim-data)
            (get satellite-verification-score claim-data)
        ))
        (fraud-score (get fraud-risk-score claim-data))
        (payout-amount (if (and (>= composite-score u70) (<= fraud-score (var-get fraud-detection-threshold)))
            (get amount-claimed claim-data)
            u0
        ))
    )
    (if (> payout-amount u0)
        (begin
            (map-set claims { claim-id: claim-id }
                (merge claim-data { 
                    status: STATUS_APPROVED,
                    final-payout: payout-amount 
                })
            )
            (var-set total-payouts (+ (var-get total-payouts) payout-amount))
            true
        )
        (begin
            (map-set claims { claim-id: claim-id }
                (merge claim-data { status: STATUS_REJECTED })
            )
            false
        )
    )
    )
)

;; Public Functions
(define-public (register-policy-holder (policy-id (string-ascii 50)) (coverage-amount uint) (premium uint))
    (begin
        (asserts! (> coverage-amount u0) ERR_INVALID_CLAIM_STATUS)
        (asserts! (> premium u0) ERR_INVALID_CLAIM_STATUS)
        (map-set policy-holders { holder: tx-sender }
            {
                policy-id: policy-id,
                premium-paid: premium,
                coverage-amount: coverage-amount,
                active: true,
                claim-history: (list)
            }
        )
        (ok true)
    )
)

(define-public (submit-claim (policy-id (string-ascii 50)) (claim-type (string-ascii 20)) (amount uint) (description (string-utf8 500)))
    (let (
        (new-claim-id (+ (var-get claim-id-counter) u1))
        (holder-data (unwrap! (map-get? policy-holders { holder: tx-sender }) ERR_NOT_AUTHORIZED))
    )
    (asserts! (get active holder-data) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get policy-id holder-data) policy-id) ERR_NOT_AUTHORIZED)
    (asserts! (<= amount (get coverage-amount holder-data)) ERR_INVALID_CLAIM_STATUS)
    (asserts! (> amount u0) ERR_INVALID_CLAIM_STATUS)
    
    (map-set claims { claim-id: new-claim-id }
        {
            claimant: tx-sender,
            policy-id: policy-id,
            claim-type: claim-type,
            amount-claimed: amount,
            damage-description: description,
            status: STATUS_SUBMITTED,
            timestamp: block-height,
            ai-assessment-score: u0,
            iot-verification-score: u0,
            satellite-verification-score: u0,
            fraud-risk-score: u0,
            final-payout: u0
        }
    )
    
    ;; Update claim history
    (let ((updated-history (unwrap! (as-max-len? (append (get claim-history holder-data) new-claim-id) u50) ERR_INVALID_CLAIM_STATUS)))
        (map-set policy-holders { holder: tx-sender }
            (merge holder-data { claim-history: updated-history })
        )
    )
    
    (var-set claim-id-counter new-claim-id)
    (ok new-claim-id)
    )
)

(define-public (update-ai-assessment (claim-id uint) (assessor-id (string-ascii 50)) (score uint))
    (let (
        (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
        (assessor-data (unwrap! (map-get? ai-assessors { assessor-id: assessor-id }) ERR_NOT_AUTHORIZED))
    )
    (asserts! (get active assessor-data) ERR_NOT_AUTHORIZED)
    (asserts! (<= score u100) ERR_INVALID_DAMAGE_ASSESSMENT)
    (asserts! (is-eq (get status claim-data) STATUS_SUBMITTED) ERR_INVALID_CLAIM_STATUS)
    
    (map-set claims { claim-id: claim-id }
        (merge claim-data {
            ai-assessment-score: score,
            status: STATUS_AI_PROCESSING
        })
    )
    
    ;; Update assessor stats
    (map-set ai-assessors { assessor-id: assessor-id }
        (merge assessor-data { 
            total-assessments: (+ (get total-assessments assessor-data) u1)
        })
    )
    
    (ok true)
    )
)

(define-public (update-iot-verification (claim-id uint) (sensor-id (string-ascii 50)) (score uint))
    (let (
        (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
        (sensor-data (unwrap! (map-get? iot-sensors { sensor-id: sensor-id }) ERR_NOT_AUTHORIZED))
    )
    (asserts! (get active sensor-data) ERR_NOT_AUTHORIZED)
    (asserts! (<= score u100) ERR_INVALID_DAMAGE_ASSESSMENT)
    (asserts! (is-eq (get status claim-data) STATUS_AI_PROCESSING) ERR_INVALID_CLAIM_STATUS)
    
    (map-set claims { claim-id: claim-id }
        (merge claim-data {
            iot-verification-score: score,
            status: STATUS_IOT_VERIFICATION
        })
    )
    
    (ok true)
    )
)

(define-public (update-satellite-verification (claim-id uint) (score uint))
    (let (
        (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= score u100) ERR_INVALID_DAMAGE_ASSESSMENT)
    (asserts! (is-eq (get status claim-data) STATUS_IOT_VERIFICATION) ERR_INVALID_CLAIM_STATUS)
    
    (map-set claims { claim-id: claim-id }
        (merge claim-data {
            satellite-verification-score: score,
            status: STATUS_SATELLITE_VERIFICATION
        })
    )
    
    (ok true)
    )
)

(define-public (process-claim-final (claim-id uint))
    (let (
        (claim-data (unwrap! (map-get? claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
        (fraud-score (detect-fraud-patterns claim-id (get claimant claim-data)))
    )
    (asserts! (is-eq (get status claim-data) STATUS_SATELLITE_VERIFICATION) ERR_INVALID_CLAIM_STATUS)
    
    ;; Update fraud score
    (map-set claims { claim-id: claim-id }
        (merge claim-data { fraud-risk-score: fraud-score })
    )
    
    ;; Process payout
    (let ((payout-successful (process-payout claim-id)))
        (var-set total-claims-processed (+ (var-get total-claims-processed) u1))
        (if payout-successful
            (begin
                (map-set claims { claim-id: claim-id }
                    (merge (unwrap! (map-get? claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND) 
                           { status: STATUS_PAID })
                )
                (ok "Claim approved and payment processed")
            )
            (ok "Claim rejected due to insufficient verification or fraud risk")
        )
    )
    )
)

(define-public (register-ai-assessor (assessor-id (string-ascii 50)) (name (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (map-set ai-assessors { assessor-id: assessor-id }
            {
                name: name,
                accuracy-rating: u80,
                total-assessments: u0,
                active: true
            }
        )
        (ok true)
    )
)

(define-public (register-iot-sensor (sensor-id (string-ascii 50)) (location (string-ascii 100)) (sensor-type (string-ascii 50)))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (map-set iot-sensors { sensor-id: sensor-id }
            {
                location: location,
                sensor-type: sensor-type,
                reliability-score: u85,
                active: true
            }
        )
        (ok true)
    )
)

;; Read-only functions
(define-read-only (get-claim-details (claim-id uint))
    (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-policy-holder-info (holder principal))
    (map-get? policy-holders { holder: holder })
)

(define-read-only (get-claim-status (claim-id uint))
    (match (map-get? claims { claim-id: claim-id })
        claim-data (ok (get status claim-data))
        ERR_CLAIM_NOT_FOUND
    )
)

(define-read-only (get-platform-stats)
    (ok {
        total-claims: (var-get total-claims-processed),
        total-payouts: (var-get total-payouts),
        current-claim-id: (var-get claim-id-counter)
    })
)

(define-read-only (get-fraud-detection-threshold)
    (var-get fraud-detection-threshold)
)
