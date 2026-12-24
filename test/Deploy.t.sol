// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Deploy} from "../script/Deploy.s.sol";
import {EntityRegistry} from "../src/EntityRegistry.sol";
import {VehiclePassport} from "../src/VehiclePassport.sol";
import {VehicleHistory} from "../src/VehicleHistory.sol";
import {VPassMarketplace} from "../src/VPassMarketplace.sol";

/// @notice Comprueba que el script de despliegue deja todo conectado.
contract DeployScriptTest is Test {
    function test_DeployWiresEverything() public {
        (EntityRegistry registry, VehiclePassport passport, VehicleHistory history, VPassMarketplace market) =
            new Deploy().run();

        assertTrue(passport.hasRole(passport.HISTORY_ROLE(), address(history)));
        assertTrue(passport.hasRole(passport.MARKETPLACE_ROLE(), address(market)));
        assertEq(address(passport.historyHook()), address(history));
        assertEq(address(history.passport()), address(passport));
        assertEq(address(market.registry()), address(registry));
        assertEq(market.feeBps(), 100);
    }
}
