# RentSecure

A decentralized protocol for securing rental deposits and managing automated, recurring, on-chain rent payments on the Stacks blockchain.

## Overview

RentSecure is a Clarity smart contract that enables trustless rental agreements between landlords and tenants. The protocol handles security deposits, automated rent payments, and fair deposit distribution upon agreement termination - all on-chain without intermediaries.

## Features

### Core Functionality

- **Rental Agreement Management**: Create, activate, and terminate rental agreements with customizable terms
- **Security Deposit Escrow**: Trustless holding of security deposits in the smart contract
- **Automated Rent Payments**: Pre-funded tenant balances enable automated payment processing
- **Fair Deposit Resolution**: Transparent deposit splitting upon agreement termination
- **Multi-Agreement Support**: Both landlords and tenants can manage multiple concurrent agreements

### Payment System

- Block-based payment intervals for precise scheduling
- Platform fee collection (configurable, max 10%)
- Pre-funded balance system for tenants
- Anyone can trigger payment processing when due

### Agreement Lifecycle

1. **Pending**: Landlord creates agreement with terms
2. **Active**: Tenant deposits security and agreement begins
3. **Completed**: All payments made, deposit returned to tenant
4. **Terminated**: Early termination with negotiated deposit split

## Technical Specifications

| Specification | Details |
|--------------|---------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| License | See LICENSE file |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR_NOT_AUTHORIZED | Caller not authorized for this action |
| u101 | ERR_AGREEMENT_NOT_FOUND | Agreement ID does not exist |
| u102 | ERR_AGREEMENT_EXISTS | Agreement already exists |
| u103 | ERR_INVALID_AMOUNT | Invalid amount specified |
| u104 | ERR_AGREEMENT_NOT_ACTIVE | Agreement is not in active status |
| u105 | ERR_PAYMENT_NOT_DUE | Payment interval not yet reached |
| u106 | ERR_INSUFFICIENT_BALANCE | Tenant balance too low for payment |
| u107 | ERR_DEPOSIT_NOT_RELEASED | Deposit claims not yet available |
| u108 | ERR_AGREEMENT_ALREADY_TERMINATED | Agreement already terminated |
| u109 | ERR_INVALID_PARAMETERS | Invalid function parameters |
| u110 | ERR_DEPOSIT_ALREADY_CLAIMED | Deposit already claimed by party |

### Agreement Status Codes

| Status | Value | Description |
|--------|-------|-------------|
| STATUS_PENDING | u0 | Agreement created, awaiting tenant deposit |
| STATUS_ACTIVE | u1 | Agreement active, payments can be processed |
| STATUS_TERMINATED | u2 | Agreement terminated early |
| STATUS_COMPLETED | u3 | All payments completed successfully |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli)

### Setup

1. Clone the repository:
   ```bash
   git clone https://github.com/your-org/RentSecure.git
   cd RentSecure
   ```

2. Install dependencies:
   ```bash
   cd RentSecure_contract
   npm install
   ```

3. Run tests:
   ```bash
   clarinet test
   ```

4. Check contract syntax:
   ```bash
   clarinet check
   ```

## Usage Examples

### Creating a Rental Agreement (Landlord)

```clarity
;; Create a 6-month agreement with 1000 STX monthly rent
;; 2000 STX deposit, payments every 4320 blocks (~30 days)
(contract-call? .RentSecure create-agreement
    'ST2TENANT...
    u1000000000    ;; monthly-rent: 1000 STX (in microSTX)
    u2000000000    ;; deposit-amount: 2000 STX
    u25920         ;; duration-blocks: ~6 months
    u4320          ;; payment-interval: ~30 days
)
```

### Activating Agreement (Tenant)

```clarity
;; Tenant deposits security to activate agreement
(contract-call? .RentSecure deposit-security u0)
```

### Funding Tenant Balance

```clarity
;; Pre-fund balance for automated payments
(contract-call? .RentSecure fund-balance u6000000000)  ;; 6000 STX for 6 months
```

### Processing Rent Payment

```clarity
;; Anyone can call this when payment is due
(contract-call? .RentSecure process-rent-payment u0)
```

### Terminating Agreement

```clarity
;; Terminate with deposit split (tenant receives 1500 STX)
(contract-call? .RentSecure terminate-agreement u0 u1500000000)
```

### Claiming Deposit

```clarity
;; Claim your share after termination
(contract-call? .RentSecure claim-deposit u0)
```

### Checking Payment Status

```clarity
;; Check if payment is due
(contract-call? .RentSecure is-payment-due u0)

;; Get next payment block
(contract-call? .RentSecure get-next-payment-block u0)
```

## Contract Functions Documentation

### Public Functions

#### create-agreement

Creates a new rental agreement.

```clarity
(define-public (create-agreement
    (tenant principal)
    (monthly-rent uint)
    (deposit-amount uint)
    (duration-blocks uint)
    (payment-interval uint))
)
```

**Parameters:**
- `tenant`: Principal address of the tenant
- `monthly-rent`: Rent amount per payment period (in microSTX)
- `deposit-amount`: Security deposit amount (in microSTX)
- `duration-blocks`: Total agreement duration in blocks
- `payment-interval`: Blocks between payments

**Returns:** `(ok uint)` - Agreement ID

---

#### deposit-security

Tenant deposits security to activate the agreement.

```clarity
(define-public (deposit-security (agreement-id uint)))
```

**Parameters:**
- `agreement-id`: ID of the agreement to activate

**Returns:** `(ok true)` on success

---

#### fund-balance

Tenant funds their balance for automated payments.

```clarity
(define-public (fund-balance (amount uint)))
```

**Parameters:**
- `amount`: Amount to deposit (in microSTX)

**Returns:** `(ok true)` on success

---

#### withdraw-balance

Withdraw excess balance from tenant account.

```clarity
(define-public (withdraw-balance (amount uint)))
```

**Parameters:**
- `amount`: Amount to withdraw (in microSTX)

**Returns:** `(ok true)` on success

---

#### process-rent-payment

Process a rent payment when due. Can be called by anyone.

```clarity
(define-public (process-rent-payment (agreement-id uint)))
```

**Parameters:**
- `agreement-id`: ID of the agreement

**Returns:** `(ok true)` on success

---

#### terminate-agreement

Terminate an active agreement and set deposit distribution.

```clarity
(define-public (terminate-agreement (agreement-id uint) (tenant-deposit-share uint)))
```

**Parameters:**
- `agreement-id`: ID of the agreement
- `tenant-deposit-share`: Amount of deposit to return to tenant

**Returns:** `(ok true)` on success

---

#### claim-deposit

Claim deposit share after agreement termination.

```clarity
(define-public (claim-deposit (agreement-id uint)))
```

**Parameters:**
- `agreement-id`: ID of the terminated agreement

**Returns:** `(ok uint)` - Amount claimed

---

#### complete-agreement

Complete a finished agreement and return full deposit.

```clarity
(define-public (complete-agreement (agreement-id uint)))
```

**Parameters:**
- `agreement-id`: ID of the completed agreement

**Returns:** `(ok uint)` - Deposit amount returned

---

#### set-platform-fee

Admin function to update platform fee rate.

```clarity
(define-public (set-platform-fee (new-fee-rate uint)))
```

**Parameters:**
- `new-fee-rate`: New fee in basis points (max 1000 = 10%)

**Returns:** `(ok true)` on success

### Read-Only Functions

#### get-agreement

```clarity
(define-read-only (get-agreement (agreement-id uint)))
```

Returns full agreement details or `none`.

---

#### get-tenant-balance

```clarity
(define-read-only (get-tenant-balance (tenant principal)))
```

Returns tenant's pre-funded balance.

---

#### get-deposit-claim

```clarity
(define-read-only (get-deposit-claim (agreement-id uint)))
```

Returns deposit claim status and amounts.

---

#### is-payment-due

```clarity
(define-read-only (is-payment-due (agreement-id uint)))
```

Returns whether payment is currently due.

---

#### get-next-payment-block

```clarity
(define-read-only (get-next-payment-block (agreement-id uint)))
```

Returns the block height of next payment.

---

#### get-platform-fee-rate

```clarity
(define-read-only (get-platform-fee-rate))
```

Returns current platform fee rate in basis points.

---

#### get-total-agreements

```clarity
(define-read-only (get-total-agreements))
```

Returns total number of agreements created.

---

#### get-landlord-agreement-count

```clarity
(define-read-only (get-landlord-agreement-count (landlord principal)))
```

Returns number of agreements for a landlord.

---

#### get-tenant-agreement-count

```clarity
(define-read-only (get-tenant-agreement-count (tenant principal)))
```

Returns number of agreements for a tenant.

## Deployment Guide

### Local Development (Devnet)

1. Start Clarinet console:
   ```bash
   cd RentSecure_contract
   clarinet console
   ```

2. Deploy and test functions interactively.

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
   ```bash
   clarinet deployments apply -p deployments/testnet.yaml
   ```

3. Or deploy using Stacks CLI:
   ```bash
   stx deploy_contract contracts/RentSecure.clar RentSecure \
       --testnet \
       --privateKey <YOUR_PRIVATE_KEY>
   ```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Ensure sufficient STX for deployment fees

3. Deploy using Clarinet:
   ```bash
   clarinet deployments apply -p deployments/mainnet.yaml
   ```

4. Or deploy using Stacks CLI:
   ```bash
   stx deploy_contract contracts/RentSecure.clar RentSecure \
       --mainnet \
       --privateKey <YOUR_PRIVATE_KEY>
   ```

### Post-Deployment

1. Verify contract on explorer
2. Test with small amounts first
3. Monitor initial transactions

## Security Considerations

### Access Control

- Only landlords can create agreements
- Only tenants can deposit security and fund balances
- Only landlords/tenants can terminate their agreements
- Only contract owner can modify platform fees
- Anyone can trigger payment processing (permissionless)

### Fund Safety

- All funds held in contract escrow
- Security deposits locked until agreement completion/termination
- Tenant balances only accessible by deposit owner
- Platform fees capped at 10% maximum

### Important Notes

1. **Block Time Estimation**: Stacks blocks average ~10 minutes. Calculate payment intervals accordingly:
   - ~30 days = 4,320 blocks
   - ~1 year = 52,560 blocks

2. **Payment Processing**: Payments are not automatic - they must be triggered by calling `process-rent-payment`. Consider setting up automated callers.

3. **Deposit Termination**: When terminating, both parties must agree on deposit split. The caller sets the tenant's share.

4. **Balance Management**: Tenants should maintain sufficient balance for upcoming payments to avoid payment failures.

5. **No Refunds on Overpayment**: If tenant overfunds their balance, they must explicitly withdraw excess.

### Audit Status

This contract should undergo professional security audit before mainnet deployment with significant funds.

### Known Limitations

- No built-in dispute resolution mechanism
- Deposit split requires caller to set tenant share (trust required)
- No partial payment support
- No payment catch-up mechanism for missed payments

## Testing

Run the test suite:

```bash
cd RentSecure_contract
npm test
```

Or with Clarinet:

```bash
clarinet test
```

Test files are located in `tests/RentSecure.test.ts`.

## Project Structure

```
RentSecure/
├── README.md
├── RentSecure_contract/
│   ├── Clarinet.toml
│   ├── contracts/
│   │   └── RentSecure.clar
│   ├── tests/
│   │   └── RentSecure.test.ts
│   ├── settings/
│   │   ├── Devnet.toml
│   │   ├── Testnet.toml
│   │   └── Mainnet.toml
│   ├── package.json
│   ├── tsconfig.json
│   └── vitest.config.js
└── .gitignore
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make changes and add tests
4. Ensure all tests pass
5. Submit a pull request

## License

See LICENSE file for details.

## Support

For questions and support:
- Open an issue on GitHub
- Review Stacks documentation at https://docs.stacks.co
- Join the Stacks Discord community
