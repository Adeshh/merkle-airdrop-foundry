# Merkle Airdrop Contract

A gas-efficient Merkle tree-based airdrop system built with Foundry. This contract lets you efficiently distribute ERC20 tokens to a whitelist of addresses using Merkle proofs and EIP-712 signature verification.

## Problem Statement

Traditional airdrop mechanisms face several challenges:

1. **High Gas Costs**: Storing all eligible addresses on-chain is prohibitively expensive
2. **Scalability**: Adding or removing recipients requires contract modifications
3. **Security**: Need to prevent double-spending and unauthorized claims
4. **User Experience**: Users should be able to claim tokens without complex interactions

**Solution**: This contract uses Merkle trees to store only the root hash on-chain, allowing off-chain generation of proofs. Combined with EIP-712 signature verification, it ensures:
- Minimal on-chain storage (only the Merkle root)
- Efficient proof verification (O(log n) complexity)
- Protection against replay attacks via signature verification
- One-time claim per address

## Architecture

### System Overview

```
┌─────────────────────────────────────────────────────────────┐
│                    Off-Chain Components                      │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  1. Generate Whitelist (GenerateInput.s.sol)                │
│     └─> Creates input.json with addresses & amounts          │
│                                                               │
│  2. Build Merkle Tree (MakeMerkle.s.sol)                     │
│     └─> Generates Merkle root & proofs                       │
│     └─> Outputs output.json with proofs for each address     │
│                                                               │
│  3. User Signs Message (EIP-712)                             │
│     └─> Signs AirdropClaim(account, amount)                  │
│                                                               │
└─────────────────────────────────────────────────────────────┘
                            │
                            ▼
┌─────────────────────────────────────────────────────────────┐
│                    On-Chain Components                       │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  MerkleAirdrop Contract                                       │
│  ├─ Immutable State:                                          │
│  │  ├─ i_merkleRoot (bytes32)                                │
│  │  └─ i_airdropToken (IERC20)                               │
│  │                                                             │
│  ├─ Mutable State:                                            │
│  │  └─ s_hasClaimed (mapping) - prevents double claims        │
│  │                                                             │
│  └─ Core Functions:                                           │
│     ├─ claim() - Main claim function                          │
│     │  ├─ Verify signature (EIP-712)                          │
│     │  ├─ Verify Merkle proof                                │
│     │  ├─ Check if already claimed                            │
│     │  └─ Transfer tokens                                    │
│     │                                                         │
│     └─ getMessageHash() - Generate EIP-712 hash              │
│                                                               │
└─────────────────────────────────────────────────────────────┘
```

### Claim Flow

```
User Request
    │
    ├─> 1. User provides: (account, amount, merkleProof, signature)
    │
    ├─> 2. Contract checks: s_hasClaimed[account] == false
    │
    ├─> 3. Contract verifies EIP-712 signature
    │      └─> Recover signer from (v, r, s)
    │      └─> Verify signer == account
    │
    ├─> 4. Contract verifies Merkle proof
    │      └─> Compute leaf = keccak256(keccak256(abi.encode(account, amount)))
    │      └─> Verify proof against i_merkleRoot
    │
    ├─> 5. Mark as claimed: s_hasClaimed[account] = true
    │
    └─> 6. Transfer tokens: i_airdropToken.safeTransfer(account, amount)
```

### Merkle Tree Structure

```
                    Root Hash (stored on-chain)
                           │
                    ┌──────┴──────┐
                   │               │
              Hash(0,1)        Hash(2,3)
               │     │           │     │
            Leaf0  Leaf1     Leaf2  Leaf3
            (addr, (addr,   (addr, (addr,
             amt)   amt)     amt)   amt))
```

Each leaf is: `keccak256(bytes.concat(keccak256(abi.encode(account, amount))))`

## Security Considerations

### ✅ Implemented Security Features

1. **Double-Spending Prevention**
   - `s_hasClaimed` mapping ensures each address can only claim once
   - Checked before any other validations (fail-fast pattern)

2. **Merkle Proof Verification**
   - Uses OpenZeppelin's `MerkleProof.verify()` for secure proof validation
   - Double-hashing prevents preimage attacks: `keccak256(bytes.concat(keccak256(...)))`
   - Leaf structure matches exactly what was used to generate the tree

