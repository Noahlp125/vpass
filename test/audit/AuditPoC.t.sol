// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {VPassTestBase} from "../utils/VPassTestBase.sol";
import {VehicleHistory} from "../../src/VehicleHistory.sol";
import {VehiclePassport} from "../../src/VehiclePassport.sol";
import {VPassMarketplace} from "../../src/VPassMarketplace.sol";
import {VehicleStatus} from "../../src/interfaces/IVPass.sol";

/// @dev Token ERC-20 que se queda un 10 % en cada transferencia (fee-on-transfer).
contract FeeToken is ERC20 {
    constructor() ERC20("Fee Token", "FEE") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && to != address(0)) {
            uint256 fee = value / 10;
            super._update(from, address(0xdead), fee);
            value -= fee;
        }
        super._update(from, to, value);
    }
}

/// @title Tests de la auditoría, versión 2 (AUDITORIA.md)
/// @notice En la v1 cada test DEMOSTRABA un fallo. En la v2 cada test demuestra que el
///         fallo ya está CORREGIDO: el ataque se intenta y el contrato lo rechaza.
contract AuditPoC is VPassTestBase {
    uint256 internal id;

    function setUp() public override {
        super.setUp();
        id = _mint(alice, VIN, 10_000);
    }

    /// VP-01 corregido: un salto de km imposible se rechaza...
    function test_VP01_Fixed_HugeOdometerJumpRejected() public {
        vm.prank(workshop);
        vm.expectRevert(
            abi.encodeWithSelector(VehicleHistory.OdometerJumpTooHigh.selector, 10_000, 4_000_000_000)
        );
        history.addRecord(id, VehicleHistory.EventType.Service, 4_000_000_000, DOC, CID);

        // ...y la lectura real sigue funcionando
        vm.prank(itv);
        history.addRecord(id, VehicleHistory.EventType.Inspection, 60_000, DOC, CID);
        assertEq(passport.odometerOf(id), 60_000);
    }

    /// VP-01 corregido: si aun así se cuela un error, el admin lo arregla (solo con el coche en disputa).
    function test_VP01_Fixed_AdminCanFixOdometerOnlyWhenDisputed() public {
        vm.prank(workshop);
        history.addRecord(id, VehicleHistory.EventType.Service, 300_000, DOC, CID); // error dentro del límite

        // Sin marcar el coche como Disputed no se puede tocar
        vm.prank(admin);
        vm.expectRevert(abi.encodeWithSelector(VehiclePassport.VehicleNotDisputed.selector, id));
        passport.adminFixOdometer(id, 30_000, "cero de mas");

        vm.startPrank(admin);
        passport.setStatus(id, VehicleStatus.Disputed, "km sospechosos");
        passport.adminFixOdometer(id, 30_000, "cero de mas");
        passport.setStatus(id, VehicleStatus.Active, "corregido");
        vm.stopPrank();
        assertEq(passport.odometerOf(id), 30_000);

        // Un no-admin nunca puede usarlo
        vm.prank(mallory);
        vm.expectRevert();
        passport.adminFixOdometer(id, 1, "x");
    }

    /// VP-02 corregido: un token que no está en la lista de aprobados no se puede usar...
    function test_VP02_Fixed_UnknownTokenRejected() public {
        FeeToken fee = new FeeToken();
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(VPassMarketplace.TokenNotAllowed.selector, address(fee)));
        market.list(id, 1_000e18, 7, address(fee));
    }

    /// VP-02 corregido: ...y aunque el admin lo apruebe por error, la compra se revierte.
    function test_VP02_Fixed_FeeOnTransferDetected() public {
        FeeToken fee = new FeeToken();
        uint256 price = 1_000e18;
        fee.mint(bob, price);
        vm.prank(admin);
        market.setPaymentToken(address(fee), true);

        vm.prank(alice);
        market.list(id, price, 7, address(fee));
        vm.startPrank(bob);
        fee.approve(address(market), price);
        vm.expectRevert(VPassMarketplace.WrongPayment.selector);
        market.buy(id, price);
        vm.stopPrank();
        assertEq(fee.balanceOf(bob), price); // Bob no pierde nada
    }

    /// VP-03 corregido: si el vendedor cambia el precio, la compra al precio viejo se revierte.
    function test_VP03_Fixed_PriceChangeRejected() public {
        eurc.mint(bob, 50_000e6);
        vm.prank(alice);
        market.list(id, 10_000e6, 7, address(eurc));
        vm.prank(bob);
        eurc.approve(address(market), type(uint256).max);

        vm.startPrank(alice);
        market.cancel(id);
        market.list(id, 40_000e6, 7, address(eurc));
        vm.stopPrank();

        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(VPassMarketplace.PriceChanged.selector, 40_000e6, 10_000e6));
        market.buy(id, 10_000e6); // Bob firmó viendo 10.000
        assertEq(eurc.balanceOf(bob), 50_000e6);
    }

    /// VP-04 corregido: si nadie resuelve la disputa en 30 días, el comprador recupera su dinero.
    function test_VP04_Fixed_DisputeTimeoutRefundsBuyer() public {
        vm.prank(alice);
        market.list(id, 1 ether, 7, address(0));
        vm.startPrank(bob);
        market.buy{value: 1 ether}(id, 1 ether);
        market.openDispute(id);
        vm.stopPrank();

        // Antes de tiempo no se puede
        vm.expectRevert();
        market.refundAfterDisputeTimeout(id);

        vm.warp(block.timestamp + 30 days + 1);
        market.refundAfterDisputeTimeout(id); // lo puede llamar cualquiera
        assertEq(market.pendingWithdrawals(address(0), bob), 1 ether);
        assertEq(passport.ownerOf(id), alice);
    }

    /// VP-05 corregido: un árbitro que es parte de la venta no puede resolverla.
    function test_VP05_Fixed_ArbiterCannotJudgeOwnSale() public {
        uint256 id2 = _mint(arbiter, VIN2, 5_000);
        vm.prank(arbiter);
        market.list(id2, 1 ether, 7, address(0));
        vm.startPrank(bob);
        market.buy{value: 1 ether}(id2, 1 ether);
        market.openDispute(id2);
        vm.stopPrank();

        vm.prank(arbiter);
        vm.expectRevert(VPassMarketplace.ArbiterIsParty.selector);
        market.resolve(id2, true);
    }

    /// VP-06 corregido: con el pasaporte en pausa, una venta ya pagada se puede cerrar igualmente.
    function test_VP06_Fixed_SettlementWorksWhilePassportPaused() public {
        vm.prank(alice);
        market.list(id, 1 ether, 7, address(0));
        vm.prank(bob);
        market.buy{value: 1 ether}(id, 1 ether);

        vm.prank(admin);
        passport.pause();
        vm.prank(bob);
        market.confirmReceipt(id);
        assertEq(passport.ownerOf(id), bob);

        // Pero un mint nuevo sigue bloqueado mientras dure la pausa
        vm.prank(dealer);
        vm.expectRevert();
        passport.mint(bob, VIN2, 0, "");
    }

    /// VP-07 (Informativa, sin cambio de código): el admin puede reasignar un coche.
    /// Se mitiga en el despliegue (multisig + timelock), por eso este test sigue igual.
    function test_VP07_AdminCanReassignAnyVehicle() public {
        vm.prank(admin);
        passport.adminReassign(id, mallory, "sin pruebas");
        assertEq(passport.ownerOf(id), mallory);
    }
}
