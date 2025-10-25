;; title: collection-route-optimizer
;; version: 1.0.0
;; summary: Optimizes waste collection routes across municipalities with disposal coordination and payment settlement
;; description: A comprehensive smart contract for decentralized waste management coordination

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-capacity (err u105))
(define-constant err-invalid-waste-type (err u106))
(define-constant err-route-not-optimized (err u107))
(define-constant err-already-collected (err u108))

;; Waste type constants
(define-constant waste-type-general u0)
(define-constant waste-type-recyclable u1)
(define-constant waste-type-organic u2)
(define-constant waste-type-hazardous u3)

;; Collection status constants
(define-constant status-pending u0)
(define-constant status-scheduled u1)
(define-constant status-in-progress u2)
(define-constant status-collected u3)
(define-constant status-disposed u4)

;; Route status constants
(define-constant route-pending u0)
(define-constant route-optimized u1)
(define-constant route-active u2)
(define-constant route-completed u3)

;; Data Variables
(define-data-var municipality-id-nonce uint u0)
(define-data-var waste-location-id-nonce uint u0)
(define-data-var route-id-nonce uint u0)
(define-data-var disposal-facility-id-nonce uint u0)
(define-data-var collection-id-nonce uint u0)
(define-data-var total-waste-collected uint u0)
(define-data-var total-cost-saved uint u0)

;; Data Maps

;; Municipality registry
(define-map municipalities
  { municipality-id: uint }
  {
    name: (string-ascii 100),
    admin: principal,
    active: bool,
    total-waste-points: uint,
    total-collections: uint,
    cost-per-ton: uint,
    joined-at: uint
  }
)

;; Municipality wallet to ID mapping
(define-map municipality-wallet-to-id
  { wallet: principal }
  { municipality-id: uint }
)

;; Waste collection locations
(define-map waste-locations
  { location-id: uint }
  {
    municipality-id: uint,
    location-name: (string-ascii 100),
    latitude: int,
    longitude: int,
    waste-type: uint,
    estimated-volume: uint,
    priority: uint,
    status: uint,
    registered-at: uint,
    collected-at: (optional uint)
  }
)

;; Optimized collection routes
(define-map collection-routes
  { route-id: uint }
  {
    route-name: (string-ascii 100),
    municipalities: (list 10 uint),
    total-locations: uint,
    estimated-distance: uint,
    estimated-cost: uint,
    actual-cost: uint,
    status: uint,
    optimized-at: uint,
    completed-at: (optional uint)
  }
)

;; Route location assignments
(define-map route-locations
  { route-id: uint, sequence: uint }
  { location-id: uint }
)

;; Disposal facilities
(define-map disposal-facilities
  { facility-id: uint }
  {
    name: (string-ascii 100),
    location-name: (string-ascii 100),
    waste-types-accepted: (list 4 uint),
    capacity-tons: uint,
    current-load: uint,
    cost-per-ton: uint,
    active: bool,
    registered-at: uint
  }
)

;; Collection records
(define-map collections
  { collection-id: uint }
  {
    route-id: uint,
    location-id: uint,
    municipality-id: uint,
    volume-collected: uint,
    waste-type: uint,
    facility-id: uint,
    collection-cost: uint,
    disposal-cost: uint,
    collected-at: uint
  }
)

;; Municipality payment balances
(define-map municipality-balances
  { municipality-id: uint }
  {
    total-paid: uint,
    total-owed: uint,
    balance: int
  }
)

;; Cost sharing agreements
(define-map cost-sharing
  { route-id: uint, municipality-id: uint }
  {
    share-percentage: uint,
    amount-owed: uint,
    amount-paid: uint
  }
)

;; Performance metrics
(define-map municipality-metrics
  { municipality-id: uint }
  {
    total-waste-tons: uint,
    total-routes-participated: uint,
    average-cost-per-ton: uint,
    cost-savings-percentage: uint
  }
)

;; Public Functions

;; Register a municipality
(define-public (register-municipality (name (string-ascii 100)) (cost-per-ton uint))
  (let
    (
      (new-municipality-id (+ (var-get municipality-id-nonce) u1))
      (caller tx-sender)
    )
    ;; Check if municipality already registered
    (asserts! (is-none (map-get? municipality-wallet-to-id { wallet: caller })) err-already-exists)
    
    ;; Create municipality record
    (map-set municipalities
      { municipality-id: new-municipality-id }
      {
        name: name,
        admin: caller,
        active: true,
        total-waste-points: u0,
        total-collections: u0,
        cost-per-ton: cost-per-ton,
        joined-at: stacks-block-height
      }
    )
    
    ;; Map wallet to municipality ID
    (map-set municipality-wallet-to-id
      { wallet: caller }
      { municipality-id: new-municipality-id }
    )
    
    ;; Initialize balance
    (map-set municipality-balances
      { municipality-id: new-municipality-id }
      {
        total-paid: u0,
        total-owed: u0,
        balance: 0
      }
    )
    
    ;; Initialize metrics
    (map-set municipality-metrics
      { municipality-id: new-municipality-id }
      {
        total-waste-tons: u0,
        total-routes-participated: u0,
        average-cost-per-ton: u0,
        cost-savings-percentage: u0
      }
    )
    
    ;; Update counter
    (var-set municipality-id-nonce new-municipality-id)
    
    (ok new-municipality-id)
  )
)

;; Register a waste collection location
(define-public (register-waste-location (location-name (string-ascii 100)) (latitude int) (longitude int) (waste-type uint) (estimated-volume uint) (priority uint))
  (let
    (
      (new-location-id (+ (var-get waste-location-id-nonce) u1))
      (municipality-mapping (unwrap! (map-get? municipality-wallet-to-id { wallet: tx-sender }) err-unauthorized))
      (municipality-id (get municipality-id municipality-mapping))
      (municipality-data (unwrap! (map-get? municipalities { municipality-id: municipality-id }) err-not-found))
    )
    ;; Verify waste type is valid
    (asserts! (<= waste-type waste-type-hazardous) err-invalid-waste-type)
    
    ;; Create waste location record
    (map-set waste-locations
      { location-id: new-location-id }
      {
        municipality-id: municipality-id,
        location-name: location-name,
        latitude: latitude,
        longitude: longitude,
        waste-type: waste-type,
        estimated-volume: estimated-volume,
        priority: priority,
        status: status-pending,
        registered-at: stacks-block-height,
        collected-at: none
      }
    )
    
    ;; Update municipality waste point count
    (map-set municipalities
      { municipality-id: municipality-id }
      (merge municipality-data { 
        total-waste-points: (+ (get total-waste-points municipality-data) u1)
      })
    )
    
    ;; Update counter
    (var-set waste-location-id-nonce new-location-id)
    
    (ok new-location-id)
  )
)

