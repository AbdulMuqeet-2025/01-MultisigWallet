// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {MultisigWallet} from "../src/MultisigWallet.sol";

contract DeployMultisigWallet is Script {
    function run() external returns (MultisigWallet wallet) {
        address[] memory owners = new address[](3);
        owners[0] = vm.envAddress("OWNER_1");
        owners[1] = vm.envAddress("OWNER_2");
        owners[2] = vm.envAddress("OWNER_3");
        uint256 requiredConfirmations = vm.envUint("REQUIRED_CONFIRMATIONS");

        vm.startBroadcast();
        wallet = new MultisigWallet(owners, requiredConfirmations);
        vm.stopBroadcast();
    }
}
