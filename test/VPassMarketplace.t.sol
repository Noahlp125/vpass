// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {VPassTestBase} from "./utils/VPassTestBase.sol";
import {VPassMarketplace} from "../src/VPassMarketplace.sol";
import {VehicleHistory} from "../src/VehicleHistory.sol";
import {VehicleStatus} from "../src/interfaces/IVPass.sol";

/// @dev Vendedor-contrato que rechaza ETH: con el patrón pull no puede bloquear la liquidación.
contract RejectingSeller {
    function list(VPassMarketplace m, uint256 id, uint256 price) external {
        m.list(id, price, 7, address(0));
    }

    function withdraw(VPassMarketplace m) external {
        m.withdraw(address(0));
    }

    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return this.onERC721Received.selector;
    }
}

/// @dev Comprador malicioso que intenta reentrar en withdraw al recibir ETH.
contract ReentrantBuyer {
    VPassMarketplace internal m;
    uint256 public reentries;

    constructor(VPassMarketplace m_) {
        m = m_;
    }

    function buy(uint256 id, uint256 price) external {
        m.buy{value: price}(id, price);
    }

    function dispute(uint256 id) external {
        m.openDispute(id);
    }

    function withdraw() external {
        m.withdraw(address(0));
    }

    receive() external payable {
        if (reentries == 0) {
            reentries++;
            try m.withdraw(address(0)) {} catch {}
        }
    }
}

