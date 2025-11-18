;; Healthcare Data Marketplace Contract
;; A decentralized platform for monetizing clinical datasets with privacy-preserving access controls,
;; compliance verification, revenue distribution, and quality rating systems for healthcare data exchange

(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-DATASET-NOT-FOUND (err u101))
(define-constant ERR-RESOURCE-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-INVALID-PAYMENT-AMOUNT (err u104))
(define-constant ERR-ACCESS-TOKEN-EXPIRED (err u105))
(define-constant ERR-INVALID-TIME-DURATION (err u106))
(define-constant ERR-DATASET-UNAVAILABLE (err u107))
(define-constant ERR-INVALID-PERCENTAGE-VALUE (err u108))
(define-constant ERR-PAYMENT-TRANSACTION-FAILED (err u109))
(define-constant ERR-DUPLICATE-PAYMENT (err u110))
(define-constant ERR-INVALID-PARAMETER (err u111))
(define-constant ERR-STRING-VALIDATION-FAILED (err u112))
(define-constant ERR-INVALID-DATASET-IDENTIFIER (err u113))
(define-constant ERR-INVALID-PERMISSION-TYPE (err u114))
(define-constant ERR-INVALID-QUALITY-SCORE (err u115))

(define-constant contract-owner tx-sender)
(define-constant minimum-access-period u86400)
(define-constant maximum-access-period u31536000)
(define-constant marketplace-commission-rate u5)
(define-constant maximum-share-percentage u100)
(define-constant maximum-dataset-identifier u999999999)
(define-constant minimum-title-characters u3)
(define-constant minimum-description-characters u10)
(define-constant minimum-category-characters u2)

(define-data-var total-dataset-count uint u0)
(define-data-var cumulative-revenue-amount uint u0)
(define-data-var marketplace-commission-collected uint u0)
(define-data-var marketplace-paused-status bool false)

(define-map clinical-dataset-registry
  { dataset-id: uint }
  {
    dataset-owner: principal,
    dataset-title: (string-ascii 100),
    dataset-description: (string-ascii 500),
    dataset-category: (string-ascii 50),
    access-price-amount: uint,
    contributor-share-rate: uint,
    accumulated-earnings: uint,
    total-access-grants: uint,
    availability-status: bool,
    creation-block-height: uint,
    last-modified-block-height: uint,
    compliance-verification-status: bool,
    data-anonymization-tier: uint
  }
)

(define-map dataset-access-grants
  { dataset-id: uint, requesting-principal: principal }
  {
    access-granted-block: uint,
    access-expiration-block: uint,
    permission-category: (string-ascii 20),
    transaction-amount: uint,
    grant-active-status: bool
  }
)

(define-map healthcare-provider-profiles
  { provider-principal: principal }
  {
    published-dataset-count: uint,
    accumulated-provider-earnings: uint,
    provider-reputation-rating: uint,
    verification-badge-status: bool,
    account-creation-block: uint
  }
)

(define-map data-purchaser-profiles
  { purchaser-principal: principal }
  {
    completed-purchase-count: uint,
    total-expenditure-amount: uint,
    access-transaction-history-size: uint,
    purchaser-reputation-rating: uint,
    account-registration-block: uint
  }
)

(define-map contributor-revenue-allocations
  { dataset-id: uint, contributor-principal: principal }
  {
    allocation-percentage: uint,
    total-distribution-amount: uint,
    most-recent-payout-block: uint
  }
)

(define-map marketplace-transaction-ledger
  { transaction-identifier: uint }
  {
    transaction-initiator: principal,
    associated-dataset-id: uint,
    transaction-total-amount: uint,
    commission-deduction-amount: uint,
    owner-received-amount: uint,
    transaction-block-height: uint,
    transaction-completion-status: (string-ascii 20)
  }
)

(define-map dataset-quality-assessments
  { dataset-id: uint, assessor-principal: principal }
  {
    overall-quality-rating: uint,
    data-completeness-rating: uint,
    information-accuracy-rating: uint,
    written-review-content: (string-ascii 300),
    assessment-submission-block: uint
  }
)

