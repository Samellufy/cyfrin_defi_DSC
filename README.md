# Decentralized Stablecoin (DSC) System

A minimal, robust, and algorithmically stable decentralized stablecoin system pegged to the US Dollar ($1.00), built using Foundry. This project is based on the Cyfrin Foundry Advanced DeFi Section.

## 🚀 Overview

This repository contains a decentralized stablecoin system where the stablecoin (`DSC`) maintains a 1:1 peg with the USD. The system is designed to be **always overcollateralized**, meaning that the value of the collateral backing the stablecoin must always exceed the value of the stablecoin supply.

### Core Stablecoin Properties

1. **Relative Stability (Pegged to USD)**: Maintains a 1:1 peg using Chainlink Price Feeds.
2. **Stability Mechanism (Minting)**: Algorithmic & decentralized. Users mint DSC by locking exogenous collateral.
3. **Collateral Type**: Exogenous. Backed by volatile crypto assets:
   - Wrapped Ethereum (`WETH`)
   - Wrapped Bitcoin (`WBTC`)

---

## 🏗️ System Architecture

The following diagram illustrates how the components of the DSC system interact during collateral deposits, stablecoin minting, and liquidations:

```mermaid
graph TD
    User[User / Liquidator] -->|1. Deposit Collateral| DSCEngine[DSCEngine Contract]
    User -->|2. Mint DSC| DSCEngine
    DSCEngine -->|Mints DSC| DSC[DecentralizedStableCoin ERC20]
    DSCEngine -->|Queries Prices| Chainlink[Chainlink Price Feeds]
    
    Liquidator[Liquidator] -->|3. Liquidate Insolvent User| DSCEngine
    DSCEngine -->|Burns DSC| DSC
    DSCEngine -->|Sends Collateral + 10% Bonus| Liquidator
```

### Smart Contracts

- **`DecentralizedStableCoin.sol`**: An ERC20 token contract governed by the `DSCEngine`. It implements the basic minting and burning mechanisms. It is owned by the `DSCEngine`, which is the only address allowed to mint or burn tokens.
- **`DSCEngine.sol`**: The core logic provider of the system. It governs deposits, redemptions, stablecoin minting, burning, and the liquidation of undercollateralized positions.

---

## ⚙️ Key Parameters & Mechanisms

### 1. Health Factor
To prevent bad debt, the system ensures every account maintains a **Health Factor** above `1.0`. The health factor is defined as:

$$\text{Health Factor} = \frac{\text{Collateral Value in USD} \times \text{Liquidation Threshold}}{\text{Total DSC Minted}}$$

Where:
- **Liquidation Threshold**: `50%`. This means users must maintain at least **200%** collateralization relative to their minted debt.
- **Minimum Health Factor**: `1.0` (scaled to `1e18`). If an account's health factor drops below `1.0`, it becomes eligible for liquidation.

### 2. Liquidation Mechanism
If a user's health factor drops below `1.0`, any actor (liquidator) can call `liquidate()` to:
1. Cover the user's outstanding DSC debt (burning it).
2. Claim the user's collateral equivalent to the covered debt, plus a **10% Liquidation Bonus** as a reward for helping keep the protocol solvent.

---

## 🛠️ Getting Started

### Prerequisites

- [Git](https://git-scm.com/)
- [Foundry](https://book.getfoundry.sh/getting-started/installation)

### Installation & Setup

1. **Clone the repository:**
   ```bash
   git clone <repository-url>
   cd DEFI
   ```

2. **Install dependencies:**
   ```bash
   forge install
   ```

3. **Build the project:**
   ```bash
   forge build
   ```

---

## 🧪 Testing

The repository comes with a comprehensive testing suite comprising both unit tests and stateful invariant (fuzz) tests.

### Running Unit Tests
To run all unit tests, execute:
```bash
forge test --match-path test/unit/DSCEngineTest.t.sol
```

### Running Stateful Fuzz / Invariant Tests
Stateful fuzz tests ensure the protocol invariants always hold true across random sequences of actions (depositing, minting, and redeeming). 

The primary invariant checked is:
$$\text{Total Collateral Value (USD)} \ge \text{Total Supply of DSC}$$

To run invariant tests, execute:
```bash
forge test --match-path test/fuzz/InvariantsTest.t.sol
```

---

## 📜 Deployment

The deployment script supports both local development networks (Anvil) and live testnets (Sepolia).

### Local Deployment (Anvil)
1. Start a local Anvil node:
   ```bash
   anvil
   ```
2. Deploy the contracts to Anvil:
   ```bash
   forge script script/DeployDSC.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
   ```

### Sepolia Deployment
1. Set up your environment variables in a `.env` file or export them:
   ```env
   PRIVATE_KEY=your_private_key
   ```
2. Deploy the contracts to Sepolia:
   ```bash
   forge script script/DeployDSC.s.sol --rpc-url <sepolia-rpc-url> --broadcast --verify
   ```

---

## 📝 License
This project is licensed under the MIT License.