contract VPassMarketplaceTest is VPassTestBase {
    uint256 internal id;
    uint256 internal constant PRICE = 10 ether;

    function setUp() public override {
        super.setUp();
        id = _mint(alice, VIN, 45_000);
    }

    function _list() internal {
        vm.prank(alice);
        market.list(id, PRICE, 7, address(0));
    }

    function _listAndBuy() internal {
        _list();
        vm.prank(bob);
        market.buy{value: PRICE}(id, PRICE);
    }

    function _state() internal view returns (VPassMarketplace.State s) {
        (,,,,,,,, s) = market.listings(id);
    }

    // ------------------------------------------------------------------ camino feliz

    function test_HappyPath_EthEscrow() public {
        _listAndBuy();
        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Funded));
        assertEq(address(market).balance, PRICE);
        assertEq(passport.ownerOf(id), alice); // el NFT no se mueve hasta confirmar

        vm.prank(bob);
        market.confirmReceipt(id);

        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Completed));
        assertEq(passport.ownerOf(id), bob);
        uint256 fee = PRICE / 100;
        assertEq(market.pendingWithdrawals(address(0), alice), PRICE - fee);
        assertEq(market.pendingWithdrawals(address(0), treasury), fee);

        // Se registra el cambio de dueño en el historial.
        VehicleHistory.Record memory r = history.recordAt(id, history.recordCount(id) - 1);
        assertEq(uint8(r.kind), uint8(VehicleHistory.EventType.OwnershipChange));

        uint256 before = alice.balance;
        vm.prank(alice);
        market.withdraw(address(0));
        assertEq(alice.balance - before, PRICE - fee);

        vm.prank(treasury);
        market.withdraw(address(0));
        assertEq(address(market).balance, 0);
    }

    function test_HappyPath_StablecoinEscrow() public {
        uint256 price = 15_000e6; // 15.000 EURC
        eurc.mint(bob, price);

        vm.prank(alice);
        market.list(id, price, 7, address(eurc));

        vm.startPrank(bob);
        eurc.approve(address(market), price);
        market.buy(id, price);
        market.confirmReceipt(id);
        vm.stopPrank();

        assertEq(passport.ownerOf(id), bob);
        vm.prank(alice);
        market.withdraw(address(eurc));
        assertEq(eurc.balanceOf(alice), price - price / 100);
        assertEq(market.pendingWithdrawals(address(eurc), treasury), price / 100);
    }

    function test_NewOwnerCanResell() public {
        _listAndBuy();
        vm.prank(bob);
        market.confirmReceipt(id);

        vm.prank(bob);
        market.list(id, 9 ether, 7, address(0));
        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Listed));
    }

    // ------------------------------------------------------------------ anuncio

    function test_RevertWhen_ListingNotOwned() public {
        vm.expectRevert(VPassMarketplace.NotOwner.selector);
        vm.prank(mallory);
        market.list(id, PRICE, 7, address(0));
    }

    function test_RevertWhen_ListingTwice() public {
        _list();
        vm.expectRevert(VPassMarketplace.AlreadyListed.selector);
        vm.prank(alice);
        market.list(id, PRICE, 7, address(0));
    }

    function test_RevertWhen_InvalidListingParams() public {
        vm.startPrank(alice);
        vm.expectRevert(VPassMarketplace.InvalidPrice.selector);
        market.list(id, 0, 7, address(0));
        vm.expectRevert(VPassMarketplace.InvalidDeliveryDays.selector);
        market.list(id, PRICE, 0, address(0));
        vm.expectRevert(VPassMarketplace.InvalidDeliveryDays.selector);
        market.list(id, PRICE, 61, address(0));
        vm.stopPrank();
    }

    function test_RevertWhen_ListingStolenVehicle() public {
        vm.prank(admin);
        passport.setStatus(id, VehicleStatus.Stolen, "denuncia");
        vm.expectRevert(abi.encodeWithSelector(VPassMarketplace.VehicleNotActive.selector, VehicleStatus.Stolen));
        _list();
    }

    function test_CancelBeforeFunding() public {
        _list();
        vm.prank(alice);
        market.cancel(id);
        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Cancelled));

        // Puede volver a anunciarlo.
        _list();
    }

    function test_RevertWhen_CancelAfterFunding() public {
        _listAndBuy();
        vm.expectRevert(
            abi.encodeWithSelector(VPassMarketplace.InvalidState.selector, VPassMarketplace.State.Funded)
        );
        vm.prank(alice);
        market.cancel(id);
    }

    // ------------------------------------------------------------------ compra

    function test_RevertWhen_WrongPayment() public {
        _list();
        vm.expectRevert(VPassMarketplace.WrongPayment.selector);
        vm.prank(bob);
        market.buy{value: PRICE - 1}(id, PRICE);
    }

    function test_RevertWhen_EthSentForStablecoinListing() public {
        vm.prank(alice);
        market.list(id, 1000e6, 7, address(eurc));
        vm.expectRevert(VPassMarketplace.WrongPayment.selector);
        vm.prank(bob);
        market.buy{value: 1 ether}(id, 1000e6);
    }

    function test_RevertWhen_SellerBuysOwnCar() public {
        _list();
        vm.deal(alice, PRICE);
        vm.expectRevert(VPassMarketplace.SellerCannotBuy.selector);
        vm.prank(alice);
        market.buy{value: PRICE}(id, PRICE);
    }

    function test_RevertWhen_BuyingTwice() public {
        _listAndBuy();
        vm.expectRevert(
            abi.encodeWithSelector(VPassMarketplace.InvalidState.selector, VPassMarketplace.State.Funded)
        );
        vm.prank(mallory);
        market.buy{value: PRICE}(id, PRICE);
    }

    function test_RevertWhen_ConfirmByNonBuyer() public {
        _listAndBuy();
        vm.expectRevert(VPassMarketplace.NotBuyer.selector);
        vm.prank(alice);
        market.confirmReceipt(id);
    }

    // ------------------------------------------------------------------ plazos

    function test_SellerClaimsAfterTimeout() public {
        _listAndBuy();
        vm.warp(block.timestamp + 7 days + 1);
        vm.prank(alice);
        market.claimAfterTimeout(id);
        assertEq(passport.ownerOf(id), bob);
        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Completed));
    }

    function test_RevertWhen_ClaimBeforeTimeout() public {
        _listAndBuy();
        vm.warp(block.timestamp + 7 days);
        vm.expectRevert();
        vm.prank(alice);
        market.claimAfterTimeout(id);
    }

    function test_RevertWhen_DisputeAfterDeadline() public {
        _listAndBuy();
        vm.warp(block.timestamp + 7 days + 1);
        vm.expectRevert();
        vm.prank(bob);
        market.openDispute(id);
    }

    // ------------------------------------------------------------------ disputas

    function test_DisputeRefundsBuyer() public {
        _listAndBuy();
        vm.prank(bob);
        market.openDispute(id);

        vm.prank(arbiter);
        market.resolve(id, false);

        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Refunded));
        assertEq(passport.ownerOf(id), alice);
        assertEq(market.pendingWithdrawals(address(0), bob), PRICE);
        assertEq(market.pendingWithdrawals(address(0), treasury), 0);
    }

    function test_DisputePaysSeller() public {
        _listAndBuy();
        vm.prank(alice);
        market.openDispute(id);

        vm.prank(arbiter);
        market.resolve(id, true);

        assertEq(passport.ownerOf(id), bob);
        assertEq(market.pendingWithdrawals(address(0), alice), PRICE - PRICE / 100);
    }

    function test_RevertWhen_NonArbiterResolves() public {
        _listAndBuy();
        vm.prank(bob);
        market.openDispute(id);
        vm.expectRevert(VPassMarketplace.NotArbiter.selector);
        vm.prank(bob);
        market.resolve(id, false);
    }

    function test_RevertWhen_ThirdPartyOpensDispute() public {
        _listAndBuy();
        vm.expectRevert(VPassMarketplace.NotParty.selector);
        vm.prank(mallory);
        market.openDispute(id);
    }

    function test_RevertWhen_ConfirmDuringDispute() public {
        _listAndBuy();
        vm.prank(alice);
        market.openDispute(id);
        vm.expectRevert(
            abi.encodeWithSelector(VPassMarketplace.InvalidState.selector, VPassMarketplace.State.Disputed)
        );
        vm.prank(bob);
        market.confirmReceipt(id);
    }

    // ------------------------------------------------------------------ casos límite

    /// @dev Si el coche se denuncia como robado durante el escrow, el comprador recupera su dinero.
    function test_RefundWhenVehicleStolenDuringEscrow() public {
        _listAndBuy();
        vm.prank(admin);
        passport.setStatus(id, VehicleStatus.Stolen, "denuncia");

        vm.prank(bob);
        market.confirmReceipt(id);

        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Refunded));
        assertEq(passport.ownerOf(id), alice);
        assertEq(market.pendingWithdrawals(address(0), bob), PRICE);
    }

    function test_RefundWhenOwnerReassignedDuringEscrow() public {
        _listAndBuy();
        vm.prank(admin);
        passport.adminReassign(id, mallory, "orden judicial");

        vm.prank(bob);
        market.confirmReceipt(id);
        assertEq(uint8(_state()), uint8(VPassMarketplace.State.Refunded));
        assertEq(passport.ownerOf(id), mallory);
    }

    function test_FeeFixedAtListingTime() public {
        _list();
        vm.prank(admin);
        market.setFee(500, treasury);

        vm.prank(bob);
        market.buy{value: PRICE}(id, PRICE);
        vm.prank(bob);
        market.confirmReceipt(id);
        assertEq(market.pendingWithdrawals(address(0), treasury), PRICE / 100); // sigue siendo el 1 %
    }

    function test_RevertWhen_FeeTooHigh() public {
        vm.expectRevert(VPassMarketplace.FeeTooHigh.selector);
        vm.prank(admin);
        market.setFee(501, treasury);
    }

    function test_PauseBlocksNewSalesButNotExits() public {
        _listAndBuy();
        vm.prank(admin);
        market.pause();

        vm.expectRevert(Pausable.EnforcedPause.selector);
        vm.prank(alice);
        market.list(id, PRICE, 7, address(0));

        // Una venta ya pagada se puede seguir cerrando y cobrando.
        vm.prank(bob);
        market.confirmReceipt(id);
        vm.prank(alice);
        market.withdraw(address(0));
    }

    function test_RejectingSellerCannotBlockSettlement() public {
        RejectingSeller seller = new RejectingSeller();
        vm.prank(admin);
        passport.adminReassign(id, address(seller), "test");
        seller.list(market, id, PRICE);

        vm.prank(bob);
        market.buy{value: PRICE}(id, PRICE);
        vm.prank(bob);
        market.confirmReceipt(id); // no se bloquea aunque el vendedor rechace ETH
        assertEq(passport.ownerOf(id), bob);

        vm.expectRevert(VPassMarketplace.EthTransferFailed.selector);
        seller.withdraw(market);
    }

    function test_ReentrancyOnWithdrawIsBlocked() public {
        ReentrantBuyer attacker = new ReentrantBuyer(market);
        vm.deal(address(attacker), PRICE);
        _list();
        attacker.buy(id, PRICE);
        attacker.dispute(id);
        vm.prank(arbiter);
        market.resolve(id, false);

        attacker.withdraw();
        assertEq(attacker.reentries(), 1);
        assertEq(address(attacker).balance, PRICE); // cobra una sola vez
        assertEq(address(market).balance, 0);
    }

    function test_RevertWhen_NothingToWithdraw() public {
        vm.expectRevert(VPassMarketplace.NothingToWithdraw.selector);
        vm.prank(mallory);
        market.withdraw(address(0));
    }

    /// @dev Fuzz: vendedor + comisión = precio, siempre, para cualquier precio y comisión válida.
    function testFuzz_FeeSplitConservesValue(uint96 price, uint16 fee) public {
        price = uint96(bound(price, 1, 1_000_000 ether));
        fee = uint16(bound(fee, 0, market.MAX_FEE_BPS()));
        vm.prank(admin);
        market.setFee(fee, treasury);

        vm.prank(alice);
        market.list(id, price, 7, address(0));
        vm.deal(bob, price);
        vm.prank(bob);
        market.buy{value: price}(id, price);
        vm.prank(bob);
        market.confirmReceipt(id);

        uint256 s = market.pendingWithdrawals(address(0), alice);
        uint256 t = market.pendingWithdrawals(address(0), treasury);
        assertEq(s + t, price);
        assertEq(t, (uint256(price) * fee) / 10_000);
    }
}
