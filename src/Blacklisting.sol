//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
import "@openzeppelin/contracts/access/Ownable.sol";

contract Blacklisting is Ownable {
    mapping(address => bool) private _blacklisted;

    event Blacklisted(address indexed account);
    event Unblacklisted(address indexed account);

    constructor() Ownable(msg.sender) {
    }   

    function blacklist(address account) external onlyOwner {
        _blacklisted[account] = true;
        emit Blacklisted(account);
    }

    function unblacklist(address account) external onlyOwner {
        delete _blacklisted[account];
        emit Unblacklisted(account);
    }

    function checkBlacklist(address account) external view returns (bool) {
        return _blacklisted[account];
    }
}