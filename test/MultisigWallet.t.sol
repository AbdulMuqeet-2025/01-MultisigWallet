// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {MultisigWallet} from "../src/MultisigWallet.sol";

contract MultisigWalletTest is Test {
    MultisigWallet wallet;

    address owner1 = makeAddr("owner1");
    address owner2 = makeAddr("owner2");
    address owner3 = makeAddr("owner3");
    address nonOwner = makeAddr("nonOwner");
    address recipient = makeAddr("recipient");

    function setUp() public {
        address[] memory owners = new address[](3);
        owners[0] = owner1;
        owners[1] = owner2;
        owners[2] = owner3;

        wallet = new MultisigWallet(owners, 2);
        vm.deal(address(wallet), 10 ether);
    }

    function test_Deployment() public view {
        assertEq(wallet.getOwners().length, 3);
        assertEq(wallet.numConfirmationsRequired(), 2);
        assertTrue(wallet.isOwner(owner1));
        assertTrue(wallet.isOwner(owner2));
        assertTrue(wallet.isOwner(owner3));
    }

    function test_RevertWhen_NoOwners() public {
        address[] memory owners = new address[](0);
        vm.expectRevert(MultisigWallet.InvalidOwner.selector);
        new MultisigWallet(owners, 1);
    }

    function test_RevertWhen_DuplicateOwners() public {
        address[] memory owners = new address[](2);
        owners[0] = owner1;
        owners[1] = owner1;
        vm.expectRevert(MultisigWallet.InvalidOwner.selector);
        new MultisigWallet(owners, 1);
    }

    function test_RevertWhen_ZeroAddressOwner() public {
        address[] memory owners = new address[](1);
        owners[0] = address(0);
        vm.expectRevert(MultisigWallet.ZeroAddress.selector);
        new MultisigWallet(owners, 1);
    }

    function test_RevertWhen_InvalidThreshold() public {
        address[] memory owners = new address[](2);
        owners[0] = owner1;
        owners[1] = owner2;
        vm.expectRevert(MultisigWallet.InvalidRequirement.selector);
        new MultisigWallet(owners, 3);
    }

    function test_SubmitTransaction() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        assertEq(wallet.getTransactionCount(), 1);
    }

    function test_RevertWhen_NonOwnerSubmits() public {
        vm.prank(nonOwner);
        vm.expectRevert(MultisigWallet.NotOwner.selector);
        wallet.submitTransaction(recipient, 1 ether, "");
    }

    function test_ConfirmTransaction() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        (,,,, uint256 confirmations) = wallet.getTransaction(0);
        assertEq(confirmations, 1);
    }

    function test_RevertWhen_DuplicateConfirmation() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(MultisigWallet.AlreadyConfirmed.selector);
        wallet.confirmTransaction(0);
    }

    function test_RevokeConfirmation() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        wallet.revokeConfirmation(0);

        (,,,, uint256 confirmations) = wallet.getTransaction(0);
        assertEq(confirmations, 0);
        assertFalse(wallet.isConfirmed(0, owner1));
    }

    function test_RevertWhen_InsufficientConfirmations() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(MultisigWallet.InsufficientConfirmations.selector);
        wallet.executeTransaction(0);
    }

    function test_ExecuteTransaction() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        uint256 balanceBefore = recipient.balance;

        vm.prank(owner1);
        wallet.executeTransaction(0);

        assertEq(recipient.balance, balanceBefore + 1 ether);

        (,,, bool executed,) = wallet.getTransaction(0);
        assertTrue(executed);
    }

    function test_RevertWhen_ExecutingTwice() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        wallet.executeTransaction(0);

        vm.prank(owner1);
        vm.expectRevert(MultisigWallet.AlreadyExecuted.selector);
        wallet.executeTransaction(0);
    }

    function test_RevertWhen_TransactionDoesNotExist() public {
        vm.prank(owner1);
        vm.expectRevert(MultisigWallet.TransactionNotFound.selector);
        wallet.confirmTransaction(99);
    }

    function test_RevertWhen_NonOwnerExecutes() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(nonOwner);
        vm.expectRevert(MultisigWallet.NotOwner.selector);
        wallet.executeTransaction(0);
    }

    function test_RevertWhen_NonOwnerRevokesConfirmation() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(nonOwner);
        vm.expectRevert(MultisigWallet.NotOwner.selector);
        wallet.revokeConfirmation(0);
    }

    function test_RevokedConfirmationDoesNotCount() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        wallet.revokeConfirmation(0);

        (,,,, uint256 confirmations) = wallet.getTransaction(0);
        assertEq(confirmations, 1);

        vm.prank(owner2);
        vm.expectRevert(MultisigWallet.InsufficientConfirmations.selector);
        wallet.executeTransaction(0);
    }

    function testFuzz_ExecuteTransactionValue(uint96 rawAmount) public {
        uint256 amount = bound(uint256(rawAmount), 0, 10 ether);

        vm.prank(owner1);
        wallet.submitTransaction(recipient, amount, "");

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        uint256 balanceBefore = recipient.balance;

        vm.prank(owner1);
        wallet.executeTransaction(0);

        assertEq(recipient.balance, balanceBefore + amount);
    }

    function test_ReceiveEther() public {
        address depositor = makeAddr("depositor");
        vm.deal(depositor, 1 ether);

        vm.prank(depositor);
        (bool success,) = address(wallet).call{value: 1 ether}("");

        assertTrue(success);
        assertEq(address(wallet).balance, 11 ether);
    }

    function test_ExternalContractCall() public {
        MockMultisigTarget target = new MockMultisigTarget();

        vm.prank(owner1);
        wallet.submitTransaction(address(target), 0, abi.encodeCall(MockMultisigTarget.setValue, (42)));

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.prank(owner1);
        wallet.executeTransaction(0);

        assertEq(target.storedValue(), 42);
    }

    function test_ReentrancyIsBlocked() public {
        ReentrancyAttacker attacker = new ReentrancyAttacker();
        address[] memory attackOwners = new address[](3);
        attackOwners[0] = address(attacker);
        attackOwners[1] = owner1;
        attackOwners[2] = owner2;

        MultisigWallet attackWallet = new MultisigWallet(attackOwners, 2);
        attacker.setWallet(attackWallet);

        vm.prank(owner1);
        attackWallet.submitTransaction(address(attacker), 0, abi.encodeCall(ReentrancyAttacker.attack, (0)));

        vm.prank(owner1);
        attackWallet.confirmTransaction(0);

        vm.prank(owner2);
        attackWallet.confirmTransaction(0);

        vm.prank(owner1);
        attackWallet.executeTransaction(0);

        assertTrue(attacker.reentrancyBlocked());
        assertEq(attacker.reentrancyError(), MultisigWallet.ReentrantCall.selector);
        assertEq(attacker.attackCount(), 1);
        assertTrue(attackWallet.isOwner(address(attacker)));
        assertEq(attackWallet.numConfirmationsRequired(), 2);

        (,,, bool executed,) = attackWallet.getTransaction(0);
        assertTrue(executed);
    }

    function test_RevertWhen_ExternalCallFails() public {
        MockMultisigTarget target = new MockMultisigTarget();

        vm.prank(owner1);
        wallet.submitTransaction(address(target), 0, abi.encodeCall(MockMultisigTarget.fail, ()));

        vm.prank(owner1);
        wallet.confirmTransaction(0);

        vm.prank(owner2);
        wallet.confirmTransaction(0);

        vm.recordLogs();
        vm.prank(owner1);
        vm.expectRevert(MultisigWallet.ExecutionFailed.selector);
        wallet.executeTransaction(0);

        assertEq(vm.getRecordedLogs().length, 0);

        (,,, bool executed,) = wallet.getTransaction(0);
        assertFalse(executed);
    }

    function test_RevertWhen_NonOwnerConfirms() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(nonOwner);
        vm.expectRevert(MultisigWallet.NotOwner.selector);
        wallet.confirmTransaction(0);
    }
}

contract MockMultisigTarget {
    uint256 public storedValue;

    function setValue(uint256 value) external {
        storedValue = value;
    }

    function fail() external pure {
        revert("Mock failure");
    }
}

contract ReentrancyAttacker {
    MultisigWallet public wallet;
    address private immutable _deployer;
    bool public reentrancyBlocked;
    bytes4 public reentrancyError;
    uint256 public attackCount;

    constructor() {
        _deployer = msg.sender;
    }

    function setWallet(MultisigWallet _wallet) external {
        require(msg.sender == _deployer && address(wallet) == address(0));
        wallet = _wallet;
    }

    function attack(uint256 _txIndex) external {
        require(msg.sender == address(wallet));
        attackCount++;

        (bool success, bytes memory returnData) =
            address(wallet).call(abi.encodeCall(MultisigWallet.executeTransaction, (_txIndex)));

        reentrancyBlocked = !success;
        if (!success && returnData.length >= 4) {
            bytes4 errorSelector;
            assembly {
                errorSelector := mload(add(returnData, 32))
            }
            reentrancyError = errorSelector;
        }
    }
}