(define-private (validate-title-string (title-input (string-ascii 100)))
  (and (>= (len title-input) minimum-title-characters) (<= (len title-input) u100))
)

(define-private (validate-description-string (description-input (string-ascii 500)))
  (and (>= (len description-input) minimum-description-characters) (<= (len description-input) u500))
)

(define-private (validate-category-string (category-input (string-ascii 50)))
  (and (>= (len category-input) minimum-category-characters) (<= (len category-input) u50))
)

(define-private (validate-review-string (review-input (string-ascii 300)))
  (<= (len review-input) u300)
)

(define-private (validate-dataset-identifier (identifier-value uint))
  (and (> identifier-value u0) (<= identifier-value maximum-dataset-identifier))
)

(define-private (validate-permission-type (permission-string (string-ascii 20)))
  (or (is-eq permission-string "read")
      (is-eq permission-string "analyze") 
      (is-eq permission-string "download"))
)

(define-private (validate-quality-score (score-value uint))
  (and (>= score-value u1) (<= score-value u10))
)

(define-private (generate-next-dataset-identifier)
  (+ (var-get total-dataset-count) u1)
)

(define-private (generate-transaction-identifier)
  (+ burn-block-height (var-get cumulative-revenue-amount))
)

(define-private (validate-percentage-range (percentage-value uint))
  (and (>= percentage-value u0) (<= percentage-value maximum-share-percentage))
)

(define-private (compute-marketplace-commission (payment-amount uint))
  (/ (* payment-amount marketplace-commission-rate) u100)
)

(define-private (compute-owner-distribution (payment-amount uint))
  (- payment-amount (compute-marketplace-commission payment-amount))
)

(define-private (check-access-validity (expiration-block uint))
  (<= burn-block-height expiration-block)
)

(define-private (refresh-provider-metrics (provider-address principal) (additional-earnings uint))
  (let ((existing-profile (default-to 
    { published-dataset-count: u0, accumulated-provider-earnings: u0, provider-reputation-rating: u50, 
      verification-badge-status: false, account-creation-block: burn-block-height }
    (map-get? healthcare-provider-profiles { provider-principal: provider-address }))))
    (begin
      (map-set healthcare-provider-profiles
        { provider-principal: provider-address }
        (merge existing-profile 
          { accumulated-provider-earnings: (+ (get accumulated-provider-earnings existing-profile) additional-earnings) }))
      true
    )
  )
)

(define-private (refresh-purchaser-metrics (purchaser-address principal) (expenditure-amount uint))
  (let ((existing-profile (default-to
    { completed-purchase-count: u0, total-expenditure-amount: u0, access-transaction-history-size: u0,
      purchaser-reputation-rating: u50, account-registration-block: burn-block-height }
    (map-get? data-purchaser-profiles { purchaser-principal: purchaser-address }))))
    (begin
      (map-set data-purchaser-profiles
        { purchaser-principal: purchaser-address }
        (merge existing-profile 
          { completed-purchase-count: (+ (get completed-purchase-count existing-profile) u1),
            total-expenditure-amount: (+ (get total-expenditure-amount existing-profile) expenditure-amount) }))
      true
    )
  )
)