;; Register a disposal facility
(define-public (register-disposal-facility (name (string-ascii 100)) (location-name (string-ascii 100)) (waste-types-accepted (list 4 uint)) (capacity-tons uint) (cost-per-ton uint))
  (let
    (
      (new-facility-id (+ (var-get disposal-facility-id-nonce) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set disposal-facilities
      { facility-id: new-facility-id }
      {
        name: name,
        location-name: location-name,
        waste-types-accepted: waste-types-accepted,
        capacity-tons: capacity-tons,
        current-load: u0,
        cost-per-ton: cost-per-ton,
        active: true,
        registered-at: stacks-block-height
      }
    )
    
    (var-set disposal-facility-id-nonce new-facility-id)
    
    (ok new-facility-id)
  )
)

;; Create an optimized collection route
(define-public (create-optimized-route (route-name (string-ascii 100)) (municipalities-list (list 10 uint)) (location-ids (list 20 uint)) (estimated-distance uint) (estimated-cost uint))
  (let
    (
      (new-route-id (+ (var-get route-id-nonce) u1))
      (total-locations (len location-ids))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    ;; Create route record
    (map-set collection-routes
      { route-id: new-route-id }
      {
        route-name: route-name,
        municipalities: municipalities-list,
        total-locations: total-locations,
        estimated-distance: estimated-distance,
        estimated-cost: estimated-cost,
        actual-cost: u0,
        status: route-optimized,
        optimized-at: stacks-block-height,
        completed-at: none
      }
    )
    
    ;; Update route ID counter
    (var-set route-id-nonce new-route-id)
    
    (ok new-route-id)
  )
)

;; Assign cost sharing for a route
(define-public (assign-cost-sharing (route-id uint) (municipality-id uint) (share-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? collection-routes { route-id: route-id })) err-not-found)
    (asserts! (is-some (map-get? municipalities { municipality-id: municipality-id })) err-not-found)
    
    (map-set cost-sharing
      { route-id: route-id, municipality-id: municipality-id }
      {
        share-percentage: share-percentage,
        amount-owed: u0,
        amount-paid: u0
      }
    )
    
    (ok true)
  )
)

;; Start a collection route
(define-public (start-route (route-id uint))
  (let
    (
      (route-data (unwrap! (map-get? collection-routes { route-id: route-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status route-data) route-optimized) err-invalid-status)
    
    (map-set collection-routes
      { route-id: route-id }
      (merge route-data { status: route-active })
    )
    
    (ok true)
  )
)

;; Record a collection
(define-public (record-collection (route-id uint) (location-id uint) (volume-collected uint) (facility-id uint) (collection-cost uint) (disposal-cost uint))
  (let
    (
      (new-collection-id (+ (var-get collection-id-nonce) u1))
      (location-data (unwrap! (map-get? waste-locations { location-id: location-id }) err-not-found))
      (municipality-id (get municipality-id location-data))
      (waste-type (get waste-type location-data))
      (facility-data (unwrap! (map-get? disposal-facilities { facility-id: facility-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status location-data) status-pending) err-already-collected)
    
    ;; Verify facility has capacity
    (asserts! (<= (+ (get current-load facility-data) volume-collected) (get capacity-tons facility-data)) err-insufficient-capacity)
    
    ;; Create collection record
    (map-set collections
      { collection-id: new-collection-id }
      {
        route-id: route-id,
        location-id: location-id,
        municipality-id: municipality-id,
        volume-collected: volume-collected,
        waste-type: waste-type,
        facility-id: facility-id,
        collection-cost: collection-cost,
        disposal-cost: disposal-cost,
        collected-at: stacks-block-height
      }
    )
    
    ;; Update location status
    (map-set waste-locations
      { location-id: location-id }
      (merge location-data { 
        status: status-collected,
        collected-at: (some stacks-block-height)
      })
    )
    
    ;; Update facility load
    (map-set disposal-facilities
      { facility-id: facility-id }
      (merge facility-data { 
        current-load: (+ (get current-load facility-data) volume-collected)
      })
    )
    
    ;; Update counters
    (var-set collection-id-nonce new-collection-id)
    (var-set total-waste-collected (+ (var-get total-waste-collected) volume-collected))
    
    (ok new-collection-id)
  )
)

;; Complete a route
(define-public (complete-route (route-id uint) (actual-cost uint))
  (let
    (
      (route-data (unwrap! (map-get? collection-routes { route-id: route-id }) err-not-found))
      (estimated-cost (get estimated-cost route-data))
      (cost-saved (if (> estimated-cost actual-cost) (- estimated-cost actual-cost) u0))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status route-data) route-active) err-invalid-status)
    
    ;; Update route
    (map-set collection-routes
      { route-id: route-id }
      (merge route-data { 
        actual-cost: actual-cost,
        status: route-completed,
        completed-at: (some stacks-block-height)
      })
    )
    
    ;; Update total cost saved
    (var-set total-cost-saved (+ (var-get total-cost-saved) cost-saved))
    
    (ok cost-saved)
  )
)

;; Process payment for municipality
(define-public (process-municipality-payment (municipality-id uint) (route-id uint) (amount uint))
  (let
    (
      (balance-data (unwrap! (map-get? municipality-balances { municipality-id: municipality-id }) err-not-found))
      (cost-share (unwrap! (map-get? cost-sharing { route-id: route-id, municipality-id: municipality-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    ;; Update cost sharing
    (map-set cost-sharing
      { route-id: route-id, municipality-id: municipality-id }
      (merge cost-share { 
        amount-owed: (+ (get amount-owed cost-share) amount),
        amount-paid: (+ (get amount-paid cost-share) amount)
      })
    )
    
    ;; Update municipality balance
    (map-set municipality-balances
      { municipality-id: municipality-id }
      (merge balance-data { 
        total-paid: (+ (get total-paid balance-data) amount)
      })
    )
    
    (ok true)
  )
)

;; Update waste location status
(define-public (update-location-status (location-id uint) (new-status uint))
  (let
    (
      (location-data (unwrap! (map-get? waste-locations { location-id: location-id }) err-not-found))
      (municipality-mapping (unwrap! (map-get? municipality-wallet-to-id { wallet: tx-sender }) err-unauthorized))
      (municipality-id (get municipality-id municipality-mapping))
    )
    ;; Verify caller is from the same municipality
    (asserts! (is-eq municipality-id (get municipality-id location-data)) err-unauthorized)
    
    (map-set waste-locations
      { location-id: location-id }
      (merge location-data { status: new-status })
    )
    
    (ok true)
  )
)

;; Read-Only Functions

;; Get municipality information
(define-read-only (get-municipality (municipality-id uint))
  (ok (map-get? municipalities { municipality-id: municipality-id }))
)

;; Get municipality by wallet
(define-read-only (get-municipality-by-wallet (wallet principal))
  (match (map-get? municipality-wallet-to-id { wallet: wallet })
    mapping (ok (map-get? municipalities { municipality-id: (get municipality-id mapping) }))
    (ok none)
  )
)

;; Get waste location details
(define-read-only (get-waste-location (location-id uint))
  (ok (map-get? waste-locations { location-id: location-id }))
)

;; Get collection route details
(define-read-only (get-collection-route (route-id uint))
  (ok (map-get? collection-routes { route-id: route-id }))
)

;; Get disposal facility details
(define-read-only (get-disposal-facility (facility-id uint))
  (ok (map-get? disposal-facilities { facility-id: facility-id }))
)

;; Get collection record
(define-read-only (get-collection (collection-id uint))
  (ok (map-get? collections { collection-id: collection-id }))
)

;; Get municipality balance
(define-read-only (get-municipality-balance (municipality-id uint))
  (ok (map-get? municipality-balances { municipality-id: municipality-id }))
)

;; Get cost sharing details
(define-read-only (get-cost-sharing (route-id uint) (municipality-id uint))
  (ok (map-get? cost-sharing { route-id: route-id, municipality-id: municipality-id }))
)

;; Get municipality metrics
(define-read-only (get-municipality-metrics (municipality-id uint))
  (ok (map-get? municipality-metrics { municipality-id: municipality-id }))
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-waste-collected: (var-get total-waste-collected),
    total-cost-saved: (var-get total-cost-saved),
    total-municipalities: (var-get municipality-id-nonce),
    total-routes: (var-get route-id-nonce)
  })
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok contract-owner)
)

