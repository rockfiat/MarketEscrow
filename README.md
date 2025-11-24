# MarketEscrow

A generalized on-chain escrow protocol for e-commerce transactions on the Stacks blockchain, holding tokenized STX funds until both buyer and seller confirm delivery and satisfaction.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

MarketEscrow is a Clarity smart contract designed to facilitate secure peer-to-peer e-commerce transactions on the Stacks blockchain. The protocol acts as a neutral third party, holding buyer funds in escrow until the transaction is completed to both parties' satisfaction. This eliminates counterparty risk and provides a trustless mechanism for online commerce.

## Features

### Core Functionality
- **Escrow Creation**: Buyers can create escrow agreements with sellers, specifying the transaction amount and description
- **Secure Fund Holding**: STX tokens are held by the smart contract until release conditions are met
- **Two-Party Confirmation**: Requires seller delivery confirmation and buyer satisfaction confirmation
- **Automatic Fund Release**: Funds are automatically released to the seller upon buyer confirmation

### Dispute Resolution
- **Dispute Mechanism**: Either party can raise a dispute with a detailed reason
- **Admin Resolution**: Contract owner can resolve disputes and allocate funds fairly
- **Resolution Notes**: All dispute resolutions are recorded on-chain with explanatory notes

### Platform Features
- **Platform Fee**: Configurable fee system (default 0.25%) for platform sustainability
- **User Tracking**: Track all escrows associated with a specific user
- **State Management**: Clear state transitions throughout the escrow lifecycle

### Safety Features
- **Cancellation Support**: Escrows can be cancelled before completion with automatic refunds
- **State Validation**: All actions are validated against current escrow state
- **Authorization Checks**: Only authorized parties can perform specific actions

## Technical Specifications

| Specification | Details |
|---------------|---------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Token | STX |
| Max User Escrows | 50 per user |
| Default Platform Fee | 0.25% (25 basis points) |
| Max Platform Fee | 10% (1000 basis points) |
| Description Limit | 256 UTF-8 characters |
| Dispute Reason Limit | 512 UTF-8 characters |

### Escrow States

