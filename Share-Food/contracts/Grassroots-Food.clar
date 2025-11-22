;; Community Food Redistribution Protocol Smart Contract
;; A decentralized platform enabling direct coordination between surplus food donors
;; (restaurants, grocery stores, caterers) and community recipients (food banks, 
;; shelters, families). Features reputation-based access control, time-sensitive
;; inventory management, and verified provider authentication.

;; Primary contract administrator
(define-constant contract-admin tx-sender)

;; Operation error codes
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-LISTING-ID (err u101))
(define-constant ERR-LISTING-UNAVAILABLE (err u102))
(define-constant ERR-DUPLICATE-CLAIM (err u103))
(define-constant ERR-LISTING-EXPIRED (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-REPUTATION-TOO-LOW (err u106))
(define-constant ERR-CANNOT-CLAIM-OWN-LISTING (err u107))
(define-constant ERR-INVALID-EXPIRATION (err u108))
(define-constant ERR-DESCRIPTION-REQUIRED (err u109))
(define-constant ERR-LOCATION-REQUIRED (err u110))
(define-constant ERR-INVALID-DONOR (err u111))

;; Listing lifecycle states
(define-constant status-available u1)
(define-constant status-reserved u2)
(define-constant status-completed u3)
(define-constant status-expired u4)

;; Access control thresholds
(define-constant minimum-reputation-threshold u50)
(define-constant maximum-description-chars u500)

;; State counters
(define-data-var listing-counter uint u1)
(define-data-var successful-distributions uint u0)

;; Core data structure for food donation listings
(define-map donation-listings uint {
    donor: principal,
    item-description: (string-ascii 500),
    available-quantity: uint,
    expires-at-block: uint,
    pickup-location: (string-ascii 200),
    current-status: uint,
    listed-at-block: uint
})

;; Tracks reservation details for claimed listings
(define-map listing-reservations uint {
    beneficiary: principal,
    reserved-at-block: uint,
    completed-at-block: (optional uint)
})

;; Community reputation and activity tracking
(define-map participant-profiles principal {
    reputation-points: uint,
    listings-created: uint,
    listings-claimed: uint,
    successful-pickups: uint
})

;; Donor verification registry
(define-map authorized-donors principal bool)

;; Validates non-empty text content
(define-private (has-valid-description (text (string-ascii 500)))
    (> (len text) u0))

;; Validates location data presence
(define-private (has-valid-location (location-text (string-ascii 200)))
    (> (len location-text) u0))

;; Checks for legitimate principal addresses
(define-private (is-legitimate-principal (account principal))
    (not (is-eq account 'SP000000000000000000002Q6VF78)))

;; Verifies listing existence in storage
(define-private (listing-record-exists (listing-id uint))
    (is-some (map-get? donation-listings listing-id)))

;; Retrieves current reputation score with default fallback
(define-private (fetch-reputation-points (account principal))
    (default-to u100 (get reputation-points (map-get? participant-profiles account))))

;; Applies reputation adjustment with boundary protection
(define-private (adjust-participant-reputation (account principal) (point-delta int))
    (let ((profile-data (default-to {reputation-points: u100, listings-created: u0, listings-claimed: u0, successful-pickups: u0}
                                  (map-get? participant-profiles account))))
        (map-set participant-profiles account 
            (merge profile-data {reputation-points: (if (>= point-delta 0)
                                        (+ (get reputation-points profile-data) (to-uint point-delta))
                                        (if (> (get reputation-points profile-data) (to-uint (- 0 point-delta)))
                                            (- (get reputation-points profile-data) (to-uint (- 0 point-delta)))
                                            u0))}))))

;; Creates new surplus food listing for distribution
(define-public (create-donation-listing (item-description (string-ascii 500)) 
                         (available-quantity uint) 
                         (blocks-until-expiry uint) 
                         (pickup-location (string-ascii 200)))
    (let ((new-listing-id (var-get listing-counter))
          (expiration-block (+ block-height blocks-until-expiry)))
        ;; Input validation checks
        (asserts! (has-valid-description item-description) ERR-DESCRIPTION-REQUIRED)
        (asserts! (> available-quantity u0) ERR-INVALID-AMOUNT)
        (asserts! (> blocks-until-expiry u0) ERR-INVALID-EXPIRATION)
        (asserts! (has-valid-location pickup-location) ERR-LOCATION-REQUIRED)
        
        ;; Record new donation listing
        (map-set donation-listings new-listing-id {
            donor: tx-sender,
            item-description: item-description,
            available-quantity: available-quantity,
            expires-at-block: expiration-block,
            pickup-location: pickup-location,
            current-status: status-available,
            listed-at-block: block-height
        })
        
        ;; Update donor profile metrics
        (let ((profile-data (default-to {reputation-points: u100, listings-created: u0, listings-claimed: u0, successful-pickups: u0}
                                      (map-get? participant-profiles tx-sender))))
            (map-set participant-profiles tx-sender 
                (merge profile-data {listings-created: (+ (get listings-created profile-data) u1)})))
        
        ;; Advance listing counter
        (var-set listing-counter (+ new-listing-id u1))
        
        ;; Return generated listing identifier
        (ok new-listing-id)))

;; Reserves available listing for pickup by beneficiary
(define-public (reserve-donation (listing-id uint))
    (let ((listing-data (unwrap! (map-get? donation-listings listing-id) ERR-INVALID-LISTING-ID)))
        ;; Eligibility and availability checks
        (asserts! (is-eq (get current-status listing-data) status-available) ERR-LISTING-UNAVAILABLE)
        (asserts! (<= block-height (get expires-at-block listing-data)) ERR-LISTING-EXPIRED)
        (asserts! (not (is-eq tx-sender (get donor listing-data))) ERR-CANNOT-CLAIM-OWN-LISTING)
        (asserts! (>= (fetch-reputation-points tx-sender) minimum-reputation-threshold) ERR-REPUTATION-TOO-LOW)
        (asserts! (is-none (map-get? listing-reservations listing-id)) ERR-DUPLICATE-CLAIM)
        
        ;; Mark listing as reserved
        (map-set donation-listings listing-id (merge listing-data {current-status: status-reserved}))
        
        ;; Log reservation details
        (map-set listing-reservations listing-id {
            beneficiary: tx-sender,
            reserved-at-block: block-height,
            completed-at-block: none
        })
        
        ;; Update beneficiary activity metrics
        (let ((profile-data (default-to {reputation-points: u100, listings-created: u0, listings-claimed: u0, successful-pickups: u0}
                                      (map-get? participant-profiles tx-sender))))
            (map-set participant-profiles tx-sender 
                (merge profile-data {listings-claimed: (+ (get listings-claimed profile-data) u1)})))
        
        (ok true)))

;; Finalizes successful food transfer (donor verification)
(define-public (finalize-distribution (listing-id uint))
    (let ((listing-data (unwrap! (map-get? donation-listings listing-id) ERR-INVALID-LISTING-ID))
          (reservation-data (unwrap! (map-get? listing-reservations listing-id) ERR-LISTING-UNAVAILABLE)))
        ;; Authorization validation
        (asserts! (is-eq tx-sender (get donor listing-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-eq (get current-status listing-data) status-reserved) ERR-LISTING-UNAVAILABLE)
        
        ;; Mark distribution complete
        (map-set donation-listings listing-id (merge listing-data {current-status: status-completed}))
        
        ;; Record completion timestamp
        (map-set listing-reservations listing-id (merge reservation-data {completed-at-block: (some block-height)}))
        
        ;; Increment success counter
        (var-set successful-distributions (+ (var-get successful-distributions) u1))
        
        ;; Reward both participants with reputation boost
        (adjust-participant-reputation (get donor listing-data) 10)
        (adjust-participant-reputation (get beneficiary reservation-data) 5)
        
        ;; Update completion statistics for both parties
        (let ((donor-profile (default-to {reputation-points: u100, listings-created: u0, listings-claimed: u0, successful-pickups: u0}
                                       (map-get? participant-profiles (get donor listing-data))))
              (beneficiary-profile (default-to {reputation-points: u100, listings-created: u0, listings-claimed: u0, successful-pickups: u0}
                                        (map-get? participant-profiles (get beneficiary reservation-data)))))
            (map-set participant-profiles (get donor listing-data)
                (merge donor-profile {successful-pickups: (+ (get successful-pickups donor-profile) u1)}))
            (map-set participant-profiles (get beneficiary reservation-data)
                (merge beneficiary-profile {successful-pickups: (+ (get successful-pickups beneficiary-profile) u1)})))
        
        (ok true)))

;; Processes expired unclaimed listings
(define-public (process-expiration (listing-id uint))
    (let ((listing-data (unwrap! (map-get? donation-listings listing-id) ERR-INVALID-LISTING-ID)))
        ;; Verify expiration conditions
        (asserts! (> block-height (get expires-at-block listing-data)) ERR-LISTING-UNAVAILABLE)
        (asserts! (is-eq (get current-status listing-data) status-available) ERR-LISTING-UNAVAILABLE)
        
        ;; Update to expired state
        (map-set donation-listings listing-id (merge listing-data {current-status: status-expired}))
        
        ;; Apply minor reputation penalty for waste
        (adjust-participant-reputation (get donor listing-data) -2)
        
        (ok true)))

;; Grants verified donor status (admin only)
(define-public (authorize-donor (donor-account principal))
    (begin
        ;; Permission and input validation
        (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-legitimate-principal donor-account) ERR-INVALID-DONOR)
        (asserts! (not (is-eq donor-account contract-admin)) ERR-INVALID-DONOR)
        
        ;; Register as authorized donor
        (map-set authorized-donors donor-account true)
        (ok true)))

;; Revokes donor authorization (admin only)
(define-public (revoke-donor-authorization (donor-account principal))
    (begin
        ;; Permission and input validation
        (asserts! (is-eq tx-sender contract-admin) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-legitimate-principal donor-account) ERR-INVALID-DONOR)
        
        ;; Remove authorization status
        (map-delete authorized-donors donor-account)
        (ok true)))

;; Retrieves complete listing information
(define-read-only (fetch-listing-details (listing-id uint))
    (map-get? donation-listings listing-id))

;; Retrieves reservation record for listing
(define-read-only (fetch-reservation-details (listing-id uint))
    (map-get? listing-reservations listing-id))

;; Retrieves participant profile and statistics
(define-read-only (fetch-participant-profile (account principal))
    (default-to {reputation-points: u100, listings-created: u0, listings-claimed: u0, successful-pickups: u0}
                (map-get? participant-profiles account)))

;; Checks donor verification status
(define-read-only (check-donor-authorization (donor-account principal))
    (default-to false (map-get? authorized-donors donor-account)))

;; Returns total successful distribution count
(define-read-only (fetch-distribution-count)
    (var-get successful-distributions))

;; Returns next available listing identifier
(define-read-only (fetch-next-listing-id)
    (var-get listing-counter))

;; Returns contract administrator address
(define-read-only (fetch-contract-admin)
    contract-admin)

;; Checks if listing is claimable
(define-read-only (check-listing-availability (listing-id uint))
    (match (map-get? donation-listings listing-id)
        listing-data (and (is-eq (get current-status listing-data) status-available)
                         (<= block-height (get expires-at-block listing-data)))
        false))

;; Returns current listing status code
(define-read-only (fetch-listing-status (listing-id uint))
    (match (map-get? donation-listings listing-id)
        listing-data (some (get current-status listing-data))
        none))