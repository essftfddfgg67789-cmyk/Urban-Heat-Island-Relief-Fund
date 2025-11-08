# Urban Heat Island Relief Fund

A parametric micro-grant system that automatically disburses funds for cooling infrastructure projects when critical heat thresholds are exceeded. This blockchain-based solution provides transparent, automated funding for heat mitigation interventions in urban environments.

## Overview

The Urban Heat Island Relief Fund leverages smart contracts on the Stacks blockchain to create a transparent and automated system for funding cooling infrastructure. When dangerous heat conditions are detected, registered cooling projects automatically receive funding based on their coverage area and the severity of heat exceedance events.

## System Architecture

The system consists of three interconnected smart contracts:

### 1. Heat Index Oracle
Tracks environmental heat stress metrics and records threshold exceedance events:
- Monitors wet-bulb globe temperature (WBGT)
- Tracks nighttime minimum temperatures
- Records exceedance events with timestamps and severity levels
- Maintains historical heat data for analysis

### 2. Cooling Project Registry
Maintains a comprehensive catalog of approved heat mitigation interventions:
- **Shade structures**: Permanent and temporary shade installations
- **Misting systems**: Public cooling stations and misting infrastructure
- **Cool roofs**: Reflective roofing material installations
- **Tree canopy**: Urban forestry and green infrastructure projects

Each project includes:
- Geographic location and coverage area
- Project type and specifications
- Operator credentials
- Effectiveness metrics
- Registration status

### 3. Disbursement Escrow
Manages automated fund distribution based on heat events:
- Holds funding pool for heat relief disbursements
- Calculates payout amounts based on:
  - Number of exceedance events
  - Project coverage area
  - Heat severity metrics
- Triggers automatic payments to registered operators
- Maintains transparent transaction history

## How It Works

1. **Project Registration**: Cooling project operators register their interventions in the Cooling Project Registry, providing details about their infrastructure and service area.

2. **Heat Monitoring**: The Heat Index Oracle continuously monitors environmental conditions and logs exceedance events when WBGT or nighttime temperatures exceed safe thresholds.

3. **Automatic Disbursement**: When thresholds are breached, the Disbursement Escrow automatically calculates appropriate funding amounts based on the number and severity of events, project coverage area, and available funds.

4. **Fund Distribution**: Payments are automatically sent to registered project operators, enabling rapid deployment of cooling resources when they're needed most.

## Benefits

- **Rapid Response**: Automated funding enables immediate activation of cooling resources during heat emergencies
- **Transparency**: All transactions and threshold exceedances are recorded on-chain
- **Efficiency**: Eliminates bureaucratic delays in emergency funding
- **Accountability**: Clear metrics for project effectiveness and fund utilization
- **Scalability**: Easy to add new projects and expand coverage areas

## Use Cases

### Emergency Heat Response
During extreme heat events, funds are automatically released to activate:
- Public cooling centers
- Emergency misting stations
- Mobile shade deployment
- Increased tree watering

### Preventive Infrastructure
Regular threshold exceedances trigger funding for long-term solutions:
- Cool roof installations in vulnerable neighborhoods
- Urban forestry expansion
- Permanent shade structure construction
- Community cooling infrastructure

### Climate Adaptation
Historical heat data informs strategic planning:
- Identify high-risk areas requiring intervention
- Evaluate effectiveness of different cooling strategies
- Guide resource allocation for maximum impact
- Support climate resilience planning

## Technical Details

### Built With
- **Clarity**: Smart contract language for Stacks blockchain
- **Clarinet**: Development and testing environment
- **Stacks Blockchain**: Layer-1 blockchain for Bitcoin

### Contract Design Principles
- **Simplicity**: Clean, straightforward logic without cross-contract dependencies
- **Security**: No external calls or trait usage to minimize attack surface
- **Transparency**: All operations are verifiable on-chain
- **Efficiency**: Optimized data structures for gas efficiency

## Getting Started

### Prerequisites
- Clarinet installed
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Development
```bash
# Check contract syntax
clarinet check

# Run tests
clarinet test

# Deploy to devnet
clarinet integrate
```

## Project Status

This project is under active development. The smart contracts are being designed to provide robust, automated heat relief funding mechanisms.

## Contributing

Contributions are welcome! Please ensure all contracts pass `clarinet check` before submitting.

## License

This project is open source and available for use in heat mitigation efforts globally.

## Contact

For questions or collaboration opportunities, please open an issue on GitHub.

---

*Protecting communities from extreme heat through transparent, automated funding mechanisms.*
