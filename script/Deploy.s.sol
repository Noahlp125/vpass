// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {EntityRegistry} from "../src/EntityRegistry.sol";
import {VehiclePassport} from "../src/VehiclePassport.sol";
import {VehicleHistory} from "../src/VehicleHistory.sol";
import {VPassMarketplace} from "../src/VPassMarketplace.sol";
import {IEntityRegistry, IVehiclePassportCore, IVehicleHistoryHook} from "../src/interfaces/IVPass.sol";

/// @notice Despliega los cuatro contratos de VPass y los conecta entre sí.
/// @dev    Uso (Sepolia):
///         forge script script/Deploy.s.sol --rpc-url sepolia --account vpass-deployer --broadcast --verify
///         La cuenta que despliega queda como administradora de todo.
contract Deploy is Script {
    uint16 internal constant FEE_BPS = 100; // 1 % de comisión

    function run()
        external
        returns (EntityRegistry registry, VehiclePassport passport, VehicleHistory history, VPassMarketplace market)
    {
        vm.startBroadcast();
        // La cuenta que firma las transacciones (la de --account) será la administradora.
        (, address admin,) = vm.readCallers();

        // 1. Desplegar
        registry = new EntityRegistry(admin);
        passport = new VehiclePassport(admin, IEntityRegistry(address(registry)));
        history = new VehicleHistory(IEntityRegistry(address(registry)), IVehiclePassportCore(address(passport)));
        market = new VPassMarketplace(
            admin, IEntityRegistry(address(registry)), IVehiclePassportCore(address(passport)), FEE_BPS, admin
        );

        // 2. Conectar
        passport.grantRole(passport.HISTORY_ROLE(), address(history));
        passport.grantRole(passport.MARKETPLACE_ROLE(), address(market));
        passport.setHistoryHook(IVehicleHistoryHook(address(history)));

        vm.stopBroadcast();

        console.log("EntityRegistry:  ", address(registry));
        console.log("VehiclePassport: ", address(passport));
        console.log("VehicleHistory:  ", address(history));
        console.log("VPassMarketplace:", address(market));
    }
}
