// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

/// Minimal ERC-721 stand-in for the hostage collection (the test EOA's tokens).
contract Registry721 {
    event Transfer(address indexed from, address indexed to, uint256 indexed id);
    mapping(uint256 => address) public ownerOf;
    address immutable deployer = msg.sender;
    function mint(address to, uint256 id) external {
        require(msg.sender == deployer && ownerOf[id] == address(0));
        ownerOf[id] = to;
        emit Transfer(address(0), to, id);
    }
    function transferFrom(address from, address to, uint256 id) external {
        require(ownerOf[id] == from && msg.sender == from, "not owner");
        ownerOf[id] = to;
        emit Transfer(from, to, id);
    }
}

interface IRescueM { function rescue(address wrap, uint256[] calldata ids) external; }

/// MUTANT of RescueChecker: calls rescue but does not check ownership afterwards.
contract MutantNoCheck {
    function rescueAndCheck(address eoa, address wrap, uint256[] calldata ids, address) external {
        IRescueM(eoa).rescue(wrap, ids);
    }
}
