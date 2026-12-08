// SPDX-License-Identifier: CC0-1.0
pragma solidity 0.8.24;

// Independent EVM-side replay of escrow-composition-profile §4.1/§4.2 (agent-ercs#26 @4222e867): the escrow's own
// computation of actionId, the EIP-712 digest via abi.encode, and ecrecover on the three published signatures,
// with the low-s / v checks an OpenZeppelin-style ECDSA.recover applies. No forge-std: a failed check reverts.
contract EscrowVerdictSigTest {
    bytes32 constant TYPEHASH = keccak256("EscrowVerdict(bytes32 actionId,bytes32 policyHash,bytes32 evidenceRoot,address verifier,uint8 verdict,uint64 revision,uint64 issuedAt,uint64 expiresAt)");
    address constant ESCROW = 0x1111111111111111111111111111111111111111;
    address constant VERIFIER = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;
    bytes32 constant POLICY = 0xdcdb689e91bc7d5fb5b93a2b9718623f035bb3067314b9ed5534da415dfb0a88;
    bytes32 constant EVIDENCE = 0xaa45883f253748cb44fdb3d0937f72cabfad5b7865a7668172943a3f73f8032d;
    uint256 constant HALF_N = 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0;

    function _actionId() internal pure returns (bytes32) {
        return keccak256(abi.encode(uint256(1), ESCROW, bytes32(uint256(7)), address(0x2222222222222222222222222222222222222222),
            address(0x3333333333333333333333333333333333333333), address(0x4444444444444444444444444444444444444444), uint256(1000000000)));
    }
    function _domain() internal pure returns (bytes32) {
        return keccak256(abi.encode(keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
            keccak256("EscrowPreExecutionVerdict"), keccak256("0.3"), uint256(1), ESCROW));
    }
    function _digest(uint8 verdict, uint64 rev, uint64 issuedAt, uint64 expiresAt) internal pure returns (bytes32) {
        return _digestFor(VERIFIER, verdict, rev, issuedAt, expiresAt);
    }
    function _digestFor(address verifier, uint8 verdict, uint64 rev, uint64 issuedAt, uint64 expiresAt) internal pure returns (bytes32) {
        bytes32 sh = keccak256(abi.encode(TYPEHASH, _actionId(), POLICY, EVIDENCE, verifier, verdict, rev, issuedAt, expiresAt));
        return keccak256(abi.encodePacked("\x19\x01", _domain(), sh));
    }
    function _recover(bytes32 d, bytes memory sig) internal pure returns (address) {
        require(sig.length == 65, "length");
        bytes32 r; bytes32 s; uint8 v;
        assembly { r := mload(add(sig, 32)) s := mload(add(sig, 64)) v := byte(0, mload(add(sig, 96))) }
        require(uint256(s) <= HALF_N, "high-s");
        require(v == 27 || v == 28, "v");
        return ecrecover(d, v, r, s);
    }

    function test_actionId_and_domain_match_4_1() public pure {
        require(_actionId() == 0x4ee6139cecbdeb4ba4339204809d36b7789f59005adcf4a81af2f89f6a02d25b, "actionId");
        require(_domain() == 0x3f172de369fe2d368d8e53eb257ca6e80239d0b9a6baf4ce2257b0e52509ad47, "domainSeparator");
        // §4.1's example verifier is 0x5555…; §4.2 signs with the Anvil #1 address, so step A's digest differs from §4.1's
        require(_digestFor(0x5555555555555555555555555555555555555555, 1, 1, 1796600000, 1796686400) == 0x5801fd4413973b7654663b44579f08a14260e2fb819c37870ce9022062aff214, "4.1 digest");
    }
    function test_stepA_ALLOW_rev1() public pure {
        bytes32 d = _digest(1, 1, 1796600000, 1796686400);
        require(d == 0x311d08cbf5f94fbe20bc1e758e811775a1c8a8a6bda5ca3a4e8e5a80dac2ab01, "digest A");
        require(_recover(d, hex"206738b50deb22d89b8d710580fb54d2112c1bb719b349c878ad121473dfa38800d99b012af7a528c0fefafdb978b6efa31baddc580fbc04efbaaa529ecf0b461b") == VERIFIER, "signer A");
    }
    function test_stepB_ALLOW_rev2_expired() public pure {
        bytes32 d = _digest(1, 2, 1796610000, 1796640000);
        require(d == 0x40bb7904113d9d1ed74f2dd4d3a7083ed5b116b146b2713892465f63319b0bf6, "digest B");
        require(_recover(d, hex"18ea79f3f19822eb86414c915b2ef559cee7527844b946e6e7496463f2c17238579f80eda4bca09b2971d3b539e789f58f709f4f262ea8de0fbb46cae43101ec1b") == VERIFIER, "signer B");
    }
    function test_stepC_DENY_rev2_expired() public pure {
        bytes32 d = _digest(2, 2, 1796620000, 1796645000);
        require(d == 0x7188252eb1977286a3bb3e2c8e8546cd5c9877388453800f30ce96e0e4ba6954, "digest C");
        require(_recover(d, hex"39ef31348350dc29ad6834dc1d57a81f72051d9a277ac98bf0aa9b610d53707a5debe26a3f9662e07ee4684eb4eb0eccea864eafcd0646474255314869dc8f831b") == VERIFIER, "signer C");
    }
    // negative control: the same signature over a digest with one field changed must not recover the verifier
    function test_negative_changed_field_does_not_recover() public pure {
        bytes32 d = _digest(1, 1, 1796600000, 1796686401);   // expiresAt + 1
        require(_recover(d, hex"206738b50deb22d89b8d710580fb54d2112c1bb719b349c878ad121473dfa38800d99b012af7a528c0fefafdb978b6efa31baddc580fbc04efbaaa529ecf0b461b") != VERIFIER, "changed field still recovers");
    }
    // negative control for the §4.2 text: recovering over the EIP-191-prefixed digest (personal_sign /
    // eth_account recover_message) must NOT return the verifier, so an implementation that prefixes rejects the vectors
    function test_negative_eip191_prefixed_does_not_recover() public pure {
        bytes32 d = _digest(1, 1, 1796600000, 1796686400);
        bytes32 p = keccak256(abi.encodePacked("\x19Ethereum Signed Message:\n32", d));
        require(_recover(p, hex"206738b50deb22d89b8d710580fb54d2112c1bb719b349c878ad121473dfa38800d99b012af7a528c0fefafdb978b6efa31baddc580fbc04efbaaa529ecf0b461b") != VERIFIER, "prefixed digest recovers the verifier");
    }
}