3. **EIP-712 Signature Verification**
   - Prevents unauthorized claims by requiring the account owner to sign the claim message
   - Uses structured data hashing (EIP-712) for better UX and security
   - Ensures only the rightful owner can claim their tokens

4. **Safe Token Transfers**
   - Uses OpenZeppelin's `SafeERC20` for secure token transfers
   - Handles non-standard ERC20 tokens gracefully

5. **Immutable State**
   - Merkle root and token address are immutable after deployment
   - Prevents accidental or malicious modifications

6. **Custom Errors**
   - Gas-efficient error handling with descriptive error names
   - Better debugging experience

### ⚠️ Security Considerations & Best Practices

1. **Merkle Root Generation**
   - **Critical**: Ensure the Merkle root is generated correctly off-chain
   - Verify the root matches the whitelist before deployment
   - Consider using audited libraries (like Murky) for tree generation

2. **Private Key Management**
   - Users must sign messages with their private keys
   - Never expose private keys in frontend code
   - Use wallet providers (MetaMask, WalletConnect) for signing

3. **Token Balance**
   - Ensure the contract has sufficient token balance before deployment
   - Monitor contract balance to prevent failed claims

4. **Reentrancy**
   - The contract follows the checks-effects-interactions pattern (state is updated before the external token transfer)
   - SafeERC20 provides additional protection against non-standard token behavior

5. **Signature Replay**
   - EIP-712 domain separator includes the contract name and version, preventing cross-contract replay
   - Signatures are tied to a specific account and amount
   - If you need cross-chain compatibility, consider adding nonces

6. **Front-Running**
   - Users can front-run each other's transactions (this is normal on public blockchains)
   - If fair distribution is critical, consider using commit-reveal schemes

## Gas Optimization

### Optimizations Implemented

1. **Immutable Storage**
   ```solidity
   bytes32 private immutable i_merkleRoot;
   IERC20 private immutable i_airdropToken;
   ```
   - Saves ~20,000 gas per read compared to storage variables
   - No SLOAD operations needed

2. **Calldata for Arrays**
   ```solidity
   function claim(..., bytes32[] calldata merkleProof, ...)
   ```
   - Uses `calldata` instead of `memory` for Merkle proof array
   - Saves gas by avoiding memory copy operations

3. **Early Revert Checks**
   ```solidity
   if(s_hasClaimed[account]) {
       revert MerkleAirdrop__AlreadyClaimed();
   }
   ```
   - Checks the cheapest condition first (reading from storage mapping)
   - Fails fast before expensive operations like signature recovery and Merkle verification

4. **Packed Storage**
   - `mapping(address => bool)` uses single storage slot per entry
   - Efficient storage layout

5. **Custom Errors**
   ```solidity
   error MerkleAirdrop__AlreadyClaimed();
   ```
   - More gas-efficient than `require()` with string messages
   - Saves ~24 gas per revert

6. **Efficient Hashing**
   - Uses `keccak256` directly instead of multiple intermediate variables
   - Minimal memory allocations

### Gas Cost Estimates

These are rough estimates and will vary based on network conditions:

- **Deployment**: ~1,200,000 gas
- **Claim (first time)**: ~85,000 - 120,000 gas (depends on Merkle tree depth)
- **Claim (already claimed)**: ~2,100 gas (early revert saves gas)

### Future Optimization Ideas

1. **Batch Claims**: Allow users to claim multiple amounts in a single transaction
2. **Merkle Tree Depth**: Use balanced trees to keep proof sizes small
3. **Storage Packing**: If you add more state variables, pack multiple bools into one storage slot

## Getting Started

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation) (latest version)
- Git
- A code editor (VS Code recommended)

### Installation

1. **Clone the repository**
   ```bash
   git clone <your-repo-url>
   cd merkle-airdrop-foundry
   ```

2. **Install dependencies**
   ```bash
   make install
   # or
   forge install
   ```

3. **Build the project**
   ```bash
   make build
   # or
   forge build
   ```

### Quickstart

1. **Start a local Anvil node**
   ```bash
   make anvil
   # or
   anvil
   ```

2. **Generate Merkle tree input file**
   ```bash
   make generate
   # or
   forge script script/GenerateInput.s.sol:GenerateInput
   ```
   This creates `script/target/input.json` with whitelist addresses and amounts.

3. **Generate Merkle root and proofs**
   ```bash
   make merkle
   # or
   forge script script/GenerateInput.s.sol:GenerateInput && \
   forge script script/MakeMerkle.s.sol:MakeMerkle
   ```
   This creates `script/target/output.json` with Merkle root and proofs for each address.

4. **Update the deployment script**
   - Open `script/DeployMerkleAirdrop.s.sol` and update the `ROOT` variable with the Merkle root from `output.json`

5. **Deploy contracts**
   ```bash
   make deploy
   # or
   forge script script/DeployMerkleAirdrop.s.sol:DeployMerkleAirdrop \
     --rpc-url http://localhost:8545 \
     --private-key <your-private-key> \
     --broadcast
   ```

6. **Run tests**
   ```bash
   make test
   # or
   forge test
   ```

## Project Structure

```
merkle-airdrop-foundry/
├── src/
│   ├── MerkleAirdrop.sol      # Main airdrop contract
│   └── EdgeToken.sol          # Example ERC20 token for testing
├── test/
│   └── MerkleAirdrop.t.sol    # Test suite
├── script/
│   ├── DeployMerkleAirdrop.s.sol  # Deployment script
│   ├── GenerateInput.s.sol        # Generate whitelist input
│   ├── MakeMerkle.s.sol           # Generate Merkle tree & proofs
│   ├── Interact.s.sol             # Interaction script
│   └── target/
│       ├── input.json             # Generated input file
│       └── output.json            # Generated Merkle proofs
├── lib/                          # Dependencies (OpenZeppelin, Murky, etc.)
├── Makefile                      # Convenience commands
├── foundry.toml                  # Foundry configuration
└── README.md                     # This file
```

## Usage

### For Contract Deployers

1. **Prepare your whitelist**
   - Edit `script/GenerateInput.s.sol` and add your addresses and amounts
   - Run `make merkle` to generate the Merkle tree and proofs

2. **Deploy the contract**
   - Update the `ROOT` variable in `DeployMerkleAirdrop.s.sol` with the Merkle root from `output.json`
   - Make sure you have enough tokens to fund the airdrop
   - Deploy using `make deploy ARGS="--network <network>"`

3. **Fund the contract**
   - Transfer tokens to the deployed airdrop contract address
   - Verify the balance: `cast call <TOKEN_ADDRESS> "balanceOf(address)" <AIRDROP_ADDRESS>`

### For Users Claiming Airdrop

1. **Get your proof**
   - Find your Merkle proof in `script/target/output.json`
   - Look for your address in the output file

2. **Sign the message**
   - Use EIP-712 signing with your wallet (MetaMask, WalletConnect, etc.)
   - The message structure is: `AirdropClaim(address account, uint256 amount)`
   - You can also call the contract's `getMessageHash()` function to get the hash to sign

3. **Claim your tokens**
   ```solidity
   airdrop.claim(
       account,      // Your address
       amount,       // Your airdrop amount
       merkleProof,  // Your Merkle proof array
       v, r, s       // Your signature components
   )
   ```

## Testing

Run the test suite:
```bash
make test
```

The tests cover:
- ✅ Successful claim
- ✅ Double-claim prevention  
- ✅ Invalid Merkle proof rejection

You can add more tests for edge cases as needed.

## Deployment

### Local Development
```bash
make deploy
```

### Testnet (Sepolia)
```bash
make deploy ARGS="--network sepolia"
```

Make sure your `.env` file has:
- `SEPOLIA_RPC_URL`
- `PRIVATE_KEY`
- `ETHERSCAN_API_KEY` (for contract verification)

## Makefile Commands

| Command | Description |
|---------|-------------|
| `make install` | Install dependencies |
| `make build` | Build contracts |
| `make test` | Run tests |
| `make deploy` | Deploy contracts |
| `make generate` | Generate Merkle input file |
| `make merkle` | Generate Merkle tree and proofs |
| `make anvil` | Start local Anvil node |
| `make format` | Format code |
| `make clean` | Clean build artifacts |

## Dependencies

- **OpenZeppelin Contracts**: Security-audited smart contract library
  - `SafeERC20`: Safe token transfers
  - `MerkleProof`: Merkle proof verification
  - `EIP712`: Structured data hashing
  - `ECDSA`: Signature recovery

- **Murky**: Merkle tree generation library
  - Used in scripts to generate Merkle trees off-chain

- **Foundry DevOps**: Deployment utilities
  - Used for contract deployment tracking


