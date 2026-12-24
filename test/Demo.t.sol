// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {VPassTestBase} from "./utils/VPassTestBase.sol";
import {VehiclePassport} from "../src/VehiclePassport.sol";
import {VehicleHistory} from "../src/VehicleHistory.sol";

/// @notice El guion de la demo del diseño, paso a paso, como un único test de integración.
contract DemoScriptTest is VPassTestBase {
    function test_DemoScript() public {
        // 1. El concesionario acuña el pasaporte de un coche con 45.000 km.
        uint256 id = _mint(alice, VIN, 45_000);
        assertEq(passport.odometerOf(id), 45_000);

        // 2. Un taller registra una revisión a 52.000 km; la ficha se actualiza sola.
        vm.warp(block.timestamp + 180 days);
        _service(id, 52_000);
        assertEq(passport.odometerOf(id), 52_000);

        // 3. El momento clave: alguien intenta registrar 30.000 km y se revierte.
        vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerRollback.selector, 52_000, 30_000));
        _service(id, 30_000);

        // 4. La aseguradora registra un siniestro leve.
        vm.prank(insurer);
        history.addRecord(id, VehicleHistory.EventType.Accident, 0, keccak256("peritaje.pdf"), "bafyperitaje");

        // 5. La dueña lo pone a la venta; el comprador consulta el historial y paga al escrow.
        vm.prank(alice);
        market.list(id, 12 ether, 7, address(0));
        VehicleHistory.Record[] memory recs = history.records(id);
        assertEq(recs.length, 2); // revisión + siniestro
        vm.prank(bob);
        market.buy{value: 12 ether}(id, 12 ether);

        // 6. El comprador confirma la entrega: NFT al comprador y dinero al vendedor a la vez.
        vm.prank(bob);
        market.confirmReceipt(id);
        assertEq(passport.ownerOf(id), bob);
        assertEq(market.pendingWithdrawals(address(0), alice), 12 ether - 0.12 ether);
        assertEq(history.recordCount(id), 3); // + cambio de dueño

        // 7. Un transferFrom fuera del marketplace también falla.
        vm.expectRevert(VehiclePassport.TransferRestricted.selector);
        vm.prank(bob);
        passport.transferFrom(bob, mallory, id);
    }
}
