// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {VPassTestBase} from "./utils/VPassTestBase.sol";
import {EntityRegistry} from "../src/EntityRegistry.sol";

contract EntityRegistryTest is VPassTestBase {
    function test_RegisterGrantsRoleAndStoresData() public view {
        assertTrue(registry.hasRole(registry.WORKSHOP_ROLE(), workshop));
        assertTrue(registry.hasRole(registry.MINTER_ROLE(), dealer));
        assertTrue(registry.hasRole(registry.ARBITER_ROLE(), arbiter));

        EntityRegistry.Entity memory e = registry.entity(workshop);
        assertEq(uint8(e.kind), uint8(EntityRegistry.EntityKind.Workshop));
        assertEq(e.name, "Taller Lopez");
        assertEq(e.taxId, "B87654321");
        assertTrue(registry.isActive(workshop));
        assertFalse(registry.isRevoked(workshop));
    }

    function test_OnlyAdminCanRegister() public {
        bytes32 adminRole = registry.DEFAULT_ADMIN_ROLE();
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, mallory, adminRole)
        );
        vm.prank(mallory);
        registry.registerEntity(mallory, EntityRegistry.EntityKind.Workshop, "Falso", "X");
    }

    function test_RevertWhen_RegisteringTwice() public {
        vm.expectRevert(abi.encodeWithSelector(EntityRegistry.AlreadyRegistered.selector, workshop));
        vm.prank(admin);
        registry.registerEntity(workshop, EntityRegistry.EntityKind.Insurer, "Otra", "Y");
    }

    function test_RevertWhen_KindNoneOrEmptyName() public {
        vm.startPrank(admin);
        vm.expectRevert(EntityRegistry.InvalidKind.selector);
        registry.registerEntity(mallory, EntityRegistry.EntityKind.None, "X", "X");
        vm.expectRevert(EntityRegistry.EmptyName.selector);
        registry.registerEntity(mallory, EntityRegistry.EntityKind.Workshop, "", "X");
        vm.stopPrank();
    }

    function test_RevokeRemovesRoleButKeepsRecord() public {
        vm.prank(admin);
        registry.revokeEntity(workshop, "datos falsos");

        assertFalse(registry.hasRole(registry.WORKSHOP_ROLE(), workshop));
        assertFalse(registry.isActive(workshop));
        assertTrue(registry.isRevoked(workshop));
        assertEq(registry.entity(workshop).name, "Taller Lopez");
    }

    function test_RevertWhen_RevokedEntityReRegisters() public {
        vm.startPrank(admin);
        registry.revokeEntity(workshop, "datos falsos");
        vm.expectRevert(abi.encodeWithSelector(EntityRegistry.AlreadyRegistered.selector, workshop));
        registry.registerEntity(workshop, EntityRegistry.EntityKind.Workshop, "Taller Lopez", "B87654321");
        vm.stopPrank();
    }

    function test_RevertWhen_RevokingTwice() public {
        vm.startPrank(admin);
        registry.revokeEntity(workshop, "x");
        vm.expectRevert(abi.encodeWithSelector(EntityRegistry.NotRegistered.selector, workshop));
        registry.revokeEntity(workshop, "x");
        vm.stopPrank();
    }

    /// @dev Nadie puede saltarse la ficha pública dando un rol de entidad a mano.
    function test_EntityRolesCannotBeGrantedDirectly() public {
        bytes32 role = registry.WORKSHOP_ROLE();
        vm.startPrank(admin);
        vm.expectRevert(abi.encodeWithSelector(EntityRegistry.RoleManagedByRegistry.selector, role));
        registry.grantRole(role, mallory);
        vm.expectRevert(abi.encodeWithSelector(EntityRegistry.RoleManagedByRegistry.selector, role));
        registry.revokeRole(role, workshop);
        vm.stopPrank();

        vm.expectRevert(abi.encodeWithSelector(EntityRegistry.RoleManagedByRegistry.selector, role));
        vm.prank(workshop);
        registry.renounceRole(role, workshop);
    }
}
