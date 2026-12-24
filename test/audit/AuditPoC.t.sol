// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {VPassTestBase} from "../utils/VPassTestBase.sol";
import {EntityRegistry} from "../../src/EntityRegistry.sol";
import {VehicleHistory} from "../../src/VehicleHistory.sol";
import {VehiclePassport} from "../../src/VehiclePassport.sol";
import {VPassMarketplace} from "../../src/VPassMarketplace.sol";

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

/// @title Pruebas de concepto de la auditoría (AUDITORIA.md)
/// @notice Cada test DEMUESTRA un hallazgo: pasa en verde porque el problema existe.
///         Cuando se corrija el contrato, el test correspondiente debería cambiarse.
contract AuditPoC is VPassTestBase {
    uint256 internal id;

    function setUp() public override {
        super.setUp();
        id = _mint(alice, VIN, 10_000);
    }

    /// VP-01 (Media): un solo registro con km exagerados bloquea el cuentakilómetros para siempre.
    function test_VP01_OdometerLockedByTypo() public {
        // El taller se equivoca y teclea un cero de más (o lo hace a propósito)
        vm.prank(workshop);
        history.addRecord(id, VehicleHistory.EventType.Service, 4_000_000_000, DOC, CID);

        // A partir de aquí, NINGUNA lectura real se puede registrar
        vm.prank(itv);
        vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerRollback.selector, 4_000_000_000, 60_000));
        history.addRecord(id, VehicleHistory.EventType.Inspection, 60_000, DOC, CID);

        // Revocar al taller no arregla el dato: el km sigue bloqueado
        vm.prank(admin);
        registry.revokeEntity(workshop, "km falsos");
        assertEq(passport.odometerOf(id), 4_000_000_000);
    }

    /// VP-02 (Media, solo ERC-20): un token con comisión deja el escrow sin fondos suficientes.
    function test_VP02_FeeOnTransferTokenInsolvency() public {
        FeeToken fee = new FeeToken();
        uint256 price = 1_000e18;
        fee.mint(bob, price);

        vm.prank(alice);
        market.list(id, price, 7, address(fee));
        vm.startPrank(bob);
        fee.approve(address(market), price);
        market.buy(id);
        market.confirmReceipt(id);
        vm.stopPrank();

        // El contrato cree que debe 1.000, pero solo recibió 900
        uint256 debe = market.pendingWithdrawals(address(fee), alice) + market.pendingWithdrawals(address(fee), treasury);
        assertEq(debe, price);
        assertEq(fee.balanceOf(address(market)), 900e18);
        // La vendedora no puede cobrar lo que se le apuntó
        vm.prank(alice);
        vm.expectRevert();
        market.withdraw(address(fee));
    }

    /// VP-03 (Media, solo ERC-20): el vendedor sube el precio justo antes de la compra (front-running).
    function test_VP03_PriceChangeFrontRunWithErc20() public {
        eurc.mint(bob, 50_000e6);
        vm.prank(alice);
        market.list(id, 10_000e6, 7, address(eurc));

        // Bob aprueba "de más" (algo muy común: approve infinito)
        vm.prank(bob);
        eurc.approve(address(market), type(uint256).max);

        // Alice ve la compra de Bob en la mempool: cancela y vuelve a anunciar por 4 veces más
        vm.startPrank(alice);
        market.cancel(id);
        market.list(id, 40_000e6, 7, address(eurc));
        vm.stopPrank();

        // La transacción de Bob se ejecuta igual y paga 40.000 en vez de 10.000
        vm.prank(bob);
        market.buy(id);
        assertEq(eurc.balanceOf(bob), 10_000e6);
    }

    /// VP-04 (Baja): una disputa sin árbitro deja el dinero bloqueado sin plazo.
    function test_VP04_DisputeWithoutTimeoutLocksFunds() public {
        vm.prank(alice);
        market.list(id, 1 ether, 7, address(0));
        vm.startPrank(bob);
        market.buy{value: 1 ether}(id);
        market.openDispute(id);
        vm.stopPrank();

        vm.warp(block.timestamp + 365 days);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(VPassMarketplace.InvalidState.selector, VPassMarketplace.State.Disputed));
        market.claimAfterTimeout(id);
        assertEq(address(market).balance, 1 ether); // sigue dentro un año después
    }

    /// VP-05 (Baja): un árbitro que es parte de la venta puede resolver su propia disputa.
    function test_VP05_ArbiterCanJudgeOwnSale() public {
        uint256 id2 = _mint(arbiter, VIN2, 5_000); // el árbitro también vende un coche
        vm.prank(arbiter);
        market.list(id2, 1 ether, 7, address(0));
        vm.startPrank(bob);
        market.buy{value: 1 ether}(id2);
        market.openDispute(id2);
        vm.stopPrank();

        vm.prank(arbiter);
        market.resolve(id2, true); // se da la razón a sí mismo
        assertEq(market.pendingWithdrawals(address(0), arbiter), 0.99 ether);
    }

    /// VP-06 (Baja): pausar el pasaporte también bloquea cerrar ventas ya pagadas.
    function test_VP06_PassportPauseBlocksSettlement() public {
        vm.prank(alice);
        market.list(id, 1 ether, 7, address(0));
        vm.prank(bob);
        market.buy{value: 1 ether}(id);

        vm.prank(admin);
        passport.pause();
        vm.prank(bob);
        vm.expectRevert(); // EnforcedPause desde VehiclePassport._update
        market.confirmReceipt(id);
    }

    /// VP-07 (Informativa / centralización): el admin puede mover cualquier coche sin el dueño.
    function test_VP07_AdminCanReassignAnyVehicle() public {
        vm.prank(admin);
        passport.adminReassign(id, mallory, "sin pruebas");
        assertEq(passport.ownerOf(id), mallory);
    }
}