| State | Value | Description |
|-------|-------|-------------|
| CREATED | 1 | Escrow created, awaiting funding |
| FUNDED | 2 | Buyer has deposited funds |
| DELIVERED | 3 | Seller has confirmed delivery |
| COMPLETED | 4 | Buyer confirmed satisfaction, funds released |
| CANCELLED | 5 | Escrow cancelled, funds refunded |
| DISPUTED | 6 | Dispute raised, awaiting resolution |
| RESOLVED | 7 | Dispute resolved by admin |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller not authorized for this action |
| u101 | ERR-ESCROW-NOT-FOUND | Escrow ID does not exist |
| u102 | ERR-ESCROW-ALREADY-EXISTS | Escrow already exists |
| u103 | ERR-INVALID-AMOUNT | Invalid amount specified |
| u104 | ERR-INVALID-STATE | Action not allowed in current state |
| u105 | ERR-ALREADY-CONFIRMED | Party has already confirmed |
| u106 | ERR-TRANSFER-FAILED | STX transfer failed |
| u107 | ERR-CANNOT-CANCEL | Escrow cannot be cancelled |
| u108 | ERR-DISPUTE-ACTIVE | Dispute is already active |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Node.js](https://nodejs.org/) (v14 or higher)
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd MarketEscrow
```

2. Install dependencies:
```bash
cd MarketEscrow_contract
npm install
```

3. Verify installation:
```bash
clarinet check
```

### Running Tests

```bash
clarinet test
```

Or using npm:
```bash
npm test
```

## Usage

### Basic Workflow

1. **Create Escrow**: Buyer creates an escrow specifying the seller and amount
2. **Fund Escrow**: Buyer deposits STX into the escrow
3. **Confirm Delivery**: Seller confirms they have delivered the goods/services
4. **Confirm Satisfaction**: Buyer confirms they are satisfied with the delivery
5. **Automatic Release**: Funds are automatically released to the seller (minus platform fee)

### Usage Examples

#### Creating an Escrow

```clarity
;; Buyer creates escrow for 1000 STX with seller
(contract-call? .MarketEscrow create-escrow
    'ST2SELLER...  ;; Seller principal
    u1000000000    ;; Amount in microSTX (1000 STX)
    u"Purchase of digital artwork #123"
)
;; Returns: (ok u0) - escrow ID
```

#### Funding an Escrow

```clarity
;; Buyer funds the escrow (must be called by buyer)
(contract-call? .MarketEscrow fund-escrow u0)
;; Returns: (ok true)
```

#### Seller Confirms Delivery

```clarity
;; Seller confirms they have shipped/delivered
(contract-call? .MarketEscrow confirm-delivery u0)
;; Returns: (ok true)
```

#### Buyer Confirms Satisfaction

```clarity
;; Buyer confirms receipt and satisfaction
(contract-call? .MarketEscrow confirm-satisfaction u0)
;; Returns: (ok true)
;; Funds are released to seller automatically
```

#### Cancelling an Escrow

```clarity
;; Cancel before funding (either party)
(contract-call? .MarketEscrow cancel-escrow u0)

;; Cancel after funding (only buyer, triggers refund)
(contract-call? .MarketEscrow cancel-escrow u0)
;; Returns: (ok true)
```

#### Raising a Dispute

```clarity
;; Either party can raise a dispute
(contract-call? .MarketEscrow raise-dispute
    u0
    u"Item received was damaged and not as described"
)
;; Returns: (ok true)
```

#### Resolving a Dispute (Admin Only)

```clarity
;; Contract owner resolves dispute
(contract-call? .MarketEscrow resolve-dispute
    u0
    false  ;; false = refund to buyer, true = release to seller
    u"Buyer provided sufficient evidence of damage"
)
;; Returns: (ok true)
```

#### Reading Escrow Data

```clarity
;; Get escrow details
(contract-call? .MarketEscrow get-escrow u0)

;; Get user's escrows
(contract-call? .MarketEscrow get-user-escrows 'ST2USER...)

;; Get platform fee rate
(contract-call? .MarketEscrow get-platform-fee-rate)

;; Calculate fee for amount
(contract-call? .MarketEscrow get-fee-amount u1000000000)
```

## Contract Functions

### Public Functions

#### create-escrow
```clarity
(define-public (create-escrow (seller principal) (amount uint) (description (string-utf8 256)))
```
Creates a new escrow agreement between the caller (buyer) and specified seller.

**Parameters:**
- `seller`: Principal address of the seller
- `amount`: Amount in microSTX to be held in escrow
- `description`: Description of the transaction (max 256 UTF-8 characters)

**Returns:** `(ok uint)` - The escrow ID

---

#### fund-escrow
```clarity
(define-public (fund-escrow (escrow-id uint))
```
Deposits the escrow amount from the buyer's account into the contract.

**Parameters:**
- `escrow-id`: The ID of the escrow to fund

**Authorization:** Buyer only

---

#### confirm-delivery
```clarity
(define-public (confirm-delivery (escrow-id uint))
```
Seller confirms that goods/services have been delivered.

**Parameters:**
- `escrow-id`: The ID of the escrow

**Authorization:** Seller only

---

#### confirm-satisfaction
```clarity
(define-public (confirm-satisfaction (escrow-id uint))
```
Buyer confirms satisfaction with the delivery, triggering fund release to seller.

**Parameters:**
- `escrow-id`: The ID of the escrow

**Authorization:** Buyer only

---

#### cancel-escrow
```clarity
(define-public (cancel-escrow (escrow-id uint))
```
Cancels the escrow. If funded, only the buyer can cancel and funds are refunded.

**Parameters:**
- `escrow-id`: The ID of the escrow to cancel

**Authorization:** Buyer or seller (buyer only if funded)

---

#### raise-dispute
```clarity
(define-public (raise-dispute (escrow-id uint) (reason (string-utf8 512)))
```
Raises a dispute for the escrow, freezing funds until resolved.

**Parameters:**
- `escrow-id`: The ID of the escrow
- `reason`: Detailed reason for the dispute (max 512 UTF-8 characters)

**Authorization:** Buyer or seller

---

#### resolve-dispute
```clarity
(define-public (resolve-dispute (escrow-id uint) (release-to-seller bool) (resolution-note (string-utf8 512)))
```
Resolves a dispute by allocating funds to buyer or seller.

**Parameters:**
- `escrow-id`: The ID of the disputed escrow
- `release-to-seller`: `true` to release to seller, `false` to refund buyer
- `resolution-note`: Explanation of the resolution (max 512 UTF-8 characters)

**Authorization:** Contract owner only

---

#### set-platform-fee
```clarity
(define-public (set-platform-fee (new-fee uint))
```
Updates the platform fee rate.

**Parameters:**
- `new-fee`: New fee in basis points (max 1000 = 10%)

**Authorization:** Contract owner only

---

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-escrow` | `escrow-id: uint` | `(optional {...})` | Get escrow details |
| `get-dispute` | `escrow-id: uint` | `(optional {...})` | Get dispute details |
| `get-user-escrows` | `user: principal` | `(list 50 uint)` | Get list of user's escrow IDs |
| `get-escrow-count` | - | `uint` | Get total number of escrows created |
| `get-platform-fee-rate` | - | `uint` | Get current platform fee rate |
| `get-fee-amount` | `amount: uint` | `uint` | Calculate fee for a given amount |
| `is-party-to-escrow` | `escrow-id: uint, user: principal` | `bool` | Check if user is buyer or seller |
| `get-state-name` | `state: uint` | `string` | Get human-readable state name |

## Deployment

### Local Development

1. Start a local Stacks node with Clarinet:
```bash
cd MarketEscrow_contract
clarinet console
```

2. Deploy and test interactively in the console.

### Testnet Deployment

1. Configure your deployment settings in `settings/Testnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Apply deployment:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure your deployment settings in `settings/Mainnet.toml`

2. Review and generate deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Apply deployment (requires mainnet STX for transaction fees):
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

After deployment, note the contract address and update any frontend applications or integration code to point to the deployed contract:

```clarity
;; Example: Calling deployed contract
(contract-call? 'SP2...CONTRACT_ADDRESS.MarketEscrow create-escrow ...)
```

## Security Notes

### Trust Assumptions

1. **Contract Owner Authority**: The contract owner has significant power to:
   - Resolve disputes and allocate funds
   - Modify platform fee rates (up to 10%)
   - These powers are necessary for dispute resolution but require trust in the operator

2. **Immutable Contract**: Once deployed, the contract logic cannot be modified. Ensure thorough testing before mainnet deployment.

### Security Considerations

1. **Principal Verification**: Always verify the seller's principal address before creating an escrow. The contract does not validate seller identity.

2. **Amount Verification**: Amounts are in microSTX (1 STX = 1,000,000 microSTX). Double-check all amounts before funding.

3. **Description Limitations**: Descriptions are limited to 256 UTF-8 characters. Use off-chain references for detailed transaction terms.

4. **Escrow Limits**: Each user can only have up to 50 active escrows. Consider this limitation for high-volume users.

5. **No Partial Releases**: Funds are released in full. Partial refunds require dispute resolution.

### Best Practices

1. **Test on Testnet**: Always test transactions on testnet before mainnet usage.

2. **Verify Contract Address**: Confirm you are interacting with the correct contract address.

3. **Keep Records**: Maintain off-chain records of transaction terms, as on-chain description space is limited.

4. **Timely Confirmation**: Complete confirmations in a timely manner to avoid disputes.

5. **Document Evidence**: In case of disputes, document all evidence for contract owner review.

### Audit Status

This contract should undergo professional security audit before handling significant value. Key areas for audit include:
- STX transfer logic
- State transition validation
- Authorization checks
- Integer overflow/underflow considerations

## License

This project is licensed under the MIT License - see the LICENSE file for details.

---

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## Support

For support, please open an issue in the repository or contact the development team.
