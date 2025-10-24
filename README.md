# Staking Enhancer - Covered Calls on Locked STX

## Overview

Staking Enhancer is a smart contract built on the Stacks blockchain that enables validators and stakers to generate additional yield beyond standard stacking rewards. Users can write covered calls on their locked STX tokens, earning premiums while maintaining their stacking position.

## Features

### Core Functionality

- **STX Staking**: Lock STX tokens in the contract to simulate stacking positions
- **Covered Call Writing**: Create call options backed by staked STX
- **Option Trading**: Buy and sell covered call options with automatic premium distribution
- **Option Exercise**: Execute profitable options before expiration
- **Automatic Expiration**: Options expire naturally after the specified duration
- **Flexible Unstaking**: Withdraw unlocked STX tokens when not tied to active options

### Yield Generation

Users earn yield through two mechanisms:
1. **Base Stacking Rewards**: Traditional stacking returns (external to this contract)
2. **Option Premiums**: Additional income from writing covered calls on locked tokens

## Smart Contract Architecture

### Constants

- `contract-owner`: The deployer of the contract
- Error codes (100-108): Standardized error handling
- `protocol-fee-percent`: Default 1% fee on option premiums (100 basis points)

### Data Structures

**Options Map**
- Unique option ID
- Writer address
- Strike price
- Premium amount
- STX collateral amount
- Expiry block height
- Buyer address (optional)
- Exercise status
- Active status

**User Staked STX Map**
- User principal
- Total staked amount

**User Options Map**
- User principal
- List of option IDs (up to 100)

## Public Functions

### For Stakers

#### stake-stx
```clarity
(stake-stx (amount uint))
```
Locks STX tokens in the contract to enable covered call writing.

**Parameters:**
- `amount`: Number of STX tokens to stake (in microSTX)

**Returns:** `(ok true)` on success

---

#### write-covered-call
```clarity
(write-covered-call (stx-amount uint) (strike-price uint) (premium uint) (duration-blocks uint))
```
Creates a covered call option backed by staked STX.

**Parameters:**
- `stx-amount`: Amount of STX backing the option
- `strike-price`: Price at which the option can be exercised
- `premium`: Cost for buyers to purchase the option
- `duration-blocks`: Number of blocks until expiration

**Returns:** `(ok option-id)` with the newly created option ID

**Requirements:**
- Must have sufficient staked STX balance
- All parameters must be greater than zero

---

#### unstake-stx
```clarity
(unstake-stx (amount uint))
```
Withdraws STX tokens from the contract.

**Parameters:**
- `amount`: Number of STX tokens to withdraw

**Returns:** `(ok true)` on success

**Requirements:**
- Must have sufficient available balance
- STX must not be locked in active options

---

### For Option Buyers

#### buy-option
```clarity
(buy-option (option-id uint))
```
Purchases a covered call option by paying the premium.

**Parameters:**
- `option-id`: ID of the option to purchase

**Returns:** `(ok true)` on success

**Process:**
- Transfers premium to option writer (minus protocol fee)
- Transfers protocol fee to contract owner
- Records buyer as option holder

**Requirements:**
- Option must be active and not yet purchased
- Option must not be expired
- Buyer must have sufficient STX for premium

---

#### exercise-option
```clarity
(exercise-option (option-id uint))
```
Exercises a call option before expiration.

**Parameters:**
- `option-id`: ID of the option to exercise

**Returns:** `(ok true)` on success

**Process:**
- Transfers strike price from buyer to writer
- Transfers underlying STX from contract to buyer
- Updates writer's staked balance
- Marks option as exercised and inactive

**Requirements:**
- Caller must be the option buyer
- Option must not be expired
- Option must not already be exercised

---

### For Anyone

#### expire-option
```clarity
(expire-option (option-id uint))
```
Marks an option as expired after its expiry block.

**Parameters:**
- `option-id`: ID of the option to expire

**Returns:** `(ok true)` on success

**Requirements:**
- Current block height must be at or past expiry block
- Option must not already be exercised

---

### Administrative Functions

#### set-protocol-fee
```clarity
(set-protocol-fee (new-fee uint))
```
Updates the protocol fee percentage.

**Parameters:**
- `new-fee`: New fee in basis points (100 = 1%)

**Returns:** `(ok true)` on success

**Requirements:**
- Caller must be contract owner
- Fee must not exceed 1000 (10%)

---

## Read-Only Functions

### get-option
```clarity
(get-option (option-id uint))
```
Retrieves complete option details.

**Returns:** Option record or none if not found

---

### get-staked-balance
```clarity
(get-staked-balance (user principal))
```
Returns the total STX staked by a user.

**Returns:** Record with amount field

---

### get-user-options
```clarity
(get-user-options (user principal))
```
Lists all option IDs created by a user.

**Returns:** Record with option-ids list

---

### get-next-option-id
```clarity
(get-next-option-id)
```
Returns the next available option ID.

**Returns:** `(ok uint)` with next ID

---

### get-protocol-fee
```clarity
(get-protocol-fee)
```
Returns the current protocol fee percentage.

**Returns:** `(ok uint)` fee in basis points

---

## Usage Examples

### Example 1: Writing a Covered Call

```clarity
;; Stake 10,000 STX
(contract-call? .staking-enhancer stake-stx u10000000000)

;; Write a covered call:
;; - 5,000 STX collateral
;; - 6,000 STX strike price
;; - 500 STX premium
;; - Expires in 2,016 blocks (approximately 2 weeks)
(contract-call? .staking-enhancer write-covered-call 
  u5000000000 
  u6000000000 
  u500000000 
  u2016)
```

### Example 2: Buying and Exercising an Option

```clarity
;; Buy option with ID 0
(contract-call? .staking-enhancer buy-option u0)

;; Exercise the option (if profitable)
(contract-call? .staking-enhancer exercise-option u0)
```

### Example 3: Letting an Option Expire

```clarity
;; After expiry block passes, anyone can expire the option
(contract-call? .staking-enhancer expire-option u0)
```

## Economic Model

### Fee Structure

- Protocol fee: 1% of premium by default (configurable up to 10%)
- Fee is deducted from premium and sent to contract owner
- Writer receives: Premium minus protocol fee

### Risk and Reward

**For Option Writers:**
- Earn immediate premium income
- Risk: May need to sell STX at strike price if exercised
- Reward: Keep premium regardless of exercise

**For Option Buyers:**
- Pay upfront premium
- Right (not obligation) to buy STX at strike price
- Profit when STX price exceeds strike price plus premium paid

## Security Considerations

### Access Control

- Only contract owner can modify protocol fees
- Only option buyers can exercise their options
- Only option writers can access their staked funds (when not locked)

### Validation

- All monetary amounts must be greater than zero
- Users cannot write options exceeding their staked balance
- Options cannot be purchased twice
- Expired options cannot be exercised
- Exercised options cannot be exercised again

### Token Safety

- STX transfers use native `stx-transfer?` function
- Contract uses `as-contract` for secure token custody
- All transfers include error handling

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 100 | err-owner-only | Action requires contract owner |
| 101 | err-not-found | Option or record not found |
| 102 | err-already-exists | Option already purchased |
| 103 | err-insufficient-balance | Insufficient STX balance |
| 104 | err-option-expired | Option has expired |
| 105 | err-option-not-expired | Option not yet expired |
| 106 | err-unauthorized | Caller not authorized |
| 107 | err-invalid-params | Invalid parameters provided |
| 108 | err-option-exercised | Option already exercised |

## Development and Testing

### Prerequisites

- Clarinet CLI installed
- Node.js and npm (for testing)

### Running Tests

```bash
# Check contract syntax
clarinet check

# Run unit tests
npm install
npm test
```

### Deployment

```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet/mainnet
clarinet deploy --testnet
```

## Limitations

- Maximum 100 options per user (list size limit)
- Options are European-style (can only exercise, not sell)
- No automated market maker (AMM) for option pricing
- Requires manual option expiration (anyone can trigger)

## Future Enhancements

Potential improvements for future versions:

- Secondary market for option trading
- Automated option expiration
- Option chain viewing functions
- Integration with actual Stacks stacking contracts
- Dynamic fee adjustments based on market conditions
- Greeks calculation (delta, gamma, theta, vega)
- Multi-collateral support

## License

This smart contract is provided as-is for educational and commercial use.

## Support

For questions, issues, or contributions, please refer to the project repository or contact the development team.

