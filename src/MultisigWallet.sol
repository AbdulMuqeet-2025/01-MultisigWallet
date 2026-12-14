// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract MultisigWallet {
    // ========== STRUCTS ==========

    struct Transaction {
        address to;
        uint256 value;
        bytes data;
        bool executed;
        uint256 numConfirmations;
    }

    // ========== STATE VARIABLES ==========

    address[] public owners;

    mapping(address => bool) public isOwner;

    uint256 public immutable numConfirmationsRequired;

    Transaction[] public transactions;

    mapping(uint256 => mapping(address => bool)) public isConfirmed;

    uint256 private _locked = 1;

    // ========== ERRORS ==========

    error NotOwner();
    error InvalidOwner();
    error InvalidRequirement();
    error TransactionNotFound();
    error AlreadyConfirmed();
    error NotConfirmed();
    error AlreadyExecuted();
    error InsufficientConfirmations();
    error ExecutionFailed();
    error ReentrantCall();
    error ZeroAddress();

    // ========== EVENTS ==========

    event Deposit(address indexed sender, uint256 amount, uint256 balance);

    event SubmitTransaction(
        address indexed owner,
        uint256 indexed txIndex,
        address indexed to,
        uint256 value,
        bytes data
    );

    event ConfirmTransaction(address indexed owner, uint256 indexed txIndex);

    event RevokeConfirmation(address indexed owner, uint256 indexed txIndex);

    event ExecuteTransaction(address indexed owner, uint256 indexed txIndex);

    // ========== MODIFIERS ==========

    modifier onlyOwner() {
        if (!isOwner[msg.sender]) revert NotOwner();
        _;
    }

    modifier transactionExists(uint256 _txIndex) {
        if (_txIndex >= transactions.length) {
            revert TransactionNotFound();
        }
        _;
    }

    modifier nonReentrant() {
        if (_locked != 1) revert ReentrantCall();
        _locked = 2;
        _;
        _locked = 1;
    }

    // ========== CONSTRUCTOR ==========

    constructor(address[] memory _owners, uint256 _numConfirmationsRequired) {
        if (_owners.length == 0) revert InvalidOwner();

        if (
            _numConfirmationsRequired == 0 ||
            _numConfirmationsRequired > _owners.length
        ) {
            revert InvalidRequirement();
        }

        for (uint256 i; i < _owners.length; i++) {
            address owner = _owners[i];

            if (owner == address(0)) revert ZeroAddress();
            if (isOwner[owner]) revert InvalidOwner();

            isOwner[owner] = true;
            owners.push(owner);
        }

        numConfirmationsRequired = _numConfirmationsRequired;
    }

    // ========== RECEIVE ETH ==========

    receive() external payable {
        emit Deposit(msg.sender, msg.value, address(this).balance);
    }

    // ========== SUBMIT TRANSACTION ==========

    function submitTransaction(
        address _to,
        uint256 _value,
        bytes calldata _data
    ) external onlyOwner {
        if (_to == address(0)) revert ZeroAddress();

        uint256 txIndex = transactions.length;

        transactions.push(
            Transaction({
                to: _to,
                value: _value,
                data: _data,
                executed: false,
                numConfirmations: 0
            })
        );

        emit SubmitTransaction(msg.sender, txIndex, _to, _value, _data);
    }

    // ========== CONFIRM TRANSACTION ==========

    function confirmTransaction(
        uint256 _txIndex
    ) external onlyOwner transactionExists(_txIndex) {
        Transaction storage transaction = transactions[_txIndex];

        if (transaction.executed) revert AlreadyExecuted();
        if (isConfirmed[_txIndex][msg.sender]) {
            revert AlreadyConfirmed();
        }

        isConfirmed[_txIndex][msg.sender] = true;
        transaction.numConfirmations++;

        emit ConfirmTransaction(msg.sender, _txIndex);
    }

    // ========== REVOKE CONFIRMATION ==========

    function revokeConfirmation(
        uint256 _txIndex
    ) external onlyOwner transactionExists(_txIndex) {
        Transaction storage transaction = transactions[_txIndex];

        if (transaction.executed) revert AlreadyExecuted();
        if (!isConfirmed[_txIndex][msg.sender]) {
            revert NotConfirmed();
        }

        isConfirmed[_txIndex][msg.sender] = false;
        transaction.numConfirmations--;

        emit RevokeConfirmation(msg.sender, _txIndex);
    }

    // ========== EXECUTE TRANSACTION ==========

    function executeTransaction(
        uint256 _txIndex
    ) external nonReentrant onlyOwner transactionExists(_txIndex) {
        Transaction storage transaction = transactions[_txIndex];

        if (transaction.executed) revert AlreadyExecuted();

        if (transaction.numConfirmations < numConfirmationsRequired) {
            revert InsufficientConfirmations();
        }

        // Effects before external interaction
        transaction.executed = true;

        // Interaction
        (bool success, ) = transaction.to.call{value: transaction.value}(
            transaction.data
        );

        if (!success) revert ExecutionFailed();

        emit ExecuteTransaction(msg.sender, _txIndex);
    }

    // ========== VIEW FUNCTIONS ==========

    function getOwners() external view returns (address[] memory) {
        return owners;
    }

    function getTransactionCount() external view returns (uint256) {
        return transactions.length;
    }

    function getTransaction(
        uint256 _txIndex
    )
        external
        view
        transactionExists(_txIndex)
        returns (
            address to,
            uint256 value,
            bytes memory data,
            bool executed,
            uint256 numConfirmations
        )
    {
        Transaction storage transaction = transactions[_txIndex];

        return (
            transaction.to,
            transaction.value,
            transaction.data,
            transaction.executed,
            transaction.numConfirmations
        );
    }
}
