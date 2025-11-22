# Community Food Redistribution Protocol

A decentralized smart contract platform built on Stacks blockchain enabling direct coordination between surplus food donors and community recipients. This protocol facilitates transparent, efficient food redistribution through reputation-based access control and time-sensitive inventory management.

## Overview

The Community Food Redistribution Protocol connects restaurants, grocery stores, caterers, and other food donors with food banks, shelters, and families in need. The system operates autonomously on the blockchain, ensuring transparency, accountability, and fair access to surplus food resources.

## Key Features

- **Decentralized Food Listings**: Donors create time-bound listings for surplus food items
- **Reputation System**: Merit-based access control ensuring reliable participation
- **Time-Sensitive Management**: Automatic expiration handling for perishable items
- **Verified Donor Registry**: Admin-controlled authorization for legitimate food providers
- **Transparent Tracking**: Complete audit trail of all donations and distributions
- **Anti-Gaming Protections**: Prevention of self-claiming and duplicate reservations

## System Architecture

### Core Components

**Donation Listings**: Food items available for pickup with quantity, description, location, and expiration details

**Reservations**: Tracking system for claimed listings and pickup coordination

**Participant Profiles**: Reputation scores and activity metrics for all users

**Authorization Registry**: Verified donor database maintained by contract administrator

### Status Lifecycle

1. **Available** (u1): Listing is active and can be claimed
2. **Reserved** (u2): Listing has been claimed by a beneficiary
3. **Completed** (u3): Successful pickup confirmed by donor
4. **Expired** (u4): Listing passed expiration without being claimed

## Getting Started

### Prerequisites

- Stacks wallet with STX for transaction fees
- Access to Stacks blockchain testnet or mainnet
- Clarity development environment (optional, for deployment)

### Deployment

Deploy the contract using the Stacks CLI or a compatible deployment tool:

```bash
clarinet contract deploy community-food-redistribution
```

## Usage Guide

### For Donors

**Creating a Donation Listing**

Call `create-donation-listing` with the following parameters:

- `item-description`: Text description of food items (up to 500 characters)
- `available-quantity`: Number of units or servings available
- `blocks-until-expiry`: Number of blocks until listing expires
- `pickup-location`: Address or location details (up to 200 characters)

Example:
```clarity
(contract-call? .food-redistribution create-donation-listing 
  "50 sandwiches, assorted vegetables, fruit trays" 
  u50 
  u144 
  "123 Main Street, rear entrance")
```

**Confirming Pickup**

After a beneficiary picks up the food, confirm completion:

```clarity
(contract-call? .food-redistribution finalize-distribution u1)
```

### For Beneficiaries

**Reserving a Listing**

Requirements:
- Minimum 50 reputation points
- Cannot claim own listings
- Listing must be available and not expired

```clarity
(contract-call? .food-redistribution reserve-donation u1)
```

### For Administrators

**Authorizing Donors**

Grant verified status to legitimate food providers:

```clarity
(contract-call? .food-redistribution authorize-donor 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

**Revoking Authorization**

Remove donor status if needed:

```clarity
(contract-call? .food-redistribution revoke-donor-authorization 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## Function Reference

### Public Functions

**create-donation-listing**: Creates new food listing

**reserve-donation**: Claims available listing for pickup

**finalize-distribution**: Confirms successful food transfer

**process-expiration**: Marks expired listings as unavailable

**authorize-donor**: Grants verified donor status (admin only)

**revoke-donor-authorization**: Removes donor authorization (admin only)

### Read-Only Functions

**fetch-listing-details**: Returns complete listing information

**fetch-reservation-details**: Returns reservation record

**fetch-participant-profile**: Returns user profile and statistics

**check-donor-authorization**: Checks if address is authorized donor

**fetch-distribution-count**: Returns total successful distributions

**fetch-next-listing-id**: Returns next listing ID to be assigned

**fetch-contract-admin**: Returns administrator address

**check-listing-availability**: Verifies if listing can be claimed

**fetch-listing-status**: Returns current status code for listing

## Reputation System

### Starting Reputation

All new participants begin with 100 reputation points.

### Reputation Changes

- **+10 points**: Donor confirms successful distribution
- **+5 points**: Beneficiary completes pickup
- **-2 points**: Donor's listing expires without being claimed

### Access Thresholds

- **Minimum 50 points**: Required to reserve listings
- **Below 50 points**: Cannot claim food donations

## Error Codes

- `u100`: Unauthorized access
- `u101`: Invalid listing ID
- `u102`: Listing unavailable
- `u103`: Duplicate claim attempt
- `u104`: Listing expired
- `u105`: Invalid amount
- `u106`: Reputation too low
- `u107`: Cannot claim own listing
- `u108`: Invalid expiration time
- `u109`: Description required
- `u110`: Location required
- `u111`: Invalid donor

## Data Structures

### Donation Listing

```clarity
{
  donor: principal,
  item-description: (string-ascii 500),
  available-quantity: uint,
  expires-at-block: uint,
  pickup-location: (string-ascii 200),
  current-status: uint,
  listed-at-block: uint
}
```

### Participant Profile

```clarity
{
  reputation-points: uint,
  listings-created: uint,
  listings-claimed: uint,
  successful-pickups: uint
}
```

## Best Practices

### For Donors

- Provide accurate, detailed descriptions
- Set realistic expiration times based on food perishability
- Include clear pickup instructions and timeframes
- Confirm pickups promptly to maintain reputation

### For Beneficiaries

- Only reserve listings you can pick up
- Communicate with donors if delays occur
- Build reputation through reliable pickups

### For Administrators

- Verify donor legitimacy before authorization
- Monitor system for abuse or gaming attempts
- Review reputation patterns regularly