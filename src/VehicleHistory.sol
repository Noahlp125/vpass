// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IEntityRegistry, IVehiclePassportCore, IVehicleHistoryHook, VehicleStatus} from "./interfaces/IVPass.sol";

/// @title VehicleHistory
/// @notice Historial de solo añadir de cada vehículo. Los eventos nunca se editan ni se borran:
///         una corrección es un evento nuevo que apunta al que corrige.
/// @dev    Regla clave: el kilometraje solo puede subir. Un evento con una lectura menor que la
///         última registrada se revierte con OdometerRollback(last, attempted).
///         Cada tipo de evento solo lo puede escribir el rol que le corresponde.
contract VehicleHistory is IVehicleHistoryHook {
    bytes32 public constant WORKSHOP_ROLE = keccak256("WORKSHOP_ROLE");
    bytes32 public constant INSPECTOR_ROLE = keccak256("INSPECTOR_ROLE");
    bytes32 public constant INSURER_ROLE = keccak256("INSURER_ROLE");
    /// @notice [Auditoría VP-01] Salto máximo de km entre dos registros. Evita que un error
    ///         (un cero de más) bloquee el cuentakilómetros para siempre.
    uint32 public constant MAX_KM_JUMP = 300_000;

    enum EventType {
        Service, // revisión (taller)
        Repair, // reparación (taller)
        Inspection, // ITV (estación ITV)
        Accident, // siniestro o peritaje (aseguradora)
        OwnershipChange, // cambio de dueño (lo escribe el propio pasaporte)
        Correction // corrección de un evento anterior (su mismo emisor)
    }

    struct Record {
        EventType kind;
        uint32 odometerKm; // 0 = sin lectura de km
        uint64 timestamp;
        address issuer; // entidad verificada que firma el evento
        bytes32 docHash; // hash del PDF (factura, informe ITV, peritaje)
        string docCid; // CID de IPFS (cifrado si es privado)
        uint32 refIndex; // en una Correction, índice del evento corregido; si no, 0
    }

    IEntityRegistry public immutable registry;
    IVehiclePassportCore public immutable passport;

    mapping(uint256 => Record[]) private _records;

    event RecordAdded(
        uint256 indexed tokenId, uint256 indexed index, EventType indexed kind, address issuer, uint32 odometerKm
    );
    event OwnershipLogged(uint256 indexed tokenId, address indexed from, address indexed to);

    error OdometerRollback(uint32 last, uint32 attempted);
    error NotAuthorized(address account, EventType kind);
    error UseDedicatedFunction(EventType kind);
    error UnknownVehicle(uint256 tokenId);
    error VehicleNotWritable(uint256 tokenId, VehicleStatus status);
    error InvalidReference(uint256 refIndex);
    error OnlyPassport();
    error MissingDocument();
    error OdometerJumpTooHigh(uint32 last, uint32 attempted);

    constructor(IEntityRegistry registry_, IVehiclePassportCore passport_) {
        registry = registry_;
        passport = passport_;
    }

    // ---------------------------------------------------------------------
    // Escritura
    // ---------------------------------------------------------------------

    /// @notice Añade un evento al historial de un vehículo.
    /// @param odometerKm Lectura del cuentakilómetros, o 0 si el evento no incluye lectura
    ///                   (p. ej. un siniestro peritado sin acceso al coche).
    function addRecord(uint256 tokenId, EventType kind, uint32 odometerKm, bytes32 docHash, string calldata docCid)
        external
        returns (uint256 index)
    {
        if (kind == EventType.OwnershipChange || kind == EventType.Correction) revert UseDedicatedFunction(kind);
        if (!registry.hasRole(_roleFor(kind), msg.sender)) revert NotAuthorized(msg.sender, kind);
        if (docHash == bytes32(0)) revert MissingDocument();
        _requireWritable(tokenId);

        if (odometerKm != 0) {
            uint32 last = passport.odometerOf(tokenId);
            if (odometerKm < last) revert OdometerRollback(last, odometerKm);
            // [Auditoría VP-01] Un salto imposible (un cero de más) bloquearía el coche para siempre
            if (odometerKm - last > MAX_KM_JUMP) revert OdometerJumpTooHigh(last, odometerKm);
        }

        index = _push(tokenId, kind, odometerKm, docHash, docCid, 0);
        passport.recordUpdate(tokenId, odometerKm, kind == EventType.Inspection);
    }

    /// @notice Corrige un evento anterior sin borrarlo. Solo lo puede hacer el mismo emisor,
    ///         mientras siga siendo una entidad activa con el rol de ese tipo de evento.
    /// @dev    Una corrección no puede bajar el kilometraje: si una lectura era demasiado alta,
    ///         el caso lo resuelve el administrador (estado Disputed) fuera de este contrato.
    function addCorrection(uint256 tokenId, uint256 refIndex, bytes32 docHash, string calldata docCid)
        external
        returns (uint256 index)
    {
        Record[] storage list = _records[tokenId];
        if (refIndex >= list.length) revert InvalidReference(refIndex);
        Record storage original = list[refIndex];
        if (original.kind == EventType.OwnershipChange || original.kind == EventType.Correction) {
            revert InvalidReference(refIndex);
        }
        if (original.issuer != msg.sender || !registry.hasRole(_roleFor(original.kind), msg.sender)) {
            revert NotAuthorized(msg.sender, EventType.Correction);
        }
        if (docHash == bytes32(0)) revert MissingDocument();
        _requireWritable(tokenId);

        // casting to 'uint32' is safe because refIndex < list.length, y un coche no tendrá 2^32 eventos
        // forge-lint: disable-next-line(unsafe-typecast)
        index = _push(tokenId, EventType.Correction, 0, docHash, docCid, uint32(refIndex));
        passport.recordUpdate(tokenId, 0, false); // refresca metadatos
    }

    /// @inheritdoc IVehicleHistoryHook
    /// @dev Lo llama VehiclePassport en cada cambio de dueño (venta o reasignación).
    function logOwnershipChange(uint256 tokenId, address from, address to) external {
        if (msg.sender != address(passport)) revert OnlyPassport();
        _push(tokenId, EventType.OwnershipChange, passport.odometerOf(tokenId), bytes32(0), "", 0);
        emit OwnershipLogged(tokenId, from, to);
    }

    // ---------------------------------------------------------------------
    // Lectura
    // ---------------------------------------------------------------------

    function records(uint256 tokenId) external view returns (Record[] memory) {
        return _records[tokenId];
    }

    function recordCount(uint256 tokenId) external view returns (uint256) {
        return _records[tokenId].length;
    }

    function recordAt(uint256 tokenId, uint256 index) external view returns (Record memory) {
        return _records[tokenId][index];
    }

    /// @notice true si el emisor del evento ya no es una entidad verificada. El evento sigue
    ///         ahí, pero la interfaz lo muestra marcado.
    function isFromRevokedIssuer(uint256 tokenId, uint256 index) external view returns (bool) {
        return registry.isRevoked(_records[tokenId][index].issuer);
    }

    // ---------------------------------------------------------------------
    // Internos
    // ---------------------------------------------------------------------

    function _push(
        uint256 tokenId,
        EventType kind,
        uint32 odometerKm,
        bytes32 docHash,
        string memory docCid,
        uint32 refIndex
    ) private returns (uint256 index) {
        index = _records[tokenId].length;
        _records[tokenId].push(
            Record({
                kind: kind,
                odometerKm: odometerKm,
                timestamp: uint64(block.timestamp),
                issuer: msg.sender,
                docHash: docHash,
                docCid: docCid,
                refIndex: refIndex
            })
        );
        emit RecordAdded(tokenId, index, kind, msg.sender, odometerKm);
    }

    function _requireWritable(uint256 tokenId) private view {
        if (!passport.exists(tokenId)) revert UnknownVehicle(tokenId);
        VehicleStatus status = passport.statusOf(tokenId);
        // Un coche robado o en disputa sigue aceptando eventos (p. ej. el peritaje del robo);
        // uno achatarrado ya no.
        if (status == VehicleStatus.Scrapped) revert VehicleNotWritable(tokenId, status);
    }

    function _roleFor(EventType kind) private pure returns (bytes32) {
        if (kind == EventType.Service || kind == EventType.Repair) return WORKSHOP_ROLE;
        if (kind == EventType.Inspection) return INSPECTOR_ROLE;
        if (kind == EventType.Accident) return INSURER_ROLE;
        revert UseDedicatedFunction(kind);
    }
}
