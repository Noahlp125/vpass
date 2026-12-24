import { parseAbi } from "viem";

// ABI = la "carta de menú" de un contrato: qué funciones tiene y qué devuelven.
// Solo ponemos las funciones que la web usa. Los struct son copia de los de Solidity.

export const passportAbi = parseAbi([
  "struct Vehicle { string vin; uint32 odometerKm; uint64 lastInspection; uint64 mintedAt; address mintedBy; uint8 status; }",
  "function exists(uint256 tokenId) view returns (bool)",
  "function vehicle(uint256 tokenId) view returns (Vehicle)",
  "function ownerOf(uint256 tokenId) view returns (address)",
  "function tokenURI(uint256 tokenId) view returns (string)",
  "function mint(address owner, string vin, uint32 km, string uri) returns (uint256)",
  // Errores del contrato: así la web puede decir QUÉ ha fallado
  "error NotMinter(address account)",
  "error InvalidVin(string vin)",
  "error AlreadyMinted(uint256 tokenId)",
]);

export const historyAbi = parseAbi([
  "struct Record { uint8 kind; uint32 odometerKm; uint64 timestamp; address issuer; bytes32 docHash; string docCid; uint32 refIndex; }",
  "function records(uint256 tokenId) view returns (Record[])",
  "function addRecord(uint256 tokenId, uint8 kind, uint32 odometerKm, bytes32 docHash, string docCid) returns (uint256)",
  "error OdometerRollback(uint32 last, uint32 attempted)",
  "error NotAuthorized(address account, uint8 kind)",
  "error UnknownVehicle(uint256 tokenId)",
  "error VehicleNotWritable(uint256 tokenId, uint8 status)",
  "error MissingDocument()",
]);

export const registryAbi = parseAbi([
  "struct Entity { uint8 kind; string name; string taxId; uint64 registeredAt; uint64 revokedAt; }",
  "function entity(address account) view returns (Entity)",
]);

// W6 · funciones del EntityRegistry que usa el panel de admin (aparte, para no tocar registryAbi)
export const registryAdminAbi = parseAbi([
  "struct Entity { uint8 kind; string name; string taxId; uint64 registeredAt; uint64 revokedAt; }",
  "function entity(address account) view returns (Entity)",
  "function hasRole(bytes32 role, address account) view returns (bool)",
  "function registerEntity(address account, uint8 kind, string name, string taxId)",
  "function revokeEntity(address account, string reason)",
  "event EntityRegistered(address indexed account, uint8 indexed kind, string name, string taxId)",
  "error InvalidKind()",
  "error InvalidAccount()",
  "error AlreadyRegistered(address account)",
  "error NotRegistered(address account)",
  "error EmptyName()",
  "error AccessControlUnauthorizedAccount(address account, bytes32 neededRole)",
]);

export const marketAbi = parseAbi([
  // listings(tokenId) es un mapping público: devuelve los campos del struct Listing uno a uno
  "function listings(uint256 tokenId) view returns (address seller, address buyer, address paymentToken, uint256 price, uint32 deliveryDays, uint16 feeBps, uint64 fundedAt, uint64 deadline, uint8 state)",
  "function pendingWithdrawals(address token, address account) view returns (uint256)",
  "function list(uint256 tokenId, uint256 price, uint32 deliveryDays, address paymentToken)",
  "function cancel(uint256 tokenId)",
  "function buy(uint256 tokenId) payable",
  "function confirmReceipt(uint256 tokenId)",
  "function openDispute(uint256 tokenId)",
  "function claimAfterTimeout(uint256 tokenId)",
  "function withdraw(address token)",
  "function resolve(uint256 tokenId, bool paySeller)", // W6: solo el árbitro
  "error NotArbiter()",
  "event Listed(uint256 indexed tokenId, address indexed seller, address paymentToken, uint256 price, uint32 deliveryDays)",
  "error NotOwner()",
  "error AlreadyListed()",
  "error InvalidPrice()",
  "error InvalidDeliveryDays()",
  "error SellerCannotBuy()",
  "error WrongPayment()",
  "error DeadlineNotReached(uint64 deadline)",
  "error DeadlinePassed(uint64 deadline)",
  "error NothingToWithdraw()",
  "error InvalidState(uint8 current)",
]);