// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/// @title EntityRegistry
/// @notice Registro de las entidades verificadas de VPass (concesionarios, talleres, ITV,
///         aseguradoras) y de los árbitros del escrow. Es la única fuente de verdad sobre
///         quién puede escribir en el sistema: los demás contratos le preguntan con hasRole().
/// @dev Una entidad revocada pierde su rol, pero su ficha se conserva con la fecha de baja,
///      para que sus eventos antiguos puedan marcarse como "de emisor revocado" sin borrarse.
contract EntityRegistry is AccessControl {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE"); // fabricante o concesionario
    bytes32 public constant WORKSHOP_ROLE = keccak256("WORKSHOP_ROLE"); // taller
    bytes32 public constant INSPECTOR_ROLE = keccak256("INSPECTOR_ROLE"); // estación ITV
    bytes32 public constant INSURER_ROLE = keccak256("INSURER_ROLE"); // aseguradora
    bytes32 public constant ARBITER_ROLE = keccak256("ARBITER_ROLE"); // árbitro de disputas

    enum EntityKind {
        None,
        Dealer,
        Workshop,
        Inspector,
        Insurer,
        Arbiter
    }

    struct Entity {
        EntityKind kind;
        string name; // nombre comercial público
        string taxId; // CIF de la empresa (dato público de una persona jurídica)
        uint64 registeredAt;
        uint64 revokedAt; // 0 mientras está activa
    }

    mapping(address => Entity) private _entities;

    event EntityRegistered(address indexed account, EntityKind indexed kind, string name, string taxId);
    event EntityRevoked(address indexed account, EntityKind indexed kind, string reason);

    error InvalidKind();
    error InvalidAccount();
    error AlreadyRegistered(address account);
    error NotRegistered(address account);
    error EmptyName();
    error RoleManagedByRegistry(bytes32 role);

    constructor(address admin) {
        if (admin == address(0)) revert InvalidAccount();
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    // ---------------------------------------------------------------------
    // Alta y baja
    // ---------------------------------------------------------------------

    /// @notice Da de alta una entidad verificada y le concede el rol que corresponde a su tipo.
    /// @dev Una dirección revocada no puede volver a registrarse: si la entidad vuelve, usa otra
    ///      dirección, para que la marca de "emisor revocado" de sus eventos antiguos no cambie.
    function registerEntity(address account, EntityKind kind, string calldata name, string calldata taxId)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        if (account == address(0)) revert InvalidAccount();
        if (kind == EntityKind.None) revert InvalidKind();
        if (bytes(name).length == 0) revert EmptyName();
        if (_entities[account].kind != EntityKind.None) revert AlreadyRegistered(account);

        _entities[account] = Entity({
            kind: kind,
            name: name,
            taxId: taxId,
            registeredAt: uint64(block.timestamp),
            revokedAt: 0
        });
        _grantRole(roleOf(kind), account);

        emit EntityRegistered(account, kind, name, taxId);
    }

    /// @notice Da de baja una entidad (p. ej. por registrar datos falsos). Pierde el rol; su ficha
    ///         y sus eventos históricos se conservan.
    function revokeEntity(address account, string calldata reason) external onlyRole(DEFAULT_ADMIN_ROLE) {
        Entity storage e = _entities[account];
        if (e.kind == EntityKind.None || e.revokedAt != 0) revert NotRegistered(account);

        e.revokedAt = uint64(block.timestamp);
        _revokeRole(roleOf(e.kind), account);

        emit EntityRevoked(account, e.kind, reason);
    }

    /// @dev Los roles de entidad solo se dan y quitan con registerEntity/revokeEntity, para que
    ///      nunca haya un rol sin ficha pública detrás.
    function grantRole(bytes32 role, address account) public override {
        if (_isEntityRole(role)) revert RoleManagedByRegistry(role);
        super.grantRole(role, account);
    }

    function revokeRole(bytes32 role, address account) public override {
        if (_isEntityRole(role)) revert RoleManagedByRegistry(role);
        super.revokeRole(role, account);
    }

    function renounceRole(bytes32 role, address account) public override {
        if (_isEntityRole(role)) revert RoleManagedByRegistry(role);
        super.renounceRole(role, account);
    }

    // ---------------------------------------------------------------------
    // Lectura
    // ---------------------------------------------------------------------

    function entity(address account) external view returns (Entity memory) {
        return _entities[account];
    }

    function isActive(address account) external view returns (bool) {
        Entity storage e = _entities[account];
        return e.kind != EntityKind.None && e.revokedAt == 0;
    }

    /// @notice true si la cuenta fue una entidad verificada y ya no lo es.
    function isRevoked(address account) external view returns (bool) {
        return _entities[account].revokedAt != 0;
    }

    function roleOf(EntityKind kind) public pure returns (bytes32) {
        if (kind == EntityKind.Dealer) return MINTER_ROLE;
        if (kind == EntityKind.Workshop) return WORKSHOP_ROLE;
        if (kind == EntityKind.Inspector) return INSPECTOR_ROLE;
        if (kind == EntityKind.Insurer) return INSURER_ROLE;
        if (kind == EntityKind.Arbiter) return ARBITER_ROLE;
        revert InvalidKind();
    }

    function _isEntityRole(bytes32 role) private pure returns (bool) {
        return role == MINTER_ROLE || role == WORKSHOP_ROLE || role == INSPECTOR_ROLE || role == INSURER_ROLE
            || role == ARBITER_ROLE;
    }
}
