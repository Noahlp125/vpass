// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC4906} from "@openzeppelin/contracts/interfaces/IERC4906.sol";
import {VPassTestBase} from "./utils/VPassTestBase.sol";
import {VehiclePassport} from "../src/VehiclePassport.sol";
import {EntityRegistry} from "../src/EntityRegistry.sol";
import {VehicleHistory} from "../src/VehicleHistory.sol";
import {VehicleStatus} from "../src/interfaces/IVPass.sol";

contract VehicleHistoryTest is VPassTestBase {
    uint256 internal id;

    function setUp() public override {
        super.setUp();
        id = _mint(alice, VIN, 45_000);
    }

    // ------------------------------------------------------------------ regla de kilometraje

    function test_ServiceUpdatesOdometer() public {
        vm.expectEmit(address(passport));
        emit IERC4906.MetadataUpdate(id);
        _service(id, 52_000);

        assertEq(passport.odometerOf(id), 52_000);
        VehicleHistory.Record memory r = history.recordAt(id, 0);
        assertEq(uint8(r.kind), uint8(VehicleHistory.EventType.Service));
        assertEq(r.odometerKm, 52_000);
        assertEq(r.issuer, workshop);
        assertEq(r.docHash, DOC);
        assertEq(r.docCid, CID);
        assertEq(r.timestamp, block.timestamp);
    }

    /// @notice El momento clave de la demo.
    function test_RevertWhen_OdometerRollback() public {
        _service(id, 52_000);
        vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerRollback.selector, 52_000, 30_000));
        _service(id, 30_000);
        assertEq(passport.odometerOf(id), 52_000);
    }

    function test_RevertWhen_BelowMintReading() public {
        vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerRollback.selector, 45_000, 44_999));
        _service(id, 44_999);
    }

    function test_SameReadingIsAllowed() public {
        _service(id, 52_000);
        _service(id, 52_000);
        assertEq(history.recordCount(id), 2);
    }

    function test_ZeroMeansNoReading() public {
        _service(id, 52_000);
        vm.prank(insurer);
        history.addRecord(id, VehicleHistory.EventType.Accident, 0, DOC, CID);
        assertEq(passport.odometerOf(id), 52_000);
    }

    /// @dev Fuzz: para cualquier par de lecturas, la segunda se acepta solo si no baja.
    function testFuzz_OdometerIsMonotonic(uint32 first, uint32 second) public {
        // v2: la primera lectura respeta el salto máximo (VP-01)
        first = uint32(bound(first, 45_000, 45_000 + history.MAX_KM_JUMP()));
        vm.assume(second != 0);
        _service(id, first);

        if (second < first) {
            vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerRollback.selector, first, second));
            _service(id, second);
            assertEq(passport.odometerOf(id), first);
        } else if (second - first > history.MAX_KM_JUMP()) {
            vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerJumpTooHigh.selector, first, second));
            _service(id, second);
            assertEq(passport.odometerOf(id), first);
        } else {
            _service(id, second);
            assertEq(passport.odometerOf(id), second);
        }
    }

    /// @dev Fuzz: tras una secuencia cualquiera de lecturas, el km guardado es el máximo aceptado.
    function testFuzz_SequenceKeepsMaximum(uint32[8] memory readings) public {
        uint32 maxKm = 45_000;
        for (uint256 i; i < readings.length; ++i) {
            uint32 km = readings[i];
            if (km == 0) continue;
            if (km < maxKm) {
                vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerRollback.selector, maxKm, km));
                _service(id, km);
            } else if (km - maxKm > history.MAX_KM_JUMP()) {
                // v2 (VP-01): un salto imposible se rechaza y no cambia nada
                vm.expectRevert(abi.encodeWithSelector(VehicleHistory.OdometerJumpTooHigh.selector, maxKm, km));
                _service(id, km);
            } else {
                _service(id, km);
                maxKm = km;
            }
            assertEq(passport.odometerOf(id), maxKm);
        }
    }

    // ------------------------------------------------------------------ permisos por tipo de evento

    function test_InspectionByItvSetsDate() public {
        vm.warp(1_750_000_000);
        vm.prank(itv);
        history.addRecord(id, VehicleHistory.EventType.Inspection, 60_000, DOC, CID);
        VehiclePassport.Vehicle memory v = passport.vehicle(id);
        assertEq(v.lastInspection, 1_750_000_000);
        assertEq(v.odometerKm, 60_000);
    }

    function test_RevertWhen_WrongRoleForEvent() public {
        // Un taller no puede registrar una ITV.
        vm.expectRevert(
            abi.encodeWithSelector(
                VehicleHistory.NotAuthorized.selector, workshop, VehicleHistory.EventType.Inspection
            )
        );
        vm.prank(workshop);
        history.addRecord(id, VehicleHistory.EventType.Inspection, 50_000, DOC, CID);

        // Una ITV no puede registrar un siniestro.
        vm.expectRevert(
            abi.encodeWithSelector(VehicleHistory.NotAuthorized.selector, itv, VehicleHistory.EventType.Accident)
        );
        vm.prank(itv);
        history.addRecord(id, VehicleHistory.EventType.Accident, 0, DOC, CID);

        // Y alguien sin rol no puede escribir nada.
        vm.expectRevert(
            abi.encodeWithSelector(VehicleHistory.NotAuthorized.selector, mallory, VehicleHistory.EventType.Service)
        );
        vm.prank(mallory);
        history.addRecord(id, VehicleHistory.EventType.Service, 50_000, DOC, CID);
    }

    function test_RevertWhen_OwnershipChangeOrCorrectionViaAddRecord() public {
        vm.startPrank(workshop);
        vm.expectRevert(
            abi.encodeWithSelector(
                VehicleHistory.UseDedicatedFunction.selector, VehicleHistory.EventType.OwnershipChange
            )
        );
        history.addRecord(id, VehicleHistory.EventType.OwnershipChange, 0, DOC, CID);
        vm.expectRevert(
            abi.encodeWithSelector(VehicleHistory.UseDedicatedFunction.selector, VehicleHistory.EventType.Correction)
        );
        history.addRecord(id, VehicleHistory.EventType.Correction, 0, DOC, CID);
        vm.stopPrank();
    }

    function test_RevertWhen_NoDocument() public {
        vm.expectRevert(VehicleHistory.MissingDocument.selector);
        vm.prank(workshop);
        history.addRecord(id, VehicleHistory.EventType.Service, 50_000, bytes32(0), "");
    }

    function test_RevertWhen_UnknownOrScrappedVehicle() public {
        uint256 unknown = passport.tokenIdOf(VIN2);
        vm.expectRevert(abi.encodeWithSelector(VehicleHistory.UnknownVehicle.selector, unknown));
        _service(unknown, 1);

        vm.prank(admin);
        passport.setStatus(id, VehicleStatus.Scrapped, "baja definitiva");
        vm.expectRevert(
            abi.encodeWithSelector(VehicleHistory.VehicleNotWritable.selector, id, VehicleStatus.Scrapped)
        );
        _service(id, 60_000);
    }

    function test_StolenVehicleStillAcceptsRecords() public {
        vm.prank(admin);
        passport.setStatus(id, VehicleStatus.Stolen, "denuncia");
        vm.prank(insurer);
        history.addRecord(id, VehicleHistory.EventType.Accident, 0, DOC, CID);
        assertEq(history.recordCount(id), 1);
    }

    function test_RevertWhen_LogOwnershipChangeNotFromPassport() public {
        vm.expectRevert(VehicleHistory.OnlyPassport.selector);
        vm.prank(mallory);
        history.logOwnershipChange(id, alice, mallory);
    }

    // ------------------------------------------------------------------ correcciones y revocación

    function test_CorrectionAppendsAndReferences() public {
        _service(id, 52_000);
        bytes32 newDoc = keccak256("factura-corregida.pdf");
        vm.prank(workshop);
        uint256 idx = history.addCorrection(id, 0, newDoc, "bafycorreccion");

        assertEq(idx, 1);
        VehicleHistory.Record memory c = history.recordAt(id, 1);
        assertEq(uint8(c.kind), uint8(VehicleHistory.EventType.Correction));
        assertEq(c.refIndex, 0);
        assertEq(c.docHash, newDoc);
        // El original sigue intacto.
        assertEq(history.recordAt(id, 0).docHash, DOC);
    }

    function test_RevertWhen_CorrectingSomeoneElsesRecord() public {
        _service(id, 52_000);
        vm.prank(admin);
        registry.registerEntity(mallory, EntityRegistry.EntityKind.Workshop, "Otro taller", "B0");
        vm.expectRevert(
            abi.encodeWithSelector(VehicleHistory.NotAuthorized.selector, mallory, VehicleHistory.EventType.Correction)
        );
        vm.prank(mallory);
        history.addCorrection(id, 0, DOC, CID);
    }

    function test_RevertWhen_CorrectionReferenceInvalid() public {
        vm.expectRevert(abi.encodeWithSelector(VehicleHistory.InvalidReference.selector, 0));
        vm.prank(workshop);
        history.addCorrection(id, 0, DOC, CID);
    }

    function test_RevokedIssuerRecordsAreFlaggedNotDeleted() public {
        _service(id, 52_000);
        assertFalse(history.isFromRevokedIssuer(id, 0));

        vm.prank(admin);
        registry.revokeEntity(workshop, "datos falsos");

        assertEq(history.recordCount(id), 1);
        assertTrue(history.isFromRevokedIssuer(id, 0));

        // Y ya no puede escribir ni corregir.
        vm.expectRevert(
            abi.encodeWithSelector(VehicleHistory.NotAuthorized.selector, workshop, VehicleHistory.EventType.Service)
        );
        _service(id, 60_000);
        vm.expectRevert(
            abi.encodeWithSelector(
                VehicleHistory.NotAuthorized.selector, workshop, VehicleHistory.EventType.Correction
            )
        );
        vm.prank(workshop);
        history.addCorrection(id, 0, DOC, CID);
    }
}
