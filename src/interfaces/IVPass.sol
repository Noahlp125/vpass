// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Tipos e interfaces mínimas que se comparten entre los contratos de VPass.

/// @notice Estado administrativo del vehículo. Solo un vehículo Active se puede vender.
enum VehicleStatus {
    Active,
    Stolen,
    Scrapped,
    Disputed
}

interface IEntityRegistry {
    function hasRole(bytes32 role, address account) external view returns (bool);
    function isRevoked(address account) external view returns (bool);
}

interface IVehiclePassportCore {
    function ownerOf(uint256 tokenId) external view returns (address);
    function exists(uint256 tokenId) external view returns (bool);
    function statusOf(uint256 tokenId) external view returns (VehicleStatus);
    function odometerOf(uint256 tokenId) external view returns (uint32);
    function recordUpdate(uint256 tokenId, uint32 odometerKm, bool isInspection) external;
    function marketTransfer(address from, address to, uint256 tokenId) external;
}

interface IVehicleHistoryHook {
    function logOwnershipChange(uint256 tokenId, address from, address to) external;
}
