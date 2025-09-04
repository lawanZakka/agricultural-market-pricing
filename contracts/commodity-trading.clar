
;; title: commodity-trading
;; version: 1.0.0
;; summary: Agricultural commodity trading platform with price discovery
;; description: A smart contract for managing agricultural commodity trades between farmers and buyers

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1))
(define-constant ERR_INVALID_COMMODITY (err u2))
(define-constant ERR_INVALID_PRICE (err u3))
(define-constant ERR_INVALID_QUANTITY (err u4))
(define-constant ERR_CONTRACT_NOT_FOUND (err u5))
(define-constant ERR_CONTRACT_ALREADY_FULFILLED (err u6))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u7))
(define-constant ERR_INVALID_QUALITY (err u8))

;; data vars
(define-data-var contract-id-nonce uint u0)
(define-data-var total-trades uint u0)

;; data maps
(define-map commodity-prices
  { commodity: (string-ascii 32) }
  { price: uint, last-updated: uint }
)

(define-map trade-contracts
  { contract-id: uint }
  {
    farmer: principal,
    buyer: principal,
    commodity: (string-ascii 32),
    quantity: uint,
    agreed-price: uint,
    quality-grade: (string-ascii 16),
    delivery-date: uint,
    status: (string-ascii 16),
    created-at: uint
  }
)

(define-map farmer-profiles
  { farmer: principal }
  { reputation: uint, total-contracts: uint, fulfilled-contracts: uint }
)

(define-map buyer-profiles
  { buyer: principal }
  { reputation: uint, total-contracts: uint, fulfilled-contracts: uint }
)

;; public functions

;; Update commodity price (only contract owner)
(define-public (update-commodity-price (commodity (string-ascii 32)) (price uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> price u0) ERR_INVALID_PRICE)
    (map-set commodity-prices
      { commodity: commodity }
      { price: price, last-updated: stacks-block-height }
    )
    (ok true)
  )
)

;; Create a new trade contract
(define-public (create-trade-contract
  (buyer principal)
  (commodity (string-ascii 32))
  (quantity uint)
  (agreed-price uint)
  (quality-grade (string-ascii 16))
  (delivery-date uint)
)
  (let
    ((contract-id (+ (var-get contract-id-nonce) u1)))
    (begin
      (asserts! (> quantity u0) ERR_INVALID_QUANTITY)
      (asserts! (> agreed-price u0) ERR_INVALID_PRICE)
      (asserts! (> delivery-date stacks-block-height) ERR_INVALID_COMMODITY)
      
      ;; Create the trade contract
      (map-set trade-contracts
        { contract-id: contract-id }
        {
          farmer: tx-sender,
          buyer: buyer,
          commodity: commodity,
          quantity: quantity,
          agreed-price: agreed-price,
          quality-grade: quality-grade,
          delivery-date: delivery-date,
          status: "pending",
          created-at: stacks-block-height
        }
      )
      
      ;; Update farmer profile
      (map-set farmer-profiles
        { farmer: tx-sender }
        (merge
          (default-to { reputation: u100, total-contracts: u0, fulfilled-contracts: u0 }
                     (map-get? farmer-profiles { farmer: tx-sender }))
          { total-contracts: (+ (get total-contracts
                                    (default-to { reputation: u100, total-contracts: u0, fulfilled-contracts: u0 }
                                               (map-get? farmer-profiles { farmer: tx-sender }))) u1) }
        )
      )
      
      ;; Update buyer profile
      (map-set buyer-profiles
        { buyer: buyer }
        (merge
          (default-to { reputation: u100, total-contracts: u0, fulfilled-contracts: u0 }
                     (map-get? buyer-profiles { buyer: buyer }))
          { total-contracts: (+ (get total-contracts
                                    (default-to { reputation: u100, total-contracts: u0, fulfilled-contracts: u0 }
                                               (map-get? buyer-profiles { buyer: buyer }))) u1) }
        )
      )
      
      (var-set contract-id-nonce contract-id)
      (ok contract-id)
    )
  )
)

;; Fulfill trade contract (buyer confirms delivery)
(define-public (fulfill-contract (contract-id uint))
  (let
    ((contract (unwrap! (map-get? trade-contracts { contract-id: contract-id }) ERR_CONTRACT_NOT_FOUND)))
    (begin
      (asserts! (is-eq tx-sender (get buyer contract)) ERR_UNAUTHORIZED)
      (asserts! (is-eq (get status contract) "pending") ERR_CONTRACT_ALREADY_FULFILLED)
      
      ;; Update contract status
      (map-set trade-contracts
        { contract-id: contract-id }
        (merge contract { status: "fulfilled" })
      )
      
      ;; Update farmer reputation
      (let ((farmer-profile (default-to { reputation: u100, total-contracts: u0, fulfilled-contracts: u0 }
                                        (map-get? farmer-profiles { farmer: (get farmer contract) }))))
        (map-set farmer-profiles
          { farmer: (get farmer contract) }
          (merge farmer-profile
                 { fulfilled-contracts: (+ (get fulfilled-contracts farmer-profile) u1),
                   reputation: (if (<= (+ (get reputation farmer-profile) u5) u200)
                              (+ (get reputation farmer-profile) u5)
                              u200) })
        )
      )
      
      ;; Update buyer reputation
      (let ((buyer-profile (default-to { reputation: u100, total-contracts: u0, fulfilled-contracts: u0 }
                                       (map-get? buyer-profiles { buyer: (get buyer contract) }))))
        (map-set buyer-profiles
          { buyer: (get buyer contract) }
          (merge buyer-profile
                 { fulfilled-contracts: (+ (get fulfilled-contracts buyer-profile) u1),
                   reputation: (if (<= (+ (get reputation buyer-profile) u5) u200)
                              (+ (get reputation buyer-profile) u5)
                              u200) })
        )
      )
      
      (var-set total-trades (+ (var-get total-trades) u1))
      (ok true)
    )
  )
)

;; read only functions

;; Get commodity price
(define-read-only (get-commodity-price (commodity (string-ascii 32)))
  (map-get? commodity-prices { commodity: commodity })
)

;; Get trade contract details
(define-read-only (get-trade-contract (contract-id uint))
  (map-get? trade-contracts { contract-id: contract-id })
)

;; Get farmer profile
(define-read-only (get-farmer-profile (farmer principal))
  (map-get? farmer-profiles { farmer: farmer })
)

;; Get buyer profile
(define-read-only (get-buyer-profile (buyer principal))
  (map-get? buyer-profiles { buyer: buyer })
)

;; Get total number of trades
(define-read-only (get-total-trades)
  (var-get total-trades)
)

;; Get current contract ID nonce
(define-read-only (get-contract-nonce)
  (var-get contract-id-nonce)
)
