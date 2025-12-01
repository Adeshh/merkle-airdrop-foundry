// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MerkleAirdrop, IERC20} from "../src/MerkleAirdrop.sol";
import {Script} from "forge-std/Script.sol";
import {EdgeToken} from "../src/EdgeToken.sol";
import {console} from "forge-std/console.sol";

contract DeployMerkleAirdrop is Script {
    bytes32 public ROOT = 0xaa5d581231e596618465a56aa0f5870ba6e20785fe436d5bfb82b08662ccc7c4;
    // 4 users, 25 Bagel tokens each
    uint256 public AMOUNT_TO_TRANSFER = 4 * (25 * 1e18);

    // Deploy the airdrop contract and token contract
    function deployMerkleAirdrop() public returns (MerkleAirdrop, EdgeToken) {
        vm.startBroadcast();
        EdgeToken edgeToken = new EdgeToken();
        MerkleAirdrop airdrop = new MerkleAirdrop(ROOT, IERC20(edgeToken));

        edgeToken.mint(edgeToken.owner(), AMOUNT_TO_TRANSFER);
        IERC20(edgeToken).transfer(address(airdrop), AMOUNT_TO_TRANSFER);
        vm.stopBroadcast();
        return (airdrop, edgeToken);
    }

    function run() external returns (MerkleAirdrop, EdgeToken) {
        return deployMerkleAirdrop();
    }
}
