// SPDX-License-Identifier: CC0-1.0
pragma solidity ^0.8.24;

/// Minimal ERC-8004-style identity registry: one ERC-721 token per agent id.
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

/// The attacker's 7702 delegate: any call into the EOA reverts (and ETH is swept elsewhere in real life).
contract Sweeper {
    fallback() external payable { revert("swept"); }
}

/// Stands in for an ERC-8373 on-chain anchor: the transaction sender is the anchoring address.
contract Anchor {
    event Anchored(address indexed sender, bytes32 indexed contentAddress, bytes32 kind);
    function anchor(bytes32 contentAddress, bytes32 kind) external {
        emit Anchored(msg.sender, contentAddress, kind);
    }
}
