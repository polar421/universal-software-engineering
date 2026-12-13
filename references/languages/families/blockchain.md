---
title: "Blockchain and Smart-Contract Languages"
topic: "languages/families/blockchain"
scope: "Developing and auditing contracts in Solidity, Vyper, Move and Cairo: toolchains, testing, security invariants and deployment"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://docs.soliditylang.org/
  - https://book.getfoundry.sh/
  - https://hardhat.org/docs
  - https://docs.vyperlang.org/
  - https://move-language.github.io/move/
  - https://book.cairo-lang.org/
  - https://docs.openzeppelin.com/contracts/
related:
  - references/engineering/security/quality-security.md
  - references/application-types/backend-services/distributed-systems.md
  - references/languages/rust/rust.md
---

# Blockchain and Smart-Contract Languages

A smart contract is a program that controls assets and cannot be patched after
a bug is exploited. That single property changes the engineering priorities:
formalised invariants, adversarial testing and upgrade governance matter more
than feature velocity. This page covers the execution models, the four
languages that matter most for contract development, the toolchains that
actually test contracts, and the defect classes that audits keep finding.

It is defensive material for systems you own or are authorised to test. It does
not contain exploit code or instructions for attacking deployed contracts.

## Contents

- When to use this page
- Execution models
- Solidity
- Vyper
- Move
- Cairo
- Security: the recurring defect classes
- Deployment and operations
- Verification
- Sources
- Related

## When to use this page

- Writing, testing or reviewing a Solidity, Vyper, Move or Cairo contract.
- Choosing a chain or language for an asset-handling application.
- Setting up a local devnet, test suite or deployment pipeline.
- Designing upgradeability, access control or key management.
- Preparing a contract for an external audit.

For general application security read `references/engineering/security/quality-security.md`; for
distributed-system failure models read `references/application-types/backend-services/distributed-systems.md`.

## Execution models

| Model | Accounting | Examples | Consequence |
| --- | --- | --- | --- |
| Account-based | Global balances and storage per account | EVM chains, Starknet, Aptos, Sui (objects under accounts) | Reentrancy and shared-state bugs; simple composition |
| UTXO-based | Coins as outputs, spent by signed inputs | Bitcoin, Cardano (eUTXO) | Different scripting model; no global mutable state |
| Object/resource-based | Assets are first-class resources that cannot be copied | Move, Sui | Scarcity enforced by the type system |

The EVM is a stack machine with 256-bit words, persistent storage in 32-byte
slots, and execution priced in gas. Storage writes are the dominant cost;
memory and calldata are cheaper. Contract bytecode is capped (24,576 bytes for
deployed code under EIP-170), and init code has its own cap. Those limits shape
architecture: split logic into libraries or separate contracts rather than
producing one monolith.

## Solidity

Solidity is the dominant EVM language: statically typed, contract-oriented and
still evolving. Modern code should target a recent 0.8.x compiler, which
includes checked arithmetic by default; `unchecked` blocks are an explicit
optimisation with an explicit risk.

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract Vault {
    error NotOwner();
    error InsufficientBalance();

    address public immutable owner;
    mapping(address => uint256) public balanceOf;
    uint256 public totalDeposits;

    constructor() {
        owner = msg.sender;
    }

    function deposit() external payable {
        balanceOf[msg.sender] += msg.value;
        totalDeposits += msg.value;
    }

    function withdraw(uint256 amount) external {
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();
        // Effects before the external call: checks-effects-interactions.
        balanceOf[msg.sender] -= amount;
        totalDeposits -= amount;
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");
    }

    function sweep() external {
        if (msg.sender != owner) revert NotOwner();
        (bool ok, ) = owner.call{value: address(this).balance}("");
        require(ok, "transfer failed");
    }
}
```

The example is deliberately small, but it still has an invariant worth testing:
`address(this).balance == totalDeposits` after every externally callable
function except `sweep`. `sweep` breaks it, which is why privileged escape
hatches deserve their own tests and documentation.

### Toolchains

**Foundry** is the default for new Solidity work: tests are written in Solidity,
runs are fast, and fuzzing and tracing are built in.

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
forge init my-project
cd my-project
forge build
forge test -vvv
forge test --match-test test_Deposit -vvvv
forge coverage
forge fmt
```

```solidity
// test/Vault.t.sol
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Vault} from "../src/Vault.sol";

contract VaultTest is Test {
    Vault vault;
    address alice = address(0xA11CE);

    function setUp() public {
        vault = new Vault();
    }

    function test_DepositUpdatesBalance() public {
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        vault.deposit{value: 1 ether}();
        assertEq(vault.balanceOf(alice), 1 ether);
        assertEq(vault.totalDeposits(), 1 ether);
    }

    function test_RevertWhen_WithdrawExceedsBalance() public {
        vm.prank(alice);
        vm.expectRevert(Vault.InsufficientBalance.selector);
        vault.withdraw(1);
    }

    function testFuzz_WithdrawNeverExceedsDeposit(uint96 amount) public {
        vm.assume(amount > 0);
        vm.deal(alice, amount);
        vm.prank(alice);
        vault.deposit{value: amount}();
        vm.prank(alice);
        vault.withdraw(amount);
        assertEq(vault.balanceOf(alice), 0);
    }
}
```

**Hardhat** remains common for JavaScript/TypeScript teams and for plugin
ecosystems. Tests run through a local EVM; deployment scripts and Ignition
modules are JavaScript/TypeScript.

```bash
npm init -y
npm install --save-dev hardhat
npx hardhat init
npx hardhat test
npx hardhat node
npx hardhat ignition deploy ./ignition/modules/Vault.ts --network localhost
```

Use one toolchain per repository. Mixing Foundry and Hardhat is possible, but
two test suites that exercise different compiler settings is a reliable way to
ship a contract that behaves differently from the one that was tested.

### Compiler and chain settings

- Pin the compiler version in `foundry.toml` or `hardhat.config.ts`; do not let
  CI resolve "latest".
- Enable the optimiser deliberately and re-run tests with the same settings used
  for deployment.
- Check the target chain's EVM version and supported opcodes. A contract that
  compiles for one chain may use an opcode another chain does not implement.
- Store the compiler settings, source and metadata needed to reproduce the
  deployed bytecode; verification services need them.

## Vyper

Vyper is a Python-like EVM language with deliberate restrictions: no
inheritance, no function overloading, no recursive calls, bounded loops. The
restrictions reduce the attack surface and make bytecode easier to audit, at the
cost of expressiveness and a smaller tool ecosystem.

```bash
pipx install vyper
vyper contracts/Vault.vy
```

```vyper
# @version ^0.4

owner: public(address)
balance_of: public(HashMap[address, uint256])

@deploy
def __init__():
    self.owner = msg.sender

@external
@payable
def deposit():
    self.balance_of[msg.sender] += msg.value

@external
def withdraw(amount: uint256):
    assert self.balance_of[msg.sender] >= amount, "insufficient"
    self.balance_of[msg.sender] -= amount
    send(msg.sender, amount)
```

Vyper's syntax and decorators change between minor versions; check the version
comment against the installed compiler rather than copying a snippet from an
older project.

## Move

Move was designed for digital assets. Resources are structs with `key` and
`store` abilities that cannot be copied or implicitly discarded, so a token
cannot be duplicated by accident. Code lives in modules published under an
address; entry functions define the external interface.

```move
module 0x1::counter {
    struct Counter has key {
        value: u64,
    }

    public entry fun increment(counter: &mut Counter) {
        counter.value = counter.value + 1;
    }
}
```

Tooling depends on the chain: Aptos uses the Aptos CLI, Sui uses the Sui CLI,
and each has its own package layout and test runner. The Move language server
and `move test`/`sui move test` cover unit tests; published-package upgrade
policy is chain-specific and must be understood before deployment.

## Cairo

Cairo targets Starknet and provable computation. It compiles to Sierra and then
to CASM; the account abstraction model is built into the protocol rather than
added by a contract standard. The language has changed substantially across
versions, so use the current book and `scarb` toolchain rather than older
tutorials.

```bash
scarb new my_project
cd my_project
scarb build
scarb test
```

Contract storage, entry points and the ABI are declared with attributes; the
test framework and deployment flow differ from EVM tooling. Treat any Cairo
snippet older than the installed `scarb` version as suspect.

## Security: the recurring defect classes

| Defect | Mechanism | Mitigation |
| --- | --- | --- |
| Reentrancy | External call lets the callee re-enter before state is final | Checks-effects-interactions, reentrancy guard, pull payments |
| Access control | Missing or overly broad role check | Explicit roles, two-step ownership transfer, least privilege |
| Oracle manipulation | Price read from a manipulable spot market | TWAP, multiple sources, sanity bounds, circuit breakers |
| Precision and rounding | Integer division, decimal mismatch | Define rounding direction per operation; test boundaries |
| Signature replay | Signed message valid on another chain or twice | Include chain ID and nonce; EIP-712 domain separation |
| Delegatecall storage collision | Library writes to unexpected slots | Consistent storage layout, unstructured storage, upgrade checks |
| Unbounded loop | Gas exhaustion or denial of service | Pagination, bounded work per call, pull over push |
| Front-running | Transaction ordering advantage | Commit-reveal, slippage limits, private order flow |
| Randomness | On-chain value predictable by validators | Commit-reveal or verifiable randomness oracle |
| Upgrade hazard | Storage layout changes break state | Storage gaps, upgrade validation, timelock and tests |

Additional practices that catch defects earlier:

- Write invariants as executable properties and fuzz them (Foundry fuzzing,
  Echidna, Medusa). A test suite that only checks happy paths proves little.
- Use property-based tests for arithmetic and accounting; use invariant tests
  for the whole contract system.
- Run static analysis (Slither) and treat findings as questions to answer, not
  as a score.
- For high-value contracts, add formal verification (Certora, Halmos) for the
  core invariants.
- Get an independent audit before mainnet, and a second one after significant
  changes. An audit is a review, not a guarantee.

## Deployment and operations

1. **Keys.** Never commit a private key. Use a hardware wallet or a managed
   signer; keep deployment keys separate from operational keys.
2. **Networks.** Deploy to a local devnet (`anvil`, `hardhat node`) first, then a
   public testnet, then mainnet. Record chain ID and addresses per network.
3. **Contract addresses.** Derive and record them before deployment; verify the
   deployed bytecode matches the audited build.
4. **Verification.** Publish source and compiler settings to the chain's
   explorer so users can inspect what is running.
5. **Upgrades.** Prefer immutability for simple contracts. If upgradeable, use a
   standard proxy pattern, a timelock and a multisig, and test the upgrade path
   from the deployed state — not only from a fresh deployment.
6. **Monitoring.** Watch events, balances and invariant violations; have a pause
   or emergency procedure that is itself tested.
7. **Incident response.** A runbook with signer availability, communication
   channels and a postmortem process. Contracts cannot be hot-patched, so the
   response is governance and communication, not a redeploy.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Foundry/Hardhat primary; Anvil or Hardhat node for a local chain; Docker for reproducibility. |
| Windows | Use WSL2 for Foundry; Hardhat works natively; paths and line endings differ. |
| Cross-compilation | EVM bytecode is chain-portable; toolchains run per OS; pin compiler settings. |
| Packaging | Deploy bytecode, verify source, pin the compiler version, use deterministic addresses. |
| Security | Reentrancy, access control, oracle manipulation, key management, independent audit. |
| Debugging | `forge test -vvvv`, traces, forks, a local devnet; never debug on mainnet. |

## Verification

| Question | Check |
| --- | --- |
| Do the tests exercise the deployed compiler settings? | Run tests with the exact solc version and optimiser settings from the deploy config |
| Does the built bytecode match what was audited? | Compare build output hash with the audited artifact |
| Are accounting invariants preserved? | Invariant/fuzz tests over random call sequences, not single calls |
| Is the contract verified on the explorer? | Source, compiler version, optimiser runs and constructor args all match |
| Are privileged functions safe? | Review every role, timelock and pause path; test unauthorised callers |
| Are dependencies pinned? | Lockfile plus vendored or pinned OpenZeppelin version |

## Sources

- Solidity documentation: <https://docs.soliditylang.org/>
- Foundry book: <https://book.getfoundry.sh/>
- Hardhat documentation: <https://hardhat.org/docs>
- Vyper documentation: <https://docs.vyperlang.org/>
- Move language book: <https://move-language.github.io/move/>
- Cairo book: <https://book.cairo-lang.org/>
- OpenZeppelin Contracts: <https://docs.openzeppelin.com/contracts/>

## Related

- `references/engineering/security/quality-security.md` — threat modelling and secure coding beyond contracts.
- `references/application-types/backend-services/distributed-systems.md` — consensus and failure assumptions.
- `references/languages/rust/rust.md` — relevant for Solana/ink! and Rust-based tooling.
