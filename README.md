A blockchain-based platform that allows students to swap digital textbooks securely with time-limited and usage-restricted access controls.

## Overview

This smart contract enables peer-to-peer textbook exchanges where students can list their digital textbooks, request access to others' books, and manage access permissions with built-in expiration and usage tracking. The system ensures fair exchanges while protecting digital content through usage limits.

## Core Features

### Textbook Listing Management
- Register digital textbooks with metadata (title, author, ISBN, subject)
- Set availability status and access restrictions
- Track ownership and transfer history

### Access Control System
- Grant temporary access to textbooks with expiration dates
- Enforce usage limits (number of views/downloads)
- Automatic access revocation upon expiration

### Exchange Mechanism
- Request access to available textbooks
- Approve or deny access requests
- Track active exchanges and history
- Reputation scoring for reliable exchanges

### Usage Tracking
- Monitor how many times a textbook has been accessed
- Track remaining allowed uses
- Prevent unauthorized access beyond limits

## Key Functions

- **register-textbook**: Add a new textbook to the platform
- **request-access**: Request temporary access to a textbook
- **approve-access**: Grant access with usage limits
- **revoke-access**: Remove access permissions
- **record-usage**: Track each access event
- **update-availability**: Change textbook listing status
- **transfer-ownership**: Transfer textbook rights to another user

## Data Structures

- Textbook registry with comprehensive metadata
- Access permission mappings with expiration tracking
- Usage logs for auditing and enforcement
- User reputation scores

## Security Features

- Owner-only modification controls
- Automatic expiration enforcement
- Usage limit validation
- Immutable exchange history

## Use Cases

1. **Semester Textbook Swaps**: Students exchange textbooks for different courses
2. **Temporary Access**: Share textbooks for limited study periods
3. **Course Material Sharing**: Controlled distribution of supplementary materials
4. **Academic Resource Pooling**: Community-driven textbook library

## Getting Started

```bash
# Check contract syntax
clarinet check

# Run tests
npm test

# Deploy to devnet
clarinet integrate
```

## Contract Architecture

Single contract design with:
- Maps for textbook storage and access permissions
- Variables for global state tracking
- Pure functions for calculations
- Read-only functions for queries

## License

MIT
