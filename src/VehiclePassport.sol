// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {IEntityRegistry, IVehicleHistoryHook, VehicleStatus} from "./interfaces/IVPass.sol";

/// @title VehiclePassport
/// @notice Pasaporte digital del vehículo: un NFT ERC-721 por coche, ligado a su VIN.
///         Guarda el estado actual (km, última ITV, estado) y bloquea las transferencias
///         que no pasen por el marketplace con escrow o por una reasignación del administrador.
/// @dev    - tokenId = uint256(keccak256(vin)): imposible acuñar dos pasaportes para el mismo coche.
///         - Solo VehicleHistory (HISTORY_ROLE) actualiza km y fecha de ITV.
///         - Solo VPassMarketplace (MARKETPLACE_ROLE) cambia el dueño en una venta.
///         - Cada cambio de estado emite MetadataUpdate (ERC-4906) para que wallets y
///           exploradores refresquen la ficha.
contract VehiclePassport is ERC721URIStorage, AccessControl, Pausable {
    /// @dev Mismo valor que en EntityRegistry: el rol se consulta allí.
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    /// @dev Roles locales que se conceden a los otros contratos del sistema.
    bytes32 public constant HISTORY_ROLE = keccak256("HISTORY_ROLE");
    bytes32 public constant MARKETPLACE_ROLE = keccak256("MARKETPLACE_ROLE");
    bytes32 public constant METADATA_ROLE = keccak256("METADATA_ROLE");

    struct Vehicle {
        string vin; // 17 caracteres, ISO 3779
        uint32 odometerKm; // última lectura válida
        uint64 lastInspection; // timestamp de la última ITV registrada (0 si ninguna)
        uint64 mintedAt;
        address mintedBy; // concesionario o fabricante que lo dio de alta
        VehicleStatus status;
    }

    IEntityRegistry public immutable registry;
    IVehicleHistoryHook public historyHook;

    mapping(uint256 => Vehicle) private _vehicles;

    /// @dev Se activa solo dentro de marketTransfer/adminReassign; cualquier otra
    ///      transferencia (transferFrom, safeTransferFrom) se revierte en _update.
    bool private _controlledTransfer;

    event PassportMinted(uint256 indexed tokenId, string vin, address indexed owner, uint32 odometerKm);
    event VehicleUpdated(uint256 indexed tokenId, uint32 odometerKm, uint64 lastInspection);
    event StatusChanged(uint256 indexed tokenId, VehicleStatus status, string reason);
    event AdminReassigned(uint256 indexed tokenId, address indexed from, address indexed to, string reason);
    event HistoryHookSet(address indexed hook);
    event OdometerFixed(uint256 indexed tokenId, uint32 oldKm, uint32 newKm, string reason);

    error NotMinter(address account);
    error InvalidVin(string vin);
    error AlreadyMinted(uint256 tokenId);
    error UnknownVehicle(uint256 tokenId);
    error TransferRestricted();
    error BurnDisabled();
    error VehicleNotActive(uint256 tokenId, VehicleStatus status);
    error OdometerRollback(uint32 last, uint32 attempted);
    error ZeroAddress();
    error VehicleNotDisputed(uint256 tokenId);

    constructor(address admin, IEntityRegistry registry_) ERC721("VPass Vehicle Passport", "VPASS") {
        if (admin == address(0) || address(registry_) == address(0)) revert ZeroAddress();
        registry = registry_;
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    // ---------------------------------------------------------------------
    // Acuñado
    // ---------------------------------------------------------------------

    /// @notice Crea el pasaporte de un coche. Solo concesionarios o fabricantes verificados.
    /// @param owner Dueño inicial (wallet del comprador del coche nuevo, o del propio concesionario).
    /// @param vin   Número de bastidor, 17 caracteres en mayúsculas sin I, O ni Q.
    /// @param km    Kilometraje en el momento del alta.
    /// @param uri   URI de los metadatos (IPFS o endpoint dinámico).
    function mint(address owner, string calldata vin, uint32 km, string calldata uri)
        external
        whenNotPaused
        returns (uint256 tokenId)
    {
        if (!registry.hasRole(MINTER_ROLE, msg.sender)) revert NotMinter(msg.sender);
        if (!isValidVin(vin)) revert InvalidVin(vin);

        tokenId = tokenIdOf(vin);
        if (_ownerOf(tokenId) != address(0)) revert AlreadyMinted(tokenId);

        _vehicles[tokenId] = Vehicle({
            vin: vin,
            odometerKm: km,
            lastInspection: 0,
            mintedAt: uint64(block.timestamp),
            mintedBy: msg.sender,
            status: VehicleStatus.Active
        });

        _safeMint(owner, tokenId);
        _setTokenURI(tokenId, uri);

        emit PassportMinted(tokenId, vin, owner, km);
    }

    // ---------------------------------------------------------------------
    // Actualizaciones desde los otros contratos
    // ---------------------------------------------------------------------

    /// @notice Lo llama VehicleHistory al añadir un evento. km = 0 significa "sin lectura".
    /// @dev VehicleHistory ya comprueba la regla de km; aquí se repite como defensa en profundidad.
    function recordUpdate(uint256 tokenId, uint32 odometerKm, bool isInspection)
        external
        onlyRole(HISTORY_ROLE)
        whenNotPaused
    {
        Vehicle storage v = _existing(tokenId);
        if (odometerKm != 0) {
            if (odometerKm < v.odometerKm) revert OdometerRollback(v.odometerKm, odometerKm);
            v.odometerKm = odometerKm;
        }
        if (isInspection) v.lastInspection = uint64(block.timestamp);

        emit VehicleUpdated(tokenId, v.odometerKm, v.lastInspection);
        emit MetadataUpdate(tokenId);
    }

    /// @notice Lo llama VPassMarketplace al liquidar una venta con escrow.
    function marketTransfer(address from, address to, uint256 tokenId) external onlyRole(MARKETPLACE_ROLE) {
        Vehicle storage v = _existing(tokenId);
        if (v.status != VehicleStatus.Active) revert VehicleNotActive(tokenId, v.status);
        _transferControlled(from, to, tokenId);
    }

    // ---------------------------------------------------------------------
    // Administración
    // ---------------------------------------------------------------------

    /// @notice Cambia el estado (robado, achatarrado, en disputa legal...). Solo un coche
    ///         Active se puede vender o recibir nuevos eventos de taller.
    function setStatus(uint256 tokenId, VehicleStatus status, string calldata reason)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        _existing(tokenId).status = status;
        emit StatusChanged(tokenId, status, reason);
        emit MetadataUpdate(tokenId);
    }

    /// @notice Traspaso validado fuera del marketplace (p. ej. pérdida de la wallet, herencia),
    ///         con la documentación revisada fuera de la cadena.
    function adminReassign(uint256 tokenId, address to, string calldata reason)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        address from = ownerOf(tokenId);
        _transferControlled(from, to, tokenId);
        emit AdminReassigned(tokenId, from, to, reason);
    }

    /// @notice [Auditoría VP-01] Corrige un kilometraje imposible (p. ej. un cero de más).
    /// @dev Solo con el coche en estado Disputed, para que antes quede marcado en público, y
    ///      siempre con un motivo que queda en el evento OdometerFixed.
    function adminFixOdometer(uint256 tokenId, uint32 km, string calldata reason)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        Vehicle storage v = _existing(tokenId);
        if (v.status != VehicleStatus.Disputed) revert VehicleNotDisputed(tokenId);
        emit OdometerFixed(tokenId, v.odometerKm, km, reason);
        v.odometerKm = km;
        emit MetadataUpdate(tokenId);
    }

    function setTokenURI(uint256 tokenId, string calldata uri) external onlyRole(METADATA_ROLE) {
        _existing(tokenId);
        _setTokenURI(tokenId, uri); // emite MetadataUpdate
    }

    /// @notice Contrato que recibe el aviso de cada cambio de dueño (VehicleHistory).
    function setHistoryHook(IVehicleHistoryHook hook) external onlyRole(DEFAULT_ADMIN_ROLE) {
        historyHook = hook;
        emit HistoryHookSet(address(hook));
    }

    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    // ---------------------------------------------------------------------
    // Lectura
    // ---------------------------------------------------------------------

    function tokenIdOf(string calldata vin) public pure returns (uint256) {
        return uint256(keccak256(bytes(vin)));
    }

    function vehicle(uint256 tokenId) external view returns (Vehicle memory) {
        return _existing(tokenId);
    }

    function exists(uint256 tokenId) external view returns (bool) {
        return _ownerOf(tokenId) != address(0);
    }

    function statusOf(uint256 tokenId) external view returns (VehicleStatus) {
        return _existing(tokenId).status;
    }

    function odometerOf(uint256 tokenId) external view returns (uint32) {
        return _existing(tokenId).odometerKm;
    }

    /// @notice VIN válido según ISO 3779: 17 caracteres de [0-9A-Z] sin I, O ni Q.
    /// @dev No comprueba el dígito de control (posición 9), que solo es obligatorio en Norteamérica.
    function isValidVin(string calldata vin) public pure returns (bool) {
        bytes calldata b = bytes(vin);
        if (b.length != 17) return false;
        for (uint256 i; i < 17; ++i) {
            bytes1 c = b[i];
            bool digit = c >= "0" && c <= "9";
            bool upper = c >= "A" && c <= "Z" && c != "I" && c != "O" && c != "Q";
            if (!digit && !upper) return false;
        }
        return true;
    }

    // ---------------------------------------------------------------------
    // Internos
    // ---------------------------------------------------------------------

    function _transferControlled(address from, address to, uint256 tokenId) private {
        _controlledTransfer = true;
        _transfer(from, to, tokenId);
        _controlledTransfer = false;
    }

    /// @dev Punto único por el que pasa todo movimiento de un ERC-721 en OpenZeppelin 5.
    function _update(address to, uint256 tokenId, address auth) internal override returns (address from) {
        if (to == address(0)) revert BurnDisabled();
        bool isTransfer = _ownerOf(tokenId) != address(0);
        if (isTransfer && !_controlledTransfer) revert TransferRestricted();
        // [Auditoría VP-06] La pausa no bloquea cerrar ventas ya pagadas (transferencias controladas).
        // El mint ya tiene su propio whenNotPaused.
        if (!_controlledTransfer) _requireNotPaused();

        from = super._update(to, tokenId, auth);

        if (isTransfer && address(historyHook) != address(0)) {
            historyHook.logOwnershipChange(tokenId, from, to);
        }
    }

    function _existing(uint256 tokenId) private view returns (Vehicle storage v) {
        if (_ownerOf(tokenId) == address(0)) revert UnknownVehicle(tokenId);
        v = _vehicles[tokenId];
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721URIStorage, AccessControl)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
