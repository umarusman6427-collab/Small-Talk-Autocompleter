# Small-Talk-Autocompleter

> Auto-fills polite weather remarks when your brain buffer underflows.

## Overview

Small-Talk-Autocompleter is a smart contract system built on the Stacks blockchain using Clarity. This project provides automated conversational assistance by detecting awkward silences and managing topic transitions in social interactions.

## Features

### Awkward Silence Detector
Measures conversational latency and injects safe compliments to keep conversations flowing smoothly. The system monitors conversation timing and automatically provides appropriate remarks when gaps are detected.

### Topic Escalation Throttle
Prevents conversations from jumping too quickly from casual topics like "nice day" to serious subjects like "economic collapse" in just 2 steps. This contract manages topic progression to maintain natural conversation flow.

## Architecture

The system consists of two independent smart contracts:

1. **awkward-silence-detector**: Handles silence detection and compliment injection
2. **topic-escalation-throttle**: Manages conversational topic progression controls

Each contract operates independently without cross-contract calls, ensuring simplicity and reliability.

## Smart Contract Features

- **Conversational Latency Tracking**: Monitor time between conversation turns
- **Safe Compliment Library**: Store and retrieve appropriate remarks
- **Topic Progression Control**: Enforce gradual topic transitions
- **User Reputation System**: Track conversation quality metrics
- **Configurable Thresholds**: Adjust sensitivity for silence detection and topic jumps

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity runtime packaged as a command line tool
- Node.js and npm (for testing)
- Git

### Installation

```bash
git clone <repository-url>
cd Small-Talk-Autocompleter
```

### Development

Check contract syntax:
```bash
clarinet check
```

Run tests:
```bash
npm test
```

### Deployment

Contracts can be deployed to Stacks mainnet, testnet, or devnet using Clarinet's deployment plans.

## Contract Functions

### Awkward Silence Detector

- `initialize-detector`: Set up the detector with custom parameters
- `record-message`: Log a conversation message
- `check-silence`: Evaluate if an awkward silence has occurred
- `get-compliment`: Retrieve a safe compliment to inject
- `add-compliment`: Add new compliments to the library

### Topic Escalation Throttle

- `initialize-throttle`: Configure throttle parameters
- `register-topic`: Add a topic with severity level
- `record-topic-transition`: Log a topic change
- `validate-transition`: Check if a topic jump is allowed
- `adjust-user-score`: Modify user reputation based on behavior

## Testing

The project includes comprehensive tests for both contracts:

```bash
npm test
```

Tests cover:
- Silence detection accuracy
- Compliment retrieval and storage
- Topic transition validation
- Edge cases and error handling

## Configuration

Configuration files are located in the `settings/` directory:
- `Devnet.toml` - Local development settings
- `Testnet.toml` - Stacks testnet configuration
- `Mainnet.toml` - Production settings

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

MIT License

## Acknowledgments

Built with Clarity on the Stacks blockchain.
