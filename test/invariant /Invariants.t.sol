// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {VPassTestBase} from "../utils/VPassTestBase.sol";
import {VehiclePassport} from "../../src/VehiclePassport.sol";
import {VehicleHistory} from "../../src/VehicleHistory.sol";
import {VPassMarketplace} from "../../src/VPassMarketplace.sol";

/// @dev Actor que el fuzzer usa para llamar al sistema en cualquier orden.
contract Handler is Test {
    VehiclePassport internal passport;
    VehicleHistory internal history;
    VPassMarketplace internal market;
    address internal workshop;
    address internal arbiter;
    uint256 public id;
    address[3] internal actors;

    uint32 public maxKmSeen;
    uint32 public lastKm;
    bool public odometerWentDown;
    address public lastOwner;
    bool public ownerChangedOutsideSettlement;

    constructor(
        VehiclePassport p,
        VehicleHistory h,
        VPassMarketplace m,
        address w,
        address a,
        uint256 id_,
        address[3] memory actors_
    ) {
        passport = p;
        history = h;
        market = m;
        workshop = w;
        arbiter = a;
        id = id_;
        actors = actors_;
        lastKm = p.odometerOf(id_);
        lastOwner = p.ownerOf(id_);
    }

    function addService(uint32 km) external {
        vm.prank(workshop);
        try history.addRecord(id, VehicleHistory.EventType.Service, km, keccak256("doc"), "cid") {} catch {}
        _check(false);
    }

    function list(uint256 price) external {
        price = bound(price, 1, 100 ether);
        vm.prank(passport.ownerOf(id));
        try market.list(id, price, 7, address(0)) {} catch {}
        _check(false);
    }

    function buy(uint256 actorSeed) external {
        address a = actors[actorSeed % 3];
        (,,, uint256 price,,,,,) = market.listings(id);
        vm.deal(a, price);
        vm.prank(a);
        try market.buy{value: price}(id, price) {} catch {}
        _check(false);
    }

    function confirm() external {
        (, address buyer,,,,,,,) = market.listings(id);
        vm.prank(buyer);
        try market.confirmReceipt(id) {} catch {}
        _check(true);
    }

    function dispute(bool bySeller) external {
        (address seller, address buyer,,,,,,,) = market.listings(id);
        vm.prank(bySeller ? seller : buyer);
        try market.openDispute(id) {} catch {}
        _check(false);
    }

    function resolve(bool paySeller) external {
        vm.prank(arbiter);
        try market.resolve(id, paySeller) {} catch {}
        _check(true);
    }

    function warp(uint32 secs) external {
        vm.warp(block.timestamp + bound(secs, 0, 10 days));
    }

    function claim() external {
        (address seller,,,,,,,,) = market.listings(id);
        vm.prank(seller);
        try market.claimAfterTimeout(id) {} catch {}
        _check(true);
    }

    function rogueTransfer(uint256 actorSeed) external {
        address owner = passport.ownerOf(id);
        vm.prank(owner);
        try passport.transferFrom(owner, actors[actorSeed % 3], id) {} catch {}
        _check(false);
    }

    function _check(bool settlementPossible) internal {
        uint32 km = passport.odometerOf(id);
        if (km < lastKm) odometerWentDown = true;
        lastKm = km;
        address owner = passport.ownerOf(id);
        if (owner != lastOwner && !settlementPossible) ownerChangedOutsideSettlement = true;
        lastOwner = owner;
    }
}

contract InvariantsTest is VPassTestBase {
    Handler internal handler;

    function setUp() public override {
        super.setUp();
        uint256 id = _mint(alice, VIN, 45_000);
        handler = new Handler(passport, history, market, workshop, arbiter, id, [alice, bob, mallory]);
        targetContract(address(handler));
    }

    /// @notice El kilometraje guardado nunca baja, pase lo que pase.
    function invariant_OdometerNeverDecreases() public view {
        assertFalse(handler.odometerWentDown());
    }

    /// @notice El dueño solo cambia al liquidar una venta (confirmar, reclamar o resolver).
    function invariant_OwnerOnlyChangesOnSettlement() public view {
        assertFalse(handler.ownerChangedOutsideSettlement());
    }

    /// @notice El contrato siempre tiene ETH suficiente para todo lo que debe.
    function invariant_MarketIsSolvent() public view {
        (address seller, address buyer,, uint256 price,,,,, VPassMarketplace.State s) = market.listings(handler.id());
        uint256 owed = market.pendingWithdrawals(address(0), alice) + market.pendingWithdrawals(address(0), bob)
            + market.pendingWithdrawals(address(0), mallory) + market.pendingWithdrawals(address(0), treasury);
        if (s == VPassMarketplace.State.Funded || s == VPassMarketplace.State.Disputed) owed += price;
        seller;
        buyer;
        assertGe(address(market).balance, owed);
    }
}
