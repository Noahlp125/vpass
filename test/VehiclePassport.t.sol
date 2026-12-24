// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {VPassTestBase} from "./utils/VPassTestBase.sol";
import {VehiclePassport} from "../src/VehiclePassport.sol";
import {VehicleHistory} from "../src/VehicleHistory.sol";
import {VehicleStatus} from "../src/interfaces/IVPass.sol";

contract VehiclePassportTest is VPassTestBase {
    // ------------------------------------------------------------------ acuñado

    function test_MintStoresVehicle() public {
        uint256 id = _mint(alice, VIN, 45_000);

        assertEq(id, uint256(keccak256(bytes(VIN))));
        assertEq(id, passport.tokenIdOf(VIN));
        assertEq(passport.ownerOf(id), alice);
        assertEq(passport.tokenURI(id), URI);

        VehiclePassport.Vehicle memory v = passport.vehicle(id);
        assertEq(v.vin, VIN);
        assertEq(v.odometerKm, 45_000);
        assertEq(v.lastInspection, 0);
        assertEq(v.mintedBy, dealer);
        assertEq(uint8(v.status), uint8(VehicleStatus.Active));
    }

    function test_RevertWhen_MintingSameVinTwice() public {
        uint256 id = _mint(alice, VIN, 45_000);
        vm.expectRevert(abi.encodeWithSelector(VehiclePassport.AlreadyMinted.selector, id));
        _mint(bob, VIN, 0);
    }

    function test_RevertWhen_NotMinter() public {
        vm.expectRevert(abi.encodeWithSelector(VehiclePassport.NotMinter.selector, workshop));
        vm.prank(workshop);
        passport.mint(alice, VIN, 0, URI);
    }

    function test_RevertWhen_MinterRevoked() public {
        vm.prank(admin);
        registry.revokeEntity(dealer, "cierre");
        vm.expectRevert(abi.encodeWithSelector(VehiclePassport.NotMinter.selector, dealer));
        _mint(alice, VIN, 0);
    }

    function test_VinValidation() public view {
        assertTrue(passport.isValidVin(VIN));
        assertTrue(passport.isValidVin(VIN2));
        assertFalse(passport.isValidVin("WVWZZZ1JZXW00000")); // 16 caracteres
        assertFalse(passport.isValidVin("WVWZZZ1JZXW0000011")); // 18 caracteres
        assertFalse(passport.isValidVin("WVWZZZ1JZXW00000I")); // I no permitida
        assertFalse(passport.isValidVin("WVWZZZ1JZXW00000O")); // O no permitida
        assertFalse(passport.isValidVin("WVWZZZ1JZXW00000Q")); // Q no permitida
        assertFalse(passport.isValidVin("wvwzzz1jzxw000001")); // minúsculas
        assertFalse(passport.isValidVin("WVWZZZ1JZXW-00001")); // símbolo
    }

    function test_RevertWhen_InvalidVin() public {
        vm.expectRevert(abi.encodeWithSelector(VehiclePassport.InvalidVin.selector, "ABC"));
        _mint(alice, "ABC", 0);
    }

    function test_SupportsInterfaces() public view {
        assertTrue(passport.supportsInterface(0x80ac58cd)); // ERC-721
        assertTrue(passport.supportsInterface(0x5b5e139f)); // ERC-721 Metadata
        assertTrue(passport.supportsInterface(0x49064906)); // ERC-4906
        assertTrue(passport.supportsInterface(0x7965db0b)); // AccessControl
    }

    // ------------------------------------------------------------------ bloqueo de transferencias

    function test_RevertWhen_TransferFromOutsideMarketplace() public {
        uint256 id = _mint(alice, VIN, 0);
        vm.expectRevert(VehiclePassport.TransferRestricted.selector);
        vm.prank(alice);
        passport.transferFrom(alice, bob, id);
    }

    function test_RevertWhen_SafeTransferFromOutsideMarketplace() public {
        uint256 id = _mint(alice, VIN, 0);
        vm.expectRevert(VehiclePassport.TransferRestricted.selector);
        vm.prank(alice);
        passport.safeTransferFrom(alice, bob, id);
    }

    function test_RevertWhen_ApprovedOperatorTransfers() public {
        uint256 id = _mint(alice, VIN, 0);
        vm.prank(alice);
        passport.approve(mallory, id);
        vm.expectRevert(VehiclePassport.TransferRestricted.selector);
        vm.prank(mallory);
        passport.transferFrom(alice, mallory, id);
    }

    function test_RevertWhen_MarketTransferFromNonMarketplace() public {
        uint256 id = _mint(alice, VIN, 0);
        bytes32 role = passport.MARKETPLACE_ROLE();
        vm.expectRevert(abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, alice, role));
        vm.prank(alice);
        passport.marketTransfer(alice, bob, id);
    }

    function test_AdminReassignLogsOwnershipChange() public {
        uint256 id = _mint(alice, VIN, 45_000);
        vm.prank(admin);
        passport.adminReassign(id, bob, "perdida de wallet, documentacion revisada");

        assertEq(passport.ownerOf(id), bob);
        assertEq(history.recordCount(id), 1);
        VehicleHistory.Record memory r = history.recordAt(id, 0);
        assertEq(uint8(r.kind), uint8(VehicleHistory.EventType.OwnershipChange));
        assertEq(r.odometerKm, 45_000);
        assertEq(r.issuer, address(passport));
    }

    // ------------------------------------------------------------------ estado y pausa

    function test_SetStatusOnlyAdmin() public {
        uint256 id = _mint(alice, VIN, 0);
        vm.expectRevert();
        vm.prank(mallory);
        passport.setStatus(id, VehicleStatus.Stolen, "x");

        vm.prank(admin);
        passport.setStatus(id, VehicleStatus.Stolen, "denuncia 123");
        assertEq(uint8(passport.statusOf(id)), uint8(VehicleStatus.Stolen));
    }

    function test_PauseBlocksMint() public {
        vm.prank(admin);
        passport.pause();
        vm.expectRevert(Pausable.EnforcedPause.selector);
        _mint(alice, VIN, 0);
    }

    function test_RecordUpdateOnlyHistory() public {
        uint256 id = _mint(alice, VIN, 0);
        vm.expectRevert();
        vm.prank(workshop);
        passport.recordUpdate(id, 99_999, true);
    }

    function test_RevertWhen_UnknownVehicle() public {
        vm.expectRevert(abi.encodeWithSelector(VehiclePassport.UnknownVehicle.selector, 42));
        passport.vehicle(42);
    }

    function test_SetTokenUriNeedsMetadataRole() public {
        uint256 id = _mint(alice, VIN, 0);
        vm.expectRevert();
        vm.prank(mallory);
        passport.setTokenURI(id, "ipfs://falso");

        vm.startPrank(admin);
        passport.grantRole(passport.METADATA_ROLE(), admin);
        passport.setTokenURI(id, "ipfs://nuevo");
        vm.stopPrank();
        assertEq(passport.tokenURI(id), "ipfs://nuevo");
    }
}
