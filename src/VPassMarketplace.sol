// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {IEntityRegistry, IVehiclePassportCore, VehicleStatus} from "./interfaces/IVPass.sol";

/// @title VPassMarketplace
/// @notice Marketplace de coches de segunda mano con escrow. El dinero del comprador queda
///         bloqueado en el contrato hasta que confirma la entrega; entonces, en una sola
///         transacción, el NFT pasa al comprador y el pago (menos la comisión) al vendedor.
/// @dev    Máquina de estados por anuncio:
///           Listed ──buy──▶ Funded ──confirmReceipt / claimAfterTimeout──▶ Completed
///             │               │
///          cancel        openDispute
///             ▼               ▼
///         Cancelled       Disputed ──resolve(paySeller)──▶ Completed | Refunded
///         Cualquier otra transición se revierte.
///         Pagos en ETH (paymentToken = address(0)) o en un ERC-20 (p. ej. EURC, conforme a MiCA).
///         Los fondos se liquidan con el patrón pull (withdraw), así nadie puede bloquear una
///         liquidación rechazando un pago.
contract VPassMarketplace is AccessControl, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant ARBITER_ROLE = keccak256("ARBITER_ROLE"); // se consulta en EntityRegistry

    uint16 public constant MAX_FEE_BPS = 500; // 5 %
    uint32 public constant MIN_DELIVERY_DAYS = 1;
    uint32 public constant MAX_DELIVERY_DAYS = 60;
    /// @notice [Auditoría VP-04] Si el árbitro no resuelve en este plazo, se devuelve el dinero al comprador.
    uint64 public constant DISPUTE_TIMEOUT = 30 days;

    enum State {
        None,
        Listed,
        Funded,
        Disputed,
        Completed,
        Refunded,
        Cancelled
    }

    struct Listing {
        address seller;
        address buyer;
        address paymentToken; // address(0) = ETH
        uint256 price;
        uint32 deliveryDays;
        uint16 feeBps; // comisión fijada al anunciar: el admin no puede cambiarla a mitad de una venta
        uint64 fundedAt;
        uint64 deadline; // fin del plazo de entrega; después el vendedor puede reclamar
        State state;
    }

    IEntityRegistry public immutable registry;
    IVehiclePassportCore public immutable passport;

    uint16 public feeBps;
    address public feeRecipient;

    /// @notice Último anuncio de cada vehículo (un vehículo solo puede tener uno abierto).
    mapping(uint256 => Listing) public listings;
    /// @notice Saldos pendientes de retirar: token de pago => cuenta => importe.
    mapping(address => mapping(address => uint256)) public pendingWithdrawals;
    /// @notice [Auditoría VP-02] Tokens ERC-20 aceptados como pago (el ETH siempre se acepta).
    mapping(address => bool) public allowedPaymentToken;
    /// @notice [Auditoría VP-04] Momento en que se abrió la disputa de cada anuncio.
    mapping(uint256 => uint64) public disputedAt;

    event Listed(
        uint256 indexed tokenId, address indexed seller, address paymentToken, uint256 price, uint32 deliveryDays
    );
    event ListingCancelled(uint256 indexed tokenId);
    event Funded(uint256 indexed tokenId, address indexed buyer, uint64 deadline);
    event DisputeOpened(uint256 indexed tokenId, address indexed by);
    event SaleCompleted(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 price, uint256 fee);
    event SaleRefunded(uint256 indexed tokenId, address indexed buyer, uint256 amount, string reason);
    event DisputeResolved(uint256 indexed tokenId, address indexed arbiter, bool paySeller);
    event Withdrawn(address indexed account, address indexed token, uint256 amount);
    event FeeUpdated(uint16 feeBps, address indexed feeRecipient);
    event PaymentTokenSet(address indexed token, bool allowed);

    error NotOwner();
    error NotSeller();
    error NotBuyer();
    error NotParty();
    error NotArbiter();
    error InvalidState(State current);
    error AlreadyListed();
    error InvalidPrice();
    error InvalidDeliveryDays();
    error VehicleNotActive(VehicleStatus status);
    error SellerCannotBuy();
    error WrongPayment();
    error DeadlineNotReached(uint64 deadline);
    error DeadlinePassed(uint64 deadline);
    error FeeTooHigh();
    error NothingToWithdraw();
    error EthTransferFailed();
    error ZeroAddress();
    error TokenNotAllowed(address token);
    error PriceChanged(uint256 current, uint256 expected);
    error ArbiterIsParty();
    error DisputeTimeoutNotReached(uint64 until);

    constructor(
        address admin,
        IEntityRegistry registry_,
        IVehiclePassportCore passport_,
        uint16 feeBps_,
        address feeRecipient_
    ) {
        if (admin == address(0) || feeRecipient_ == address(0)) revert ZeroAddress();
        if (feeBps_ > MAX_FEE_BPS) revert FeeTooHigh();
        registry = registry_;
        passport = passport_;
        feeBps = feeBps_;
        feeRecipient = feeRecipient_;
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    // ---------------------------------------------------------------------
    // Vendedor
    // ---------------------------------------------------------------------

    /// @notice Pone el coche a la venta. Mientras el anuncio esté abierto el NFT no se puede
    ///         volver a anunciar (y fuera del marketplace nunca se puede transferir).
    function list(uint256 tokenId, uint256 price, uint32 deliveryDays, address paymentToken)
        external
        whenNotPaused
    {
        if (passport.ownerOf(tokenId) != msg.sender) revert NotOwner();
        VehicleStatus status = passport.statusOf(tokenId);
        if (status != VehicleStatus.Active) revert VehicleNotActive(status);
        if (price == 0) revert InvalidPrice();
        // [Auditoría VP-02] Solo tokens aprobados por el admin (p. ej. EURC), nunca uno cualquiera
        if (paymentToken != address(0) && !allowedPaymentToken[paymentToken]) revert TokenNotAllowed(paymentToken);
        if (deliveryDays < MIN_DELIVERY_DAYS || deliveryDays > MAX_DELIVERY_DAYS) revert InvalidDeliveryDays();

        State current = listings[tokenId].state;
        if (current == State.Listed || current == State.Funded || current == State.Disputed) revert AlreadyListed();

        listings[tokenId] = Listing({
            seller: msg.sender,
            buyer: address(0),
            paymentToken: paymentToken,
            price: price,
            deliveryDays: deliveryDays,
            feeBps: feeBps,
            fundedAt: 0,
            deadline: 0,
            state: State.Listed
        });

        emit Listed(tokenId, msg.sender, paymentToken, price, deliveryDays);
    }

    /// @notice Retira el anuncio antes de que nadie haya pagado.
    function cancel(uint256 tokenId) external {
        Listing storage l = listings[tokenId];
        if (l.state != State.Listed) revert InvalidState(l.state);
        if (l.seller != msg.sender) revert NotSeller();
        l.state = State.Cancelled;
        emit ListingCancelled(tokenId);
    }

    /// @notice Si el comprador no confirma ni abre disputa dentro del plazo, el vendedor cobra.
    function claimAfterTimeout(uint256 tokenId) external nonReentrant {
        Listing storage l = listings[tokenId];
        if (l.state != State.Funded) revert InvalidState(l.state);
        if (l.seller != msg.sender) revert NotSeller();
        if (block.timestamp <= l.deadline) revert DeadlineNotReached(l.deadline);
        _settle(tokenId, l);
    }

    // ---------------------------------------------------------------------
    // Comprador
    // ---------------------------------------------------------------------

    /// @notice Deposita el precio en el escrow. En ETH se envía como msg.value; en ERC-20 hay
    ///         que haber hecho approve() al marketplace antes.
    /// @param expectedPrice [Auditoría VP-03] Precio que el comprador vio. Si el vendedor lo ha
    ///        cambiado mientras tanto, la compra se revierte en vez de cobrar el precio nuevo.
    function buy(uint256 tokenId, uint256 expectedPrice) external payable nonReentrant whenNotPaused {
        Listing storage l = listings[tokenId];
        if (l.state != State.Listed) revert InvalidState(l.state);
        if (l.price != expectedPrice) revert PriceChanged(l.price, expectedPrice);
        if (msg.sender == l.seller) revert SellerCannotBuy();
        // El anuncio queda obsoleto si el coche cambió de dueño (reasignación) o de estado.
        if (passport.ownerOf(tokenId) != l.seller) revert NotOwner();
        VehicleStatus status = passport.statusOf(tokenId);
        if (status != VehicleStatus.Active) revert VehicleNotActive(status);

        // Efectos
        l.buyer = msg.sender;
        l.fundedAt = uint64(block.timestamp);
        l.deadline = uint64(block.timestamp) + uint64(l.deliveryDays) * 1 days;
        l.state = State.Funded;

        // Interacciones
        if (l.paymentToken == address(0)) {
            if (msg.value != l.price) revert WrongPayment();
        } else {
            if (msg.value != 0) revert WrongPayment();
            // [Auditoría VP-02] Comprobamos lo que llega de verdad (tokens con comisión al transferir)
            uint256 before = IERC20(l.paymentToken).balanceOf(address(this));
            IERC20(l.paymentToken).safeTransferFrom(msg.sender, address(this), l.price);
            if (IERC20(l.paymentToken).balanceOf(address(this)) - before != l.price) revert WrongPayment();
        }

        emit Funded(tokenId, msg.sender, l.deadline);
    }

    /// @notice El comprador confirma que tiene el coche: NFT al comprador y pago al vendedor.
    function confirmReceipt(uint256 tokenId) external nonReentrant {
        Listing storage l = listings[tokenId];
        if (l.state != State.Funded) revert InvalidState(l.state);
        if (l.buyer != msg.sender) revert NotBuyer();
        _settle(tokenId, l);
    }

    // ---------------------------------------------------------------------
    // Disputas
    // ---------------------------------------------------------------------

    /// @notice Cualquiera de las dos partes puede abrir disputa dentro del plazo de entrega.
    function openDispute(uint256 tokenId) external {
        Listing storage l = listings[tokenId];
        if (l.state != State.Funded) revert InvalidState(l.state);
        if (msg.sender != l.buyer && msg.sender != l.seller) revert NotParty();
        if (block.timestamp > l.deadline) revert DeadlinePassed(l.deadline);
        l.state = State.Disputed;
        disputedAt[tokenId] = uint64(block.timestamp);
        emit DisputeOpened(tokenId, msg.sender);
    }

    /// @notice [Auditoría VP-04] Si el árbitro no resuelve en DISPUTE_TIMEOUT, cualquiera puede
    ///         devolver el dinero al comprador. Así los fondos nunca quedan bloqueados para siempre.
    function refundAfterDisputeTimeout(uint256 tokenId) external nonReentrant {
        Listing storage l = listings[tokenId];
        if (l.state != State.Disputed) revert InvalidState(l.state);
        uint64 until = disputedAt[tokenId] + DISPUTE_TIMEOUT;
        if (block.timestamp <= until) revert DisputeTimeoutNotReached(until);
        _refund(tokenId, l, "dispute timeout");
    }

    /// @notice El árbitro decide: pagar al vendedor (y el NFT pasa al comprador) o devolver el
    ///         dinero al comprador (y el NFT se queda con el vendedor).
    function resolve(uint256 tokenId, bool paySeller) external nonReentrant {
        if (!registry.hasRole(ARBITER_ROLE, msg.sender)) revert NotArbiter();
        Listing storage l = listings[tokenId];
        if (l.state != State.Disputed) revert InvalidState(l.state);
        // [Auditoría VP-05] Nadie puede ser juez de su propia venta
        if (msg.sender == l.seller || msg.sender == l.buyer) revert ArbiterIsParty();

        emit DisputeResolved(tokenId, msg.sender, paySeller);
        if (paySeller) {
            _settle(tokenId, l);
        } else {
            _refund(tokenId, l, "arbiter");
        }
    }

    // ---------------------------------------------------------------------
    // Retirada de fondos (patrón pull)
    // ---------------------------------------------------------------------

    function withdraw(address token) external nonReentrant {
        uint256 amount = pendingWithdrawals[token][msg.sender];
        if (amount == 0) revert NothingToWithdraw();
        pendingWithdrawals[token][msg.sender] = 0;

        if (token == address(0)) {
            (bool ok,) = msg.sender.call{value: amount}("");
            if (!ok) revert EthTransferFailed();
        } else {
            IERC20(token).safeTransfer(msg.sender, amount);
        }
        emit Withdrawn(msg.sender, token, amount);
    }

    // ---------------------------------------------------------------------
    // Administración
    // ---------------------------------------------------------------------

    /// @dev Solo afecta a los anuncios nuevos: cada anuncio guarda la comisión con la que se creó.
    function setFee(uint16 feeBps_, address feeRecipient_) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (feeBps_ > MAX_FEE_BPS) revert FeeTooHigh();
        if (feeRecipient_ == address(0)) revert ZeroAddress();
        feeBps = feeBps_;
        feeRecipient = feeRecipient_;
        emit FeeUpdated(feeBps_, feeRecipient_);
    }

    /// @notice [Auditoría VP-02] Aprueba o retira un token ERC-20 como medio de pago.
    /// @dev Solo tokens "normales": sin comisión al transferir ni saldos que cambian solos.
    function setPaymentToken(address token, bool allowed) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (token == address(0)) revert ZeroAddress();
        allowedPaymentToken[token] = allowed;
        emit PaymentTokenSet(token, allowed);
    }

    /// @dev La pausa bloquea anuncios y compras nuevas, nunca la salida de fondos ya depositados.
    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    // ---------------------------------------------------------------------
    // Internos
    // ---------------------------------------------------------------------

    /// @dev Liquida la venta. Si el coche ya no se puede transferir (cambió de dueño por una
    ///      reasignación, o se marcó como robado o achatarrado), se devuelve el dinero al comprador.
    function _settle(uint256 tokenId, Listing storage l) private {
        if (passport.ownerOf(tokenId) != l.seller || passport.statusOf(tokenId) != VehicleStatus.Active) {
            _refund(tokenId, l, "vehicle no longer transferable");
            return;
        }

        uint256 fee = (l.price * l.feeBps) / 10_000;
        l.state = State.Completed;
        pendingWithdrawals[l.paymentToken][l.seller] += l.price - fee;
        pendingWithdrawals[l.paymentToken][feeRecipient] += fee;

        passport.marketTransfer(l.seller, l.buyer, tokenId);

        emit SaleCompleted(tokenId, l.seller, l.buyer, l.price, fee);
    }

    function _refund(uint256 tokenId, Listing storage l, string memory reason) private {
        l.state = State.Refunded;
        pendingWithdrawals[l.paymentToken][l.buyer] += l.price;
        emit SaleRefunded(tokenId, l.buyer, l.price, reason);
    }
}
