//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
import "@openzeppelin/contracts/access/Ownable.sol";

// future developments:
// - implement expiration time for modules
// - add support for ERC20 tokens as payment

contract Modules is Ownable {
    mapping(bytes32 => uint256) private modulePrices;
    mapping(address => bytes32[]) private userModulesEnabled;

    event ModulePurchased(address indexed buyer, string moduleName, uint256 price);

    constructor() Ownable(msg.sender) {
        // Initialize modules if needed
    }

    function addModule(string calldata moduleName, uint256 price) external onlyOwner {
        // Logic to add a new module with its price
        bytes32 moduleHash = keccak256(abi.encodePacked(moduleName));
        modulePrices[moduleHash] = price;
    }
    function removeModule(string calldata moduleName) external onlyOwner {
        // Logic to remove a module
        bytes32 moduleHash = keccak256(abi.encodePacked(moduleName));
        delete modulePrices[moduleHash];
    }
    function updateModulePrice(string calldata moduleName, uint256 newPrice) external onlyOwner {
        // Logic to update the price of an existing module
        bytes32 moduleHash = keccak256(abi.encodePacked(moduleName));
        require(modulePrices[moduleHash] != 0, "Module does not exist");
        modulePrices[moduleHash] = newPrice;
    }

    function buyModule(string calldata moduleName) external payable {
        // Logic to handle module purchase
        bytes32 moduleHash = keccak256(abi.encodePacked(moduleName));
        uint256 price = modulePrices[moduleHash];
        require(price > 0, "Module does not exist");
        require(msg.value >= price, "Insufficient payment");
        userModulesEnabled[msg.sender].push(moduleHash);
        emit ModulePurchased(msg.sender, moduleName, price);
    }

    function withdraw() external onlyOwner {
        // Logic to allow the owner to withdraw funds from module purchases
        (bool success, ) = msg.sender.call{value: address(this).balance}("");
        require(success, "Transfer failed");
    }
    
    }
