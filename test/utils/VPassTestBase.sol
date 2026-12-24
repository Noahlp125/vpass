// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import {EntityRegistry} from "../../src/EntityRegistry.sol";
import {VehiclePassport} from "../../src/VehiclePassport.sol";
import {VehicleHistory} from "../../src/VehicleHistory.sol";
import {VPassMarketplace} from "../../src/VPassMarketplace.sol";
import {IEntityRegistry, IVehiclePassportCore, IVehicleHistoryHook} from "../../src/interfaces/IVPass.sol";

/// @dev Stablecoin de pruebas con 6 decimales, como EURC.
contract MockEURC is ERC20 {
    constructor() ERC20("Mock Euro Coin", "EURC") {}

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

/// @dev Despliega los cuatro contratos, los conecta y da de alta una entidad de cada tipo.
abstract contract VPassTestBase is Test {
    EntityRegistry internal registry;
    VehiclePassport internal passport;
    VehicleHistory internal history;
    VPassMarketplace internal market;
    MockEURC internal eurc;

    address internal admin = makeAddr("admin");
    address internal dealer = makeAddr("concesionario");
    address internal workshop = makeAddr("taller");
    address internal itv = makeAddr("itv");
    address internal insurer = makeAddr("aseguradora");
    address internal arbiter = makeAddr("arbitro");
    address internal treasury = makeAddr("tesoreria");
    address internal alice = makeAddr("alice"); // primera propietaria
    address internal bob = makeAddr("bob"); // comprador
    address internal mallory = makeAddr("mallory"); // atacante

    string internal constant VIN = "WVWZZZ1JZXW000001";
    string internal constant VIN2 = "VF1RFB00X57000002";
    string internal constant URI = "ipfs://bafyvpassmetadata";
    bytes32 internal constant DOC = keccak256("factura.pdf");
    string internal constant CID = "bafydocumento";

    uint16 internal constant FEE_BPS = 100; // 1 %

    function setUp() public virtual {
        vm.startPrank(admin);
        registry = new EntityRegistry(admin);
        passport = new VehiclePassport(admin, IEntityRegistry(address(registry)));
        history = new VehicleHistory(IEntityRegistry(address(registry)), IVehiclePassportCore(address(passport)));
        market = new VPassMarketplace(
            admin, IEntityRegistry(address(registry)), IVehiclePassportCore(address(passport)), FEE_BPS, treasury
        );

        passport.grantRole(passport.HISTORY_ROLE(), address(history));
        passport.grantRole(passport.MARKETPLACE_ROLE(), address(market));
        passport.setHistoryHook(IVehicleHistoryHook(address(history)));

        registry.registerEntity(dealer, EntityRegistry.EntityKind.Dealer, "Ocasion Madrid SL", "B12345678");
        registry.registerEntity(workshop, EntityRegistry.EntityKind.Workshop, "Taller Lopez", "B87654321");
        registry.registerEntity(itv, EntityRegistry.EntityKind.Inspector, "ITV Alcobendas", "A11111111");
        registry.registerEntity(insurer, EntityRegistry.EntityKind.Insurer, "Seguros Ejemplo", "A22222222");
        registry.registerEntity(arbiter, EntityRegistry.EntityKind.Arbiter, "Junta Arbitral", "Q33333333");
        vm.stopPrank();

        eurc = new MockEURC();
        vm.prank(admin);
        market.setPaymentToken(address(eurc), true); // [Auditoría VP-02] EURC aprobado
        vm.deal(bob, 100 ether);
        vm.deal(mallory, 100 ether);
    }

    function _mint(address owner, string memory vin, uint32 km) internal returns (uint256 tokenId) {
        vm.prank(dealer);
        tokenId = passport.mint(owner, vin, km, URI);
    }

    function _service(uint256 tokenId, uint32 km) internal {
        vm.prank(workshop);
        history.addRecord(tokenId, VehicleHistory.EventType.Service, km, DOC, CID);
    }
}
