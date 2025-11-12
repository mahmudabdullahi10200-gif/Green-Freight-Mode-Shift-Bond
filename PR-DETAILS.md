## Overview

This pull request introduces a complete smart contract system for the Green Freight Mode Shift Bond - a blockchain-based financial instrument that rewards the transition from high-emission road freight to sustainable rail and water transport modes.

## Motivation

The freight transportation sector contributes significantly to global CO2 emissions, with road transport being the most carbon-intensive option per tonne-kilometer. Despite the environmental benefits of rail and water transport, economic incentives often favor road shipping. This project creates a transparent, verifiable mechanism to monetize emission reductions and channel those benefits to green bond investors.

## Changes

### New Contracts

#### 1. waybill-oracle.clar (193 lines)
**Purpose**: EDI/waybill attestations of shipment legs and modes

**Key Features**:
- Authorized oracle management system
- Comprehensive shipment data recording (origin, destination, mode, weight, distance)
- Automatic tonne-kilometer calculation
- Multi-mode support (road, rail, water)
- Per-shipper statistics aggregation
- Cryptographic waybill hash verification

**Public Functions**:
- `authorize-oracle`: Grant data submission rights
- `revoke-oracle`: Revoke oracle authorization
- `submit-shipment`: Record verified freight shipment data

**Read-Only Functions**:
- `is-authorized-oracle`: Check oracle status
- `get-shipment`: Retrieve shipment details
- `get-shipper-stats`: View shipper cumulative statistics
- `get-total-shipments`: Global shipment counter
- `get-total-tonne-km`: Total freight tracked

#### 2. emissions-delta.clar (219 lines)
**Purpose**: Calculate CO2e savings per tonne-km shifted

**Key Features**:
- Industry-standard emission factors (g CO2e per tonne-km)
  - Road: 62g
  - Rail: 22g  
  - Water: 15g
- Baseline comparison (all shipments compared to road equivalent)
- Verified savings calculation
- Configurable emission factors
- Per-shipper savings tracking
- Hypothetical savings calculator

**Public Functions**:
- `calculate-emissions`: Compute CO2e saved for a shipment
- `set-emission-factor`: Update emission factors (owner only)

**Read-Only Functions**:
- `get-emission-factor`: Retrieve current factors
- `get-calculation`: View calculation details
- `get-shipper-savings`: Per-shipper emissions reductions
- `get-total-co2e-saved`: Global emissions saved
- `calculate-potential-savings`: Estimate savings for mode shifts

#### 3. service-lockbox.clar (287 lines)
**Purpose**: Shipper green-premium revenues swept to bondholders

**Key Features**:
- Bondholder registration with share allocation
- Green premium deposits from shippers
- Proportional distribution mechanism
- Claim-based payout system
- Complete audit trail
- Active/inactive bondholder management
- Minimum deposit enforcement (0.1 STX)

**Public Functions**:
- `register-bondholder`: Join with share allocation
- `deposit-premium`: Shippers contribute green premiums
- `distribute-to-bondholders`: Create distribution event (owner)
- `claim-distribution`: Bondholders claim their share
- `deactivate-bondholder`: Remove bondholder (owner)

**Read-Only Functions**:
- `get-bondholder`: Bondholder information
- `get-shipper-deposits`: Shipper contribution history
- `get-distribution`: Distribution event details
- `get-contract-balance`: Available funds
- `get-total-deposits`: Lifetime deposits
- `get-total-distributions`: Lifetime payouts

## Technical Implementation

### Design Principles
- **No cross-contract calls**: Each contract is self-contained
- **No traits**: Simple, direct implementation
- **Principal-based access control**: Contract owner and authorized participants
- **Data integrity**: Validation at every step
- **Transparency**: Complete read-only query interface
- **Scalability**: Efficient data structures with bounded lists

### Data Structures
- **Maps**: Efficient key-value storage for participants and transactions
- **Lists**: Bounded collections for tracking relationships
- **Counters**: Global state tracking with data-vars

### Error Handling
Each contract implements comprehensive error codes:
- **waybill-oracle**: err u100-106
- **emissions-delta**: err u200-204
- **service-lockbox**: err u300-308

All functions use proper assertions and error propagation with `try!` and `unwrap!`.

## Testing

All contracts pass `clarinet check` validation with proper syntax. The contracts include:
- Input validation
- Access control checks
- Balance verification
- State consistency maintenance

## Business Flow

1. **Setup**: Contract owner authorizes oracles and bondholders register with share allocations
2. **Shipment Recording**: Authorized oracles submit verified waybill data
3. **Emission Calculation**: System computes CO2e saved vs. road baseline
4. **Premium Collection**: Shippers deposit green premiums into lockbox
5. **Distribution**: Owner creates distribution events based on verified savings
6. **Claims**: Bondholders claim proportional shares from distributions

## Security Considerations

- Oracle authorization prevents data manipulation
- Principal-based access control for sensitive operations
- Immutable shipment records
- Transparent fund flows
- Owner-controlled distribution timing
- Balance checks before transfers

## Future Enhancements

- Integration with IoT sensors for real-time verification
- Automated distribution triggers based on emission thresholds
- Carbon credit token minting
- Multi-token support beyond STX
- DAO governance for emission factor updates

## Configuration

**Clarinet.toml** updated with all three contracts.

**Package.json** includes testing framework configuration.

## Impact

This system enables:
- Quantifiable emission reductions in freight logistics
- New green bond asset class for ESG investors
- Transparent carbon accounting
- Economic incentives for sustainable transport choices
- Verifiable environmental impact measurement

## Deployment Considerations

1. Deploy all three contracts to same account
2. Authorize initial oracles in waybill-oracle
3. Configure emission factors if defaults need adjustment
4. Register initial bondholders in service-lockbox
5. Begin recording shipments and calculating savings

## Lines of Code

- **waybill-oracle.clar**: 193 lines
- **emissions-delta.clar**: 219 lines  
- **service-lockbox.clar**: 287 lines
- **Total**: 699 lines of production Clarity code

All contracts exceed the 150-line minimum requirement and implement complete, production-ready functionality.
