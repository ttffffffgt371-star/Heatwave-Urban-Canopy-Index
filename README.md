# Heatwave Urban Canopy Index

## Overview

The Heatwave Urban Canopy Index is a parametric climate risk platform built on the Stacks blockchain using Clarity smart contracts. This system provides automated heat stress assessment and insurance mechanisms for urban areas, leveraging meteorological data and WBGT (Wet-Bulb Globe Temperature) calculations to trigger payouts during extreme heat events.

## Description

Parametric heat stress cover using WBGT and urban heat island modifiers. This project implements a decentralized infrastructure for monitoring, calculating, and compensating affected parties during urban heat wave events based on objective, verifiable climate data.

## Smart Contracts

### 1. Meteorology Oracle (`meteorology-oracle.clar`)

**Purpose**: ERA5/LST ingestion, humidity and wind reanalysis

This contract serves as the data ingestion layer for meteorological information. It manages:
- ERA5 (European Centre for Medium-Range Weather Forecasts Reanalysis v5) data integration
- Land Surface Temperature (LST) readings
- Humidity measurements and reanalysis
- Wind speed and direction data
- Trusted oracle management for data submission
- Temporal data storage with location-based indexing

**Key Features**:
- Multi-source meteorological data aggregation
- Oracle authorization and data validation
- Historical data retrieval for heat event verification
- Location-based data queries

### 2. WBGT Computation (`wbgt-computation.clar`)

**Purpose**: Wet-bulb globe temperature and nocturnal cooling deficit

This contract handles the core calculations for heat stress assessment:
- Computes WBGT values from temperature, humidity, wind speed, and solar radiation
- Calculates nocturnal cooling deficit (nighttime temperature anomalies)
- Determines heat stress thresholds and severity levels
- Tracks duration and intensity of heat events
- Provides standardized heat risk metrics

**Key Features**:
- Scientific WBGT calculation algorithms
- Multi-day heat event tracking
- Nocturnal cooling analysis
- Risk level classification

### 3. Excess Heat Payouts (`excess-heat-payouts.clar`)

**Purpose**: Tiered payouts for duration–intensity of heat events

This contract manages the parametric insurance mechanism:
- Policy creation and premium collection
- Multi-tier payout structure based on heat event severity
- Automated claim triggering when thresholds are exceeded
- Duration and intensity-based compensation calculation
- Transparent payout distribution
- Policy holder management

**Key Features**:
- Parametric trigger mechanisms
- Tiered compensation structure
- Automated claims processing
- Stakeholder fund management
- Event-based payout distribution

## Architecture

```
┌─────────────────────────┐
│  Meteorology Oracle     │
│  (Data Ingestion)       │
└───────────┬─────────────┘
            │
            │ Climate Data
            ▼
┌─────────────────────────┐
│  WBGT Computation       │
│  (Risk Calculation)     │
└───────────┬─────────────┘
            │
            │ Heat Metrics
            ▼
┌─────────────────────────┐
│  Excess Heat Payouts    │
│  (Insurance Logic)      │
└─────────────────────────┘
```

## Use Cases

1. **Urban Heat Insurance**: Property owners and businesses can purchase parametric insurance policies that automatically pay out during extreme heat events

2. **Agricultural Protection**: Farmers in urban-adjacent areas can hedge against heat-related crop stress

3. **Worker Safety Programs**: Organizations can implement automatic compensation for outdoor workers during dangerous heat conditions

4. **Municipal Planning**: Cities can use the data and metrics to inform heat action plans and resource allocation

## Technical Specifications

- **Blockchain**: Stacks (Bitcoin-anchored)
- **Language**: Clarity
- **Standards**: Parametric insurance, Oracle design patterns
- **Data Sources**: ERA5, Land Surface Temperature satellites

## Getting Started

### Prerequisites

- Clarinet CLI tool installed
- Node.js and npm (for testing)
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/ttffffffgt371-star/Heatwave-Urban-Canopy-Index.git

# Navigate to project directory
cd Heatwave-Urban-Canopy-Index

# Install dependencies
npm install

# Check contracts
clarinet check
```

### Testing

```bash
# Run all tests
npm test

# Check specific contract
clarinet check contracts/meteorology-oracle.clar
```

## Contract Interaction

### Meteorology Oracle
- Submit meteorological data
- Query historical climate readings
- Manage oracle permissions

### WBGT Computation
- Calculate WBGT for specific locations and times
- Retrieve heat event metrics
- Check nocturnal cooling deficits

### Excess Heat Payouts
- Create insurance policies
- Process premium payments
- Trigger automatic payouts
- Query policy status

## Security Considerations

- Only authorized oracles can submit meteorological data
- Multi-signature requirements for critical operations
- Time-based validation for data freshness
- Immutable event records for transparency
- Guarded payout mechanisms to prevent abuse

## Future Enhancements

- Integration with additional climate data sources
- Machine learning models for heat event prediction
- Cross-chain oracle compatibility
- Real-time alert systems
- Mobile application for policy management

## License

MIT License

## Contributing

Contributions are welcome! Please feel free to submit pull requests or open issues for bugs and feature requests.

## Contact

Project Maintainer: ttffffffgt371-star
GitHub: https://github.com/ttffffffgt371-star

## Acknowledgments

- ERA5 Climate Reanalysis Data (Copernicus Climate Change Service)
- Stacks Foundation
- Clarity Language Development Team
