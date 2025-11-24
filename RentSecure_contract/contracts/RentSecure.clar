;; title: RentSecure
;; version: 1.0.0
;; summary: Rental deposit security and automated rent payment protocol
;; description: A protocol for securing rental deposits and managing automated,
;; recurring, on-chain rent payments using tokenized stablecoins.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_AGREEMENT_NOT_FOUND (err u101))
(define-constant ERR_AGREEMENT_EXISTS (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_AGREEMENT_NOT_ACTIVE (err u104))
(define-constant ERR_PAYMENT_NOT_DUE (err u105))
(define-constant ERR_INSUFFICIENT_BALANCE (err u106))
(define-constant ERR_DEPOSIT_NOT_RELEASED (err u107))
(define-constant ERR_AGREEMENT_ALREADY_TERMINATED (err u108))
(define-constant ERR_INVALID_PARAMETERS (err u109))
(define-constant ERR_DEPOSIT_ALREADY_CLAIMED (err u110))

;; Agreement status constants
(define-constant STATUS_PENDING u0)
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_TERMINATED u2)
(define-constant STATUS_COMPLETED u3)

;; data vars
(define-data-var agreement-nonce uint u0)
(define-data-var platform-fee-rate uint u100) ;; 1% = 100 basis points

;; data maps

;; Rental agreement structure
(define-map rental-agreements
    { agreement-id: uint }
    {
        landlord: principal,
        tenant: principal,
        monthly-rent: uint,
        deposit-amount: uint,
        deposit-held: uint,
        start-block: uint,
        end-block: uint,
        payment-interval: uint, ;; blocks between payments
        last-payment-block: uint,
        status: uint,
        payments-made: uint,
        total-payments-required: uint
    }
)

;; Track tenant balances (pre-funded for automated payments)
(define-map tenant-balances
    { tenant: principal }
    { balance: uint }
)

;; Track deposit claims after agreement termination
(define-map deposit-claims
    { agreement-id: uint }
    {
        landlord-share: uint,
        tenant-share: uint,
        claimed-by-landlord: bool,
        claimed-by-tenant: bool
    }
)

;; Track agreements by participant
(define-map landlord-agreements
    { landlord: principal, index: uint }
    { agreement-id: uint }
)

(define-map tenant-agreements
    { tenant: principal, index: uint }
    { agreement-id: uint }
)

(define-map landlord-agreement-count
    { landlord: principal }
    { count: uint }
)

(define-map tenant-agreement-count
    { tenant: principal }
    { count: uint }
)

;; public functions

;; Create a new rental agreement
(define-public (create-agreement
    (tenant principal)
    (monthly-rent uint)
    (deposit-amount uint)
    (duration-blocks uint)
    (payment-interval uint))
    (let
        (
            (agreement-id (var-get agreement-nonce))
            (landlord tx-sender)
            (start-block stacks-block-height)
            (end-block (+ stacks-block-height duration-blocks))
            (total-payments (/ duration-blocks payment-interval))
            (landlord-count (default-to { count: u0 } (map-get? landlord-agreement-count { landlord: landlord })))
        )
        ;; Validate parameters
        (asserts! (> monthly-rent u0) ERR_INVALID_PARAMETERS)
        (asserts! (> deposit-amount u0) ERR_INVALID_PARAMETERS)
        (asserts! (> duration-blocks u0) ERR_INVALID_PARAMETERS)
        (asserts! (> payment-interval u0) ERR_INVALID_PARAMETERS)
        (asserts! (not (is-eq landlord tenant)) ERR_INVALID_PARAMETERS)

        ;; Create the agreement
        (map-set rental-agreements
            { agreement-id: agreement-id }
            {
                landlord: landlord,
                tenant: tenant,
                monthly-rent: monthly-rent,
                deposit-amount: deposit-amount,
                deposit-held: u0,
                start-block: start-block,
                end-block: end-block,
                payment-interval: payment-interval,
                last-payment-block: start-block,
                status: STATUS_PENDING,
                payments-made: u0,
                total-payments-required: total-payments
            }
        )

        ;; Track agreement for landlord
        (map-set landlord-agreements
            { landlord: landlord, index: (get count landlord-count) }
            { agreement-id: agreement-id }
        )
        (map-set landlord-agreement-count
            { landlord: landlord }
            { count: (+ (get count landlord-count) u1) }
        )

        ;; Increment nonce
        (var-set agreement-nonce (+ agreement-id u1))

        (ok agreement-id)
    )
)

;; Tenant deposits security deposit and activates agreement
(define-public (deposit-security (agreement-id uint))
    (let
        (
            (agreement (unwrap! (map-get? rental-agreements { agreement-id: agreement-id }) ERR_AGREEMENT_NOT_FOUND))
            (tenant tx-sender)
            (deposit-amount (get deposit-amount agreement))
            (tenant-count (default-to { count: u0 } (map-get? tenant-agreement-count { tenant: tenant })))
        )
        ;; Verify caller is the tenant
        (asserts! (is-eq tenant (get tenant agreement)) ERR_NOT_AUTHORIZED)
        ;; Verify agreement is pending
        (asserts! (is-eq (get status agreement) STATUS_PENDING) ERR_AGREEMENT_NOT_ACTIVE)

        ;; Transfer deposit from tenant to contract
        (try! (stx-transfer? deposit-amount tenant (as-contract tx-sender)))

        ;; Update agreement with deposit and activate
        (map-set rental-agreements
            { agreement-id: agreement-id }
            (merge agreement {
                deposit-held: deposit-amount,
                status: STATUS_ACTIVE,
                last-payment-block: stacks-block-height
            })
        )

        ;; Track agreement for tenant
        (map-set tenant-agreements
            { tenant: tenant, index: (get count tenant-count) }
            { agreement-id: agreement-id }
        )
        (map-set tenant-agreement-count
            { tenant: tenant }
            { count: (+ (get count tenant-count) u1) }
        )

        (ok true)
    )
)

;; Tenant funds their balance for automated payments
(define-public (fund-balance (amount uint))
    (let
        (
            (tenant tx-sender)
            (current-balance (default-to { balance: u0 } (map-get? tenant-balances { tenant: tenant })))
        )
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)

        ;; Transfer STX to contract
        (try! (stx-transfer? amount tenant (as-contract tx-sender)))

        ;; Update balance
        (map-set tenant-balances
            { tenant: tenant }
            { balance: (+ (get balance current-balance) amount) }
        )

        (ok true)
    )
)

;; Withdraw excess balance
(define-public (withdraw-balance (amount uint))
    (let
        (
            (tenant tx-sender)
            (current-balance (default-to { balance: u0 } (map-get? tenant-balances { tenant: tenant })))
        )
        (asserts! (>= (get balance current-balance) amount) ERR_INSUFFICIENT_BALANCE)

        ;; Transfer STX back to tenant
        (try! (as-contract (stx-transfer? amount tx-sender tenant)))

        ;; Update balance
        (map-set tenant-balances
            { tenant: tenant }
            { balance: (- (get balance current-balance) amount) }
        )

        (ok true)
    )
)

;; Process rent payment (can be called by anyone to trigger automated payment)
(define-public (process-rent-payment (agreement-id uint))
    (let
        (
            (agreement (unwrap! (map-get? rental-agreements { agreement-id: agreement-id }) ERR_AGREEMENT_NOT_FOUND))
            (tenant (get tenant agreement))
            (landlord (get landlord agreement))
            (rent-amount (get monthly-rent agreement))
            (tenant-balance (default-to { balance: u0 } (map-get? tenant-balances { tenant: tenant })))
            (fee-amount (/ (* rent-amount (var-get platform-fee-rate)) u10000))
            (net-rent (- rent-amount fee-amount))
        )
        ;; Verify agreement is active
        (asserts! (is-eq (get status agreement) STATUS_ACTIVE) ERR_AGREEMENT_NOT_ACTIVE)

        ;; Verify payment is due (enough blocks have passed)
        (asserts! (>= stacks-block-height (+ (get last-payment-block agreement) (get payment-interval agreement))) ERR_PAYMENT_NOT_DUE)

        ;; Verify tenant has sufficient balance
        (asserts! (>= (get balance tenant-balance) rent-amount) ERR_INSUFFICIENT_BALANCE)

        ;; Deduct from tenant balance
        (map-set tenant-balances
            { tenant: tenant }
            { balance: (- (get balance tenant-balance) rent-amount) }
        )

        ;; Transfer rent to landlord (minus fee)
        (try! (as-contract (stx-transfer? net-rent tx-sender landlord)))

        ;; Update agreement
        (map-set rental-agreements
            { agreement-id: agreement-id }
            (merge agreement {
                last-payment-block: stacks-block-height,
                payments-made: (+ (get payments-made agreement) u1),
                status: (if (>= (+ (get payments-made agreement) u1) (get total-payments-required agreement))
                    STATUS_COMPLETED
                    STATUS_ACTIVE)
            })
        )

        (ok true)
    )
)

;; Terminate agreement (by landlord or tenant)
(define-public (terminate-agreement (agreement-id uint) (tenant-deposit-share uint))
    (let
        (
            (agreement (unwrap! (map-get? rental-agreements { agreement-id: agreement-id }) ERR_AGREEMENT_NOT_FOUND))
            (caller tx-sender)
            (deposit-held (get deposit-held agreement))
        )
        ;; Verify caller is landlord or tenant
        (asserts! (or (is-eq caller (get landlord agreement)) (is-eq caller (get tenant agreement))) ERR_NOT_AUTHORIZED)

        ;; Verify agreement is active
        (asserts! (is-eq (get status agreement) STATUS_ACTIVE) ERR_AGREEMENT_ALREADY_TERMINATED)

        ;; Verify deposit share is valid
        (asserts! (<= tenant-deposit-share deposit-held) ERR_INVALID_AMOUNT)

        ;; Set deposit claims
        (map-set deposit-claims
            { agreement-id: agreement-id }
            {
                landlord-share: (- deposit-held tenant-deposit-share),
                tenant-share: tenant-deposit-share,
                claimed-by-landlord: false,
                claimed-by-tenant: false
            }
        )

        ;; Update agreement status
        (map-set rental-agreements
            { agreement-id: agreement-id }
            (merge agreement { status: STATUS_TERMINATED })
        )

        (ok true)
    )
)

;; Claim deposit share after termination
(define-public (claim-deposit (agreement-id uint))
    (let
        (
            (agreement (unwrap! (map-get? rental-agreements { agreement-id: agreement-id }) ERR_AGREEMENT_NOT_FOUND))
            (claim (unwrap! (map-get? deposit-claims { agreement-id: agreement-id }) ERR_DEPOSIT_NOT_RELEASED))
            (caller tx-sender)
            (is-landlord (is-eq caller (get landlord agreement)))
            (is-tenant (is-eq caller (get tenant agreement)))
        )
        ;; Verify caller is landlord or tenant
        (asserts! (or is-landlord is-tenant) ERR_NOT_AUTHORIZED)

        ;; Process claim based on caller
        (if is-landlord
            (begin
                (asserts! (not (get claimed-by-landlord claim)) ERR_DEPOSIT_ALREADY_CLAIMED)
                (asserts! (> (get landlord-share claim) u0) ERR_INVALID_AMOUNT)
                (try! (as-contract (stx-transfer? (get landlord-share claim) tx-sender caller)))
                (map-set deposit-claims
                    { agreement-id: agreement-id }
                    (merge claim { claimed-by-landlord: true })
                )
                (ok (get landlord-share claim))
            )
            (begin
                (asserts! (not (get claimed-by-tenant claim)) ERR_DEPOSIT_ALREADY_CLAIMED)
                (asserts! (> (get tenant-share claim) u0) ERR_INVALID_AMOUNT)
                (try! (as-contract (stx-transfer? (get tenant-share claim) tx-sender caller)))
                (map-set deposit-claims
                    { agreement-id: agreement-id }
                    (merge claim { claimed-by-tenant: true })
                )
                (ok (get tenant-share claim))
            )
        )
    )
)

;; Complete agreement and return full deposit to tenant
(define-public (complete-agreement (agreement-id uint))
    (let
        (
            (agreement (unwrap! (map-get? rental-agreements { agreement-id: agreement-id }) ERR_AGREEMENT_NOT_FOUND))
            (deposit-held (get deposit-held agreement))
            (tenant (get tenant agreement))
        )
        ;; Verify agreement is completed (all payments made)
        (asserts! (is-eq (get status agreement) STATUS_COMPLETED) ERR_AGREEMENT_NOT_ACTIVE)
        ;; Verify there's deposit to return
        (asserts! (> deposit-held u0) ERR_INVALID_AMOUNT)

        ;; Return full deposit to tenant
        (try! (as-contract (stx-transfer? deposit-held tx-sender tenant)))

        ;; Update agreement
        (map-set rental-agreements
            { agreement-id: agreement-id }
            (merge agreement { deposit-held: u0 })
        )

        (ok deposit-held)
    )
)

;; Admin function to update platform fee
(define-public (set-platform-fee (new-fee-rate uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (<= new-fee-rate u1000) ERR_INVALID_PARAMETERS) ;; Max 10%
        (var-set platform-fee-rate new-fee-rate)
        (ok true)
    )
)

;; read only functions

;; Get agreement details
(define-read-only (get-agreement (agreement-id uint))
    (map-get? rental-agreements { agreement-id: agreement-id })
)

;; Get tenant balance
(define-read-only (get-tenant-balance (tenant principal))
    (default-to { balance: u0 } (map-get? tenant-balances { tenant: tenant }))
)

;; Get deposit claim status
(define-read-only (get-deposit-claim (agreement-id uint))
    (map-get? deposit-claims { agreement-id: agreement-id })
)

;; Check if payment is due
(define-read-only (is-payment-due (agreement-id uint))
    (let
        (
            (agreement (unwrap! (map-get? rental-agreements { agreement-id: agreement-id }) (err false)))
        )
        (ok (and
            (is-eq (get status agreement) STATUS_ACTIVE)
            (>= stacks-block-height (+ (get last-payment-block agreement) (get payment-interval agreement)))
        ))
    )
)

;; Get next payment block
(define-read-only (get-next-payment-block (agreement-id uint))
    (let
        (
            (agreement (unwrap! (map-get? rental-agreements { agreement-id: agreement-id }) (err u0)))
        )
        (ok (+ (get last-payment-block agreement) (get payment-interval agreement)))
    )
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
    (var-get platform-fee-rate)
)

;; Get total agreements count
(define-read-only (get-total-agreements)
    (var-get agreement-nonce)
)

;; Get landlord agreement count
(define-read-only (get-landlord-agreement-count (landlord principal))
    (default-to { count: u0 } (map-get? landlord-agreement-count { landlord: landlord }))
)

;; Get tenant agreement count
(define-read-only (get-tenant-agreement-count (tenant principal))
    (default-to { count: u0 } (map-get? tenant-agreement-count { tenant: tenant }))
)

;; private functions
;;