(define-public (publish-clinical-dataset 
  (dataset-title (string-ascii 100))
  (dataset-description (string-ascii 500))
  (dataset-category (string-ascii 50))
  (access-pricing uint)
  (contributor-revenue-percentage uint)
  (anonymization-tier uint))
  
  (let ((new-dataset-id (generate-next-dataset-identifier))
        (current-block-height burn-block-height))
    
    (asserts! (validate-title-string dataset-title) ERR-STRING-VALIDATION-FAILED)
    (asserts! (validate-description-string dataset-description) ERR-STRING-VALIDATION-FAILED)
    (asserts! (validate-category-string dataset-category) ERR-STRING-VALIDATION-FAILED)
    (asserts! (> access-pricing u0) ERR-INVALID-PAYMENT-AMOUNT)
    (asserts! (validate-percentage-range contributor-revenue-percentage) ERR-INVALID-PERCENTAGE-VALUE)
    (asserts! (and (>= anonymization-tier u1) (<= anonymization-tier u5)) ERR-INVALID-PARAMETER)
    (asserts! (not (var-get marketplace-paused-status)) ERR-UNAUTHORIZED-ACCESS)
    
    (map-set clinical-dataset-registry
      { dataset-id: new-dataset-id }
      {
        dataset-owner: tx-sender,
        dataset-title: dataset-title,
        dataset-description: dataset-description,
        dataset-category: dataset-category,
        access-price-amount: access-pricing,
        contributor-share-rate: contributor-revenue-percentage,
        accumulated-earnings: u0,
        total-access-grants: u0,
        availability-status: true,
        creation-block-height: current-block-height,
        last-modified-block-height: current-block-height,
        compliance-verification-status: false,
        data-anonymization-tier: anonymization-tier
      }
    )
    
    (let ((existing-profile (default-to
      { published-dataset-count: u0, accumulated-provider-earnings: u0, provider-reputation-rating: u50,
        verification-badge-status: false, account-creation-block: current-block-height }
      (map-get? healthcare-provider-profiles { provider-principal: tx-sender }))))
      (map-set healthcare-provider-profiles
        { provider-principal: tx-sender }
        (merge existing-profile 
          { published-dataset-count: (+ (get published-dataset-count existing-profile) u1) }))
    )
    
    (var-set total-dataset-count new-dataset-id)
    
    (ok new-dataset-id)
  )
)

(define-public (acquire-dataset-access 
  (target-dataset-id uint)
  (requested-access-duration uint)
  (permission-type (string-ascii 20)))
  
  (let ((dataset-information (unwrap! (map-get? clinical-dataset-registry { dataset-id: target-dataset-id }) ERR-DATASET-NOT-FOUND))
        (new-transaction-id (generate-transaction-identifier))
        (current-block-height burn-block-height)
        (calculated-expiration-block (+ current-block-height requested-access-duration))
        (required-payment-amount (get access-price-amount dataset-information))
        (calculated-commission (compute-marketplace-commission required-payment-amount))
        (calculated-owner-share (compute-owner-distribution required-payment-amount)))
    
    (asserts! (validate-dataset-identifier target-dataset-id) ERR-INVALID-DATASET-IDENTIFIER)
    (asserts! (validate-permission-type permission-type) ERR-INVALID-PERMISSION-TYPE)
    (asserts! (get availability-status dataset-information) ERR-DATASET-UNAVAILABLE)
    (asserts! (and (>= requested-access-duration minimum-access-period) 
                   (<= requested-access-duration maximum-access-period)) ERR-INVALID-TIME-DURATION)
    (asserts! (> required-payment-amount u0) ERR-INVALID-PAYMENT-AMOUNT)
    (asserts! (not (var-get marketplace-paused-status)) ERR-UNAUTHORIZED-ACCESS)
    
    (let ((current-access-record (map-get? dataset-access-grants 
                            { dataset-id: target-dataset-id, requesting-principal: tx-sender })))
      (match current-access-record
        existing-record (asserts! (not (check-access-validity (get access-expiration-block existing-record))) ERR-RESOURCE-ALREADY-EXISTS)
        true
      )
    )
    
    (try! (stx-transfer? required-payment-amount tx-sender (get dataset-owner dataset-information)))
    
    (map-set dataset-access-grants
      { dataset-id: target-dataset-id, requesting-principal: tx-sender }
      {
        access-granted-block: current-block-height,
        access-expiration-block: calculated-expiration-block,
        permission-category: permission-type,
        transaction-amount: required-payment-amount,
        grant-active-status: true
      }
    )
    
    (map-set marketplace-transaction-ledger
      { transaction-identifier: new-transaction-id }
      {
        transaction-initiator: tx-sender,
        associated-dataset-id: target-dataset-id,
        transaction-total-amount: required-payment-amount,
        commission-deduction-amount: calculated-commission,
        owner-received-amount: calculated-owner-share,
        transaction-block-height: current-block-height,
        transaction-completion-status: "completed"
      }
    )
    
    (map-set clinical-dataset-registry
      { dataset-id: target-dataset-id }
      (merge dataset-information {
        accumulated-earnings: (+ (get accumulated-earnings dataset-information) calculated-owner-share),
        total-access-grants: (+ (get total-access-grants dataset-information) u1),
        last-modified-block-height: current-block-height
      })
    )
    
    (var-set cumulative-revenue-amount (+ (var-get cumulative-revenue-amount) required-payment-amount))
    (var-set marketplace-commission-collected (+ (var-get marketplace-commission-collected) calculated-commission))
    
    (refresh-provider-metrics (get dataset-owner dataset-information) calculated-owner-share)
    (refresh-purchaser-metrics tx-sender required-payment-amount)
    
    (ok { access-granted: true, expires-at: calculated-expiration-block, payment-id: new-transaction-id })
  )
)

(define-public (verify-dataset-access (target-dataset-id uint) (requesting-principal principal))
  (begin
    (asserts! (validate-dataset-identifier target-dataset-id) ERR-INVALID-DATASET-IDENTIFIER)
    
    (let ((access-record (unwrap! (map-get? dataset-access-grants 
                                 { dataset-id: target-dataset-id, requesting-principal: requesting-principal }) ERR-DATASET-NOT-FOUND)))
      (if (and (get grant-active-status access-record) 
               (check-access-validity (get access-expiration-block access-record)))
        (ok access-record)
        ERR-ACCESS-TOKEN-EXPIRED
      )
    )
  )
)

(define-public (submit-dataset-quality-rating 
  (target-dataset-id uint)
  (overall-quality uint)
  (data-completeness uint) 
  (information-accuracy uint)
  (review-commentary (string-ascii 300)))
  
  (let ((dataset-record (unwrap! (map-get? clinical-dataset-registry { dataset-id: target-dataset-id }) ERR-DATASET-NOT-FOUND))
        (access-record (unwrap! (map-get? dataset-access-grants 
                               { dataset-id: target-dataset-id, requesting-principal: tx-sender }) ERR-UNAUTHORIZED-ACCESS)))
    
    (asserts! (validate-dataset-identifier target-dataset-id) ERR-INVALID-DATASET-IDENTIFIER)
    (asserts! (validate-quality-score overall-quality) ERR-INVALID-QUALITY-SCORE)
    (asserts! (validate-quality-score data-completeness) ERR-INVALID-QUALITY-SCORE)
    (asserts! (validate-quality-score information-accuracy) ERR-INVALID-QUALITY-SCORE)
    (asserts! (validate-review-string review-commentary) ERR-STRING-VALIDATION-FAILED)
    
    (asserts! (and (get grant-active-status access-record) 
                   (check-access-validity (get access-expiration-block access-record))) ERR-ACCESS-TOKEN-EXPIRED)
    
    (map-set dataset-quality-assessments
      { dataset-id: target-dataset-id, assessor-principal: tx-sender }
      {
        overall-quality-rating: overall-quality,
        data-completeness-rating: data-completeness,
        information-accuracy-rating: information-accuracy,
        written-review-content: review-commentary,
        assessment-submission-block: burn-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (modify-dataset-metadata 
  (target-dataset-id uint)
  (updated-title (string-ascii 100))
  (updated-description (string-ascii 500))
  (updated-pricing uint))
  
  (let ((dataset-record (unwrap! (map-get? clinical-dataset-registry { dataset-id: target-dataset-id }) ERR-DATASET-NOT-FOUND)))
    
    (asserts! (validate-dataset-identifier target-dataset-id) ERR-INVALID-DATASET-IDENTIFIER)
    (asserts! (validate-title-string updated-title) ERR-STRING-VALIDATION-FAILED)
    (asserts! (validate-description-string updated-description) ERR-STRING-VALIDATION-FAILED)
    (asserts! (> updated-pricing u0) ERR-INVALID-PAYMENT-AMOUNT)
    
    (asserts! (is-eq tx-sender (get dataset-owner dataset-record)) ERR-UNAUTHORIZED-ACCESS)
    
    (map-set clinical-dataset-registry
      { dataset-id: target-dataset-id }
      (merge dataset-record {
        dataset-title: updated-title,
        dataset-description: updated-description,
        access-price-amount: updated-pricing,
        last-modified-block-height: burn-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (update-compliance-verification (target-dataset-id uint) (verification-status bool))
  (let ((dataset-record (unwrap! (map-get? clinical-dataset-registry { dataset-id: target-dataset-id }) ERR-DATASET-NOT-FOUND)))
    
    (asserts! (validate-dataset-identifier target-dataset-id) ERR-INVALID-DATASET-IDENTIFIER)
    
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    
    (map-set clinical-dataset-registry
      { dataset-id: target-dataset-id }
      (merge dataset-record {
        compliance-verification-status: verification-status,
        last-modified-block-height: burn-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (toggle-dataset-availability-status (target-dataset-id uint))
  (let ((dataset-record (unwrap! (map-get? clinical-dataset-registry { dataset-id: target-dataset-id }) ERR-DATASET-NOT-FOUND)))
    
    (asserts! (validate-dataset-identifier target-dataset-id) ERR-INVALID-DATASET-IDENTIFIER)
    
    (asserts! (is-eq tx-sender (get dataset-owner dataset-record)) ERR-UNAUTHORIZED-ACCESS)
    
    (map-set clinical-dataset-registry
      { dataset-id: target-dataset-id }
      (merge dataset-record {
        availability-status: (not (get availability-status dataset-record)),
        last-modified-block-height: burn-block-height
      })
    )
    
    (ok (not (get availability-status dataset-record)))
  )
)

(define-public (activate-emergency-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set marketplace-paused-status true)
    (ok true)
  )
)

(define-public (deactivate-emergency-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set marketplace-paused-status false)
    (ok true)
  )
)

(define-read-only (retrieve-dataset-information (target-dataset-id uint))
  (if (validate-dataset-identifier target-dataset-id)
    (map-get? clinical-dataset-registry { dataset-id: target-dataset-id })
    none
  )
)

(define-read-only (retrieve-access-permissions (target-dataset-id uint) (requesting-principal principal))
  (if (validate-dataset-identifier target-dataset-id)
    (map-get? dataset-access-grants { dataset-id: target-dataset-id, requesting-principal: requesting-principal })
    none
  )
)

(define-read-only (retrieve-provider-profile (provider-address principal))
  (map-get? healthcare-provider-profiles { provider-principal: provider-address })
)

(define-read-only (retrieve-purchaser-profile (purchaser-address principal))
  (map-get? data-purchaser-profiles { purchaser-principal: purchaser-address })
)

(define-read-only (retrieve-transaction-details (transaction-id uint))
  (map-get? marketplace-transaction-ledger { transaction-identifier: transaction-id })
)

(define-read-only (retrieve-quality-assessment (target-dataset-id uint) (assessor-address principal))
  (if (validate-dataset-identifier target-dataset-id)
    (map-get? dataset-quality-assessments { dataset-id: target-dataset-id, assessor-principal: assessor-address })
    none
  )
)

(define-read-only (retrieve-marketplace-statistics)
  {
    total-data-sets: (var-get total-dataset-count),
    total-revenue: (var-get cumulative-revenue-amount),
    platform-fee-collected: (var-get marketplace-commission-collected),
    is-paused: (var-get marketplace-paused-status)
  }
)

(define-read-only (check-marketplace-pause-status)
  (var-get marketplace-paused-status)
)

(define-read-only (retrieve-revenue-allocation (target-dataset-id uint) (contributor-address principal))
  (if (validate-dataset-identifier target-dataset-id)
    (map-get? contributor-revenue-allocations { dataset-id: target-dataset-id, contributor-principal: contributor-address })
    none
  )
)

(define-read-only (calculate-access-pricing (target-dataset-id uint) (access-duration uint))
  (if (validate-dataset-identifier target-dataset-id)
    (let ((dataset-record (unwrap! (map-get? clinical-dataset-registry { dataset-id: target-dataset-id }) ERR-DATASET-NOT-FOUND)))
      (ok {
        base-cost: (get access-price-amount dataset-record),
        platform-fee: (compute-marketplace-commission (get access-price-amount dataset-record)),
        total-cost: (get access-price-amount dataset-record)
      })
    )
    ERR-INVALID-DATASET-IDENTIFIER
  )
)