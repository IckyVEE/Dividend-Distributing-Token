# DividendEngine

An on-chain dividend distribution protocol that enables flexible pool-based earnings distribution with customizable payout cycles and dividend rates.

## Overview

DividendEngine is a smart contract protocol designed to manage dividend pools and automated distribution to stakeholders. Pool owners can create dividend pools with custom payout cycles and rates, enroll recipients, and trigger distribution rounds. The protocol supports multiple pools with independent holder positions and payout ledgers.

## Features

- **Dividend Pool Creation**: Pool owners can create pools with custom dividend rates and payout cycles
- **Holder Position Tracking**: Track stakeholder shares in pools using basis points (bps)
- **Payout Ledger Management**: Maintain payout history and next eligibility blocks for each recipient
- **Automatic Payout Timing**: Enforce payout cycles in days converted to blocks (144 blocks per day)
- **Pool Parameter Updates**: Dynamically edit pool titles, summaries, rates, and status
- **Ownership Transfer**: Transfer pool administration to successor principals
- **Distribution Triggering**: Pool owners can initiate dividend distribution rounds

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| `u1` | `ERR-OWNER-ONLY` | Only pool owner can execute this action |
| `u2` | `ERR-POOL-EXISTS` | Pool already exists |
| `u3` | `ERR-POOL-MISSING` | Pool not found |
| `u4` | `ERR-PARAM-INVALID` | Invalid parameter provided |
| `u5` | `ERR-POOL-CLOSED` | Pool is closed and not accepting enrollments |
| `u6` | `ERR-PAYOUT-FAILED` | STX transfer for payout failed |
| `u7` | `ERR-POSITION-OVERFLOW` | Position shares exceed maximum (10000 bps) |
| `u8` | `ERR-RATE-ZERO` | Dividend rate must be greater than zero |
| `u9` | `ERR-CYCLE-ZERO` | Payout cycle must be greater than zero |
| `u10` | `ERR-POOL-ID-BAD` | Invalid pool ID |
| `u11` | `ERR-HOLDER-NULL` | Recipient cannot be null principal |

## Data Structures

### Dividend Pool
```clarity
{
  pool-owner: principal,
  pool-title: string-utf8 (max 100 chars),
  pool-summary: string-utf8 (max 500 chars),
  earnings-fingerprint: buff (32 bytes),
  registered-at: uint (block height),
  dividend-rate: uint,
  payout-cycle-days: uint,
  pool-open: bool
}
```

### Holder Position
```clarity
{
  position-bps: uint (basis points, max 10000)
}
```

### Payout Ledger Record
```clarity
{
  next-payout-block: uint,
  payout-tier: string-utf8 (max 20 chars),
  last-payout-amount: uint
}
```

## Public Functions

### Pool Management

#### `open-dividend-pool`
Create a new dividend pool.
```clarity
(open-dividend-pool 
  (pool-title (string-utf8 100))
  (pool-summary (string-utf8 500))
  (earnings-fingerprint (buff 32))
  (dividend-rate uint)
  (payout-cycle-days uint))
```
- Returns pool ID on success
- Dividend rate must be greater than zero
- Payout cycle must be greater than zero
- Creator is automatically given 10000 bps position
- Returns error `ERR-RATE-ZERO` if rate is zero
- Returns error `ERR-CYCLE-ZERO` if cycle is zero

#### `enroll-recipient`
Enroll a recipient to receive dividend payouts.
```clarity
(enroll-recipient 
  (pool-id uint) 
  (payout-tier (string-utf8 20)))
```
- Adds recipient to payout ledger
- Sets next payout block based on cycle
- Initializes last payout amount to dividend rate
- Transfers initial dividend amount to pool owner
- Pool must be open
- Returns error `ERR-POOL-CLOSED` if pool is closed
- Returns error `ERR-POOL-ID-BAD` if pool ID invalid
- Returns error `ERR-PAYOUT-FAILED` if transfer fails

#### `trigger-distribution`
Initiate a dividend distribution round.
```clarity
(trigger-distribution 
  (pool-id uint) 
  (round-amount uint))
```
- Only callable by pool owner
- Processes dividend distribution for specified amount
- Pool must exist and be valid
- Returns error `ERR-OWNER-ONLY` if caller is not owner
- Returns error `ERR-POOL-ID-BAD` if pool ID invalid

#### `edit-pool-params`
Update pool parameters.
```clarity
(edit-pool-params
  (pool-id uint)
  (pool-title (string-utf8 100))
  (pool-summary (string-utf8 500))
  (dividend-rate uint)
  (payout-cycle-days uint)
  (pool-open bool))
```
- Only callable by pool owner
- Updates title, summary, rate, cycle, and status
- Dividend rate must be greater than zero
- Payout cycle must be greater than zero
- Returns error `ERR-OWNER-ONLY` if caller is not owner
- Returns error `ERR-RATE-ZERO` if rate is zero
- Returns error `ERR-CYCLE-ZERO` if cycle is zero

#### `transfer-pool-ownership`
Transfer pool administration rights.
```clarity
(transfer-pool-ownership 
  (pool-id uint) 
  (successor principal))
```
- Only callable by current pool owner
- Transfers ownership to new principal
- Successor cannot be null principal
- Returns error `ERR-OWNER-ONLY` if caller is not owner
- Returns error `ERR-HOLDER-NULL` if successor is null

## Read-Only Functions

- `fetch-pool (pool-id uint)` - Get pool details
- `fetch-payout-record (pool-id uint) (recipient principal)` - Get payout history
- `fetch-position (pool-id uint) (holder principal)` - Get holder share position
- `is-eligible-for-payout (pool-id uint) (recipient principal)` - Check if eligible for payout (true if next payout block is in future)
- `registered-pools` - Get total number of pools created
- `pool-id-valid (pool-id uint)` - Validate pool ID (between 1 and total pools)

## Configuration Constants

- **Block Conversion**: 144 blocks = 1 day (standard Bitcoin L2 timeline)
- **Maximum Share**: 10,000 basis points = 100% of pool
- **Payout Cycle**: Specified in days, converted to blocks using block conversion rate

## Usage Example

### Create and Manage a Dividend Pool
```clarity
;; 1. Create a new dividend pool
(open-dividend-pool 
  "Tech Startup Fund" 
  "Quarterly dividends for tech investors" 
  0x1234...abcd
  u1000000
  u90)  ;; 90-day payout cycle

;; 2. Enroll recipients for payouts
(enroll-recipient u1 "premium")
(enroll-recipient u1 "standard")

;; 3. Update pool parameters
(edit-pool-params 
  u1 
  "Tech Startup Fund V2" 
  "Updated description" 
  u1500000 
  u60 
  true)

;; 4. Trigger distribution round
(trigger-distribution u1 u50000000)

;; 5. Transfer ownership
(transfer-pool-ownership u1 'SP1234567890ABCDEF...)
```

## Security Considerations

- **Owner-Only Actions**: Critical functions restricted to pool owner
- **Validation**: All pool IDs and amounts validated before operations
- **State Isolation**: Each pool maintains independent holder positions and payout records
- **Parameter Constraints**: Dividend rates and cycles must be positive
- **Principal Validation**: Null principal check prevents invalid ownership transfers
