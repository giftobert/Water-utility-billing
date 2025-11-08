# Water Utility Billing System

A decentralized municipal service platform built on Stacks blockchain for managing water consumption metering, tiered rate billing, leak detection alerts, and payment processing.

## Overview

The Water Utility Billing System provides a transparent, immutable, and efficient solution for municipal water utilities to track consumption, calculate bills based on tiered pricing structures, detect anomalous usage patterns, and process customer payments. By leveraging blockchain technology, this system ensures data integrity, reduces disputes, and provides customers with complete visibility into their water usage.

## Key Features

### 1. **Consumption Tracking**
- Record water meter readings with timestamps
- Maintain historical consumption data for each account
- Support multiple billing cycles per account
- Track consumption in gallons with precision

### 2. **Tiered Rate Billing**
- Implement progressive pricing structures to encourage conservation
- Define multiple rate tiers based on consumption thresholds
- Automatically calculate bills using appropriate tier rates
- Support seasonal rate adjustments

### 3. **Leak Detection & Alerts**
- Monitor usage patterns for anomalies
- Detect unusually high consumption that may indicate leaks
- Generate alerts when consumption exceeds expected thresholds
- Track alert history for compliance and customer service

### 4. **Payment Processing**
- Process payments in STX tokens
- Maintain payment history and account balances
- Support partial payments and payment plans
- Track outstanding balances and payment due dates

### 5. **Delinquent Account Management**
- Identify accounts with overdue balances
- Track delinquency status and grace periods
- Support service disconnection protocols
- Maintain reconnection eligibility status

## Technical Architecture

### Smart Contract: `water-billing-manager`

The core contract handles all billing operations including:
- Customer account registration and management
- Meter reading submissions and validation
- Tiered rate calculations and bill generation
- Payment processing and account reconciliation
- Leak detection and alert management
- Delinquent account tracking and status updates

### Data Structures

**Customer Accounts**
- Account ID (principal)
- Property address
- Meter ID
- Registration date
- Service status
- Current balance

**Meter Readings**
- Reading ID
- Account ID
- Reading value (gallons)
- Timestamp
- Validator signature

**Billing Records**
- Bill ID
- Account ID
- Billing period
- Consumption volume
- Amount due
- Due date
- Payment status

**Rate Tiers**
- Tier level
- Threshold (gallons)
- Rate per gallon (micro-STX)
- Effective date

## Use Cases

### For Municipal Water Utilities
- Automate billing calculations and reduce errors
- Improve revenue collection and reduce delinquency
- Enhance customer service with transparent data
- Reduce operational costs through automation
- Ensure regulatory compliance with immutable records

### For Customers
- Access real-time consumption data
- Receive early leak detection alerts
- View transparent rate calculations
- Make secure online payments
- Track payment history

### For Auditors & Regulators
- Verify rate calculations and billing accuracy
- Audit consumption data for compliance
- Track water conservation metrics
- Review dispute resolution records

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing
- Node.js and npm (for testing tools)

### Installation

```bash
# Clone the repository
git clone https://github.com/giftobert/Water-utility-billing.git

# Navigate to project directory
cd Water-utility-billing

# Install dependencies
npm install

# Run contract checks
clarinet check
```

### Testing

```bash
# Run all tests
npm test

# Run specific test suite
clarinet test tests/water-billing-manager_test.ts
```

### Deployment

```bash
# Deploy to Devnet
clarinet integrate

# Deploy to Testnet
clarinet deploy --testnet

# Deploy to Mainnet
clarinet deploy --mainnet
```

## Contract Functions

### Public Functions

- `register-account`: Register a new customer account
- `submit-reading`: Submit a meter reading
- `calculate-bill`: Calculate bill for a billing period
- `process-payment`: Process a customer payment
- `update-rate-tiers`: Update tiered rate structure (admin only)
- `generate-leak-alert`: Create a leak detection alert
- `mark-delinquent`: Mark an account as delinquent
- `restore-service`: Restore service for a delinquent account

### Read-Only Functions

- `get-account-info`: Retrieve account details
- `get-consumption-history`: Get historical consumption data
- `get-current-balance`: Check account balance
- `get-rate-tiers`: View current rate structure
- `get-leak-alerts`: Retrieve leak alerts for an account
- `is-delinquent`: Check delinquent status

## Security Considerations

- Only authorized utility administrators can submit meter readings
- Rate tier updates require administrative privileges
- Payment processing includes balance verification
- Account data is protected by principal-based access control
- All transactions are recorded immutably on the blockchain

## Compliance & Privacy

- Adheres to data minimization principles
- Supports regulatory audit requirements
- Maintains customer privacy through blockchain anonymity
- Complies with utility billing regulations

## Roadmap

- [ ] Integration with IoT smart meters for automatic readings
- [ ] Mobile app for customer self-service
- [ ] Advanced analytics for consumption forecasting
- [ ] Multi-token payment support
- [ ] Integration with municipal customer service systems

## Contributing

Contributions are welcome! Please read our contributing guidelines and submit pull requests for any enhancements.

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions, issues, or feature requests:
- Open an issue on GitHub
- Contact the development team
- Review documentation at [docs link]

## Acknowledgments

Built with Clarity smart contract language on the Stacks blockchain, enabling Bitcoin-secured decentralized applications for municipal services.
