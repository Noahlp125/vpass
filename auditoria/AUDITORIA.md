# Auditoría de seguridad · VPass

**Proyecto:** VPass, pasaporte digital del vehículo (ERC-721) con marketplace en escrow
**Fecha:** 24 de diciembre de 2026
**Red:** Sepolia (testnet, chain id 11155111)
**Tipo:** auditoría interna con fines académicos (TFM). No sustituye a una auditoría profesional antes de usar dinero real.

---

## 1. Resumen

Se han revisado los 4 contratos y la web (Next.js + wagmi). **No se ha encontrado ninguna vulnerabilidad crítica ni alta** que permita robar fondos o NFTs a un atacante externo. Lo más importante del diseño está bien resuelto:

- **Reentrada:** `ReentrancyGuard` en todas las funciones que mueven dinero, y el patrón checks-effects-interactions.
- **Pagos con patrón *pull*** (`withdraw`): nadie puede bloquear una venta rechazando un pago.
- **Los NFTs no se pueden transferir fuera del marketplace** (`TransferRestricted`), así que el escrow no se puede saltar.
- **Control de acceso** con roles de OpenZeppelin, y roles de entidad que solo se gestionan desde el `EntityRegistry`.
- **Km que solo suben**, con la regla comprobada dos veces (en `VehicleHistory` y en `VehiclePassport`).

Los hallazgos son de severidad **media, baja o informativa**. Casi todos afectan a casos límite (errores de un taller, pagos con tokens ERC-20 que la web todavía no usa) o a la **centralización** (el poder del administrador).

| ID | Hallazgo | Severidad | Estado |
|---|---|---|---|
| VP-01 | Un registro con km exagerados bloquea el cuentakilómetros para siempre | 🟠 Media | ✅ Corregido en v2 (no desplegado) |
| VP-02 | Tokens ERC-20 con comisión dejan el escrow sin fondos | 🟠 Media (solo ERC-20) | ✅ Corregido en v2 (no desplegado) |
| VP-03 | El vendedor puede subir el precio justo antes de una compra en ERC-20 | 🟠 Media (solo ERC-20) | ✅ Corregido en v2 (no desplegado) |
| OP-01 | El rol de administrador está en wallets normales (EOA) | 🟠 Media (operativa) | Aceptado en testnet |
| VP-04 | Una disputa sin árbitro bloquea el dinero sin plazo | 🟡 Baja | ✅ Corregido en v2 (no desplegado) |
| VP-05 | Un árbitro puede resolver una disputa en la que es parte | 🟡 Baja | ✅ Corregido en v2 (no desplegado) |
| VP-06 | Pausar el pasaporte también bloquea cerrar ventas ya pagadas | 🟡 Baja | ✅ Corregido en v2 (no desplegado) |
| WEB-01 | La web no envía cabeceras de seguridad (clickjacking) | 🟡 Baja | ✅ Corregido (cabeceras en `next.config.ts`) |
| VP-07 | El admin puede reasignar cualquier coche sin el dueño | ⚪ Informativa | Por diseño |
| WEB-02 | Algunas transacciones se firman sin simularlas antes | ⚪ Informativa | Abierto |
| WEB-03 | La lista de anuncios depende de Blockscout | ⚪ Informativa | Aceptado |
| REPO-01 | La carpeta de contratos no tiene `.gitignore` y hay un `.env` con claves | 🔴 **Hacer antes de subir a GitHub** | Abierto |

Cada hallazgo de los contratos se **demostró con un test** en `test/audit/AuditPoC.t.sol` (v1: los 7 tests pasaban porque el problema existía).

**Actualización:** VP-01 a VP-06 están **corregidos en la versión 2 del código** (sección 9). Ahora esos tests intentan el ataque y comprueban que el contrato lo rechaza. Los contratos desplegados en Sepolia siguen siendo la **v1**.

---

## 2. Alcance

| Contrato | Líneas | Dirección en Sepolia |
|---|---|---|
| `EntityRegistry.sol` | 141 | `0x029b94559913f8bf452cea16fc57285564458f5a` |
| `VehiclePassport.sol` | 256 | `0x169944a918BB778A59fe0Eefcf5C6B10BaB86940` |
| `VehicleHistory.sol` | 182 | `0x20642eac0dd2edbcc63ec0d27f8353294dc6698a` |
| `VPassMarketplace.sol` | 303 | `0x1128f6860D7545Bf307cDd5EaD38818cf86775Dc` |
| `interfaces/IVPass.sol` | — | — |

- Compilador: solc 0.8.24, EVM cancun, optimizador con 200 runs.
- Librerías: OpenZeppelin Contracts v5.1.0 y forge-std v1.9.4. Las librerías **no** se auditan: se consideran de confianza.
- Web: `vpass-web` (Next.js 16, wagmi 3, viem 2), páginas `/consultar`, `/concesionario`, `/taller`, `/marketplace` y `/admin`.
- Fuera de alcance: los nodos RPC, Blockscout, la wallet Rabby y Vercel.

---

## 3. Metodología

1. **Análisis estático automático** con [Slither](https://github.com/crytic/slither) (102 detectores). Resultado completo en `slither-informe.txt`.
2. **Tests de Foundry**: 77 tests unitarios, de integración y de invariantes (*fuzzing*).
3. **Cobertura** con `forge coverage`.
4. **Revisión manual** línea a línea de los 4 contratos, buscando: reentrada, control de acceso, máquina de estados del escrow, aritmética, manipulación de precios, denegación de servicio y riesgos de centralización.
5. **Pruebas de concepto (PoC):** un test por hallazgo, en `test/audit/AuditPoC.t.sol`.
6. **Revisión de la web:** dependencias (`npm audit`), secretos, datos que se muestran, cabeceras y servicios externos.

---

## 4. Resultados automáticos

### 4.1 Tests y cobertura

```
77 tests passed, 0 failed, 0 skipped
```

| Contrato | Líneas | Sentencias | Ramas | Funciones |
|---|---|---|---|---|
| EntityRegistry | 86,05 % | 85,00 % | 85,71 % | 90,91 % |
| VPassMarketplace | 97,98 % | 93,98 % | 80,56 % | 92,86 % |
| VehicleHistory | 96,00 % | 95,16 % | 86,67 % | 100 % |
| VehiclePassport | 97,44 % | 95,00 % | 71,43 % | 95,00 % |
| **Total** | **89,71 %** | **86,08 %** | **81,72 %** | **92,77 %** |

Cobertura buena. La rama menos probada es `VehiclePassport` (71 % de ramas). Conviene añadir tests de `setStatus`, `setTokenURI` y de la pausa.

### 4.2 Slither

19 avisos en 7 detectores. **Ninguno es una vulnerabilidad real.** Todos se han revisado a mano:

| Detector | Dónde | Veredicto |
|---|---|---|
| `incorrect-equality` | `roleOf`, `list` | Falso positivo: compara valores de un `enum`, no saldos de ETH. |
| `reentrancy-no-eth` | `_transferControlled` | Falso positivo: la llamada externa va a `VehicleHistory`, un contrato propio fijado por el admin, y `_controlledTransfer` se pone a `false` justo después. Riesgo solo si el admin configura un *hook* malicioso (ver VP-07). |
| `reentrancy-events` | `adminReassign` | Informativo: el evento se emite después de la llamada. Sin impacto. |
| `timestamp` | varios | Aceptado: los plazos son de días, y un validador solo puede mover el reloj unos segundos. |
| `low-level-calls` | `withdraw` | Correcto: `call{value:}` es la forma recomendada de enviar ETH, protegida con `nonReentrant` y saldo a cero antes. |
| `missing-inheritance` | Registry, Passport | Estilo: deberían declarar `is IEntityRegistry` / `is IVehiclePassportCore`. |
| `unindexed-event-address` | `FeeUpdated`, `HistoryHookSet` | Estilo: añadir `indexed` facilita buscar esos eventos. |

---

## 5. Hallazgos de los contratos

### VP-01 · Un registro con km exagerados bloquea el cuentakilómetros para siempre 🟠 Media

**Dónde:** `VehicleHistory.addRecord` y `VehiclePassport.recordUpdate`.

**Qué pasa:** la regla "los km solo suben" no tiene límite superior. Si un taller teclea un cero de más (por ejemplo 4.000.000.000 km en vez de 40.000), **ninguna lectura real se puede volver a registrar**, porque todas son menores. `addCorrection` no puede bajar los km y no hay ninguna función de administrador para arreglarlo. Revocar al taller tampoco lo arregla.

**Impacto:** el coche queda con un historial inservible. Un taller malicioso podría hacerlo a propósito para dañar el valor de un coche (*griefing*).

**Prueba:** `test_VP01_OdometerLockedByTypo`.

**Recomendación:** limitar el salto máximo por registro y añadir una corrección de administrador que deje rastro:

```solidity
uint32 public constant MAX_KM_JUMP = 300_000; // nadie hace 300.000 km entre dos visitas

if (odometerKm != 0) {
    uint32 last = passport.odometerOf(tokenId);
    if (odometerKm < last) revert OdometerRollback(last, odometerKm);
    if (odometerKm - last > MAX_KM_JUMP) revert OdometerJumpTooHigh(last, odometerKm);
}
```

Además, una función `adminFixOdometer(tokenId, km, reason)` con su evento, que solo funcione si el coche está en estado `Disputed`.

---

### VP-02 · Tokens ERC-20 con comisión dejan el escrow sin fondos 🟠 Media (solo ERC-20)

**Dónde:** `VPassMarketplace.buy` y `list`.

**Qué pasa:** el vendedor elige cualquier `paymentToken`. Hay tokens que cobran una comisión en cada transferencia (*fee-on-transfer*). El contrato apunta `price` como recibido, pero recibe menos. La diferencia se cubre con el dinero de otros usuarios de ese token, o el último en retirar no puede cobrar.

**Impacto:** insolvencia del escrow para ese token. Hoy la web solo usa ETH, así que no afecta al despliegue actual.

**Prueba:** `test_VP02_FeeOnTransferTokenInsolvency` (el contrato debe 1.000, pero solo tiene 900).

**Recomendación:** una lista blanca de tokens aprobados por el admin (por ejemplo, solo EURC), o comprobar lo que de verdad llega:

```solidity
mapping(address => bool) public allowedToken; // el admin aprueba EURC, USDC...

// en list():
if (paymentToken != address(0) && !allowedToken[paymentToken]) revert TokenNotAllowed();

// en buy():
uint256 antes = IERC20(l.paymentToken).balanceOf(address(this));
IERC20(l.paymentToken).safeTransferFrom(msg.sender, address(this), l.price);
if (IERC20(l.paymentToken).balanceOf(address(this)) - antes != l.price) revert WrongPayment();
```

---

### VP-03 · El vendedor puede subir el precio justo antes de una compra en ERC-20 🟠 Media (solo ERC-20)

**Dónde:** `VPassMarketplace.buy`.

**Qué pasa:** `buy(tokenId)` no indica qué precio espera pagar el comprador. Si el comprador ha hecho un `approve` mayor que el precio (por ejemplo un approve infinito, algo muy común), el vendedor puede ver su transacción en la mempool, cancelar y volver a anunciar más caro, y la compra se ejecuta igual con el precio nuevo. **En ETH no pasa**, porque `msg.value` tiene que coincidir exactamente.

**Prueba:** `test_VP03_PriceChangeFrontRunWithErc20` (Bob paga 40.000 en vez de 10.000).

**Recomendación:**

```solidity
function buy(uint256 tokenId, uint256 expectedPrice) external payable ... {
    Listing storage l = listings[tokenId];
    if (l.price != expectedPrice) revert PriceChanged(l.price, expectedPrice);
    ...
}
```

---

### VP-04 · Una disputa sin árbitro bloquea el dinero sin plazo 🟡 Baja

**Dónde:** `VPassMarketplace.openDispute` y `resolve`.

**Qué pasa:** una vez abierta la disputa, **solo** el árbitro puede cerrarla. Si no hay árbitro activo (revocado, o que pierde su clave), el dinero queda dentro del contrato para siempre. Además, cualquiera de las dos partes puede abrir una disputa para retrasar la venta.

**Prueba:** `test_VP04_DisputeWithoutTimeoutLocksFunds` (un año después el ETH sigue dentro).

**Recomendación:** un plazo máximo de disputa (por ejemplo 30 días). Pasado ese plazo, cualquiera puede llamar a una función que devuelve el dinero al comprador.

---

### VP-05 · Un árbitro puede resolver una disputa en la que es parte 🟡 Baja

**Dónde:** `VPassMarketplace.resolve`.

**Qué pasa:** no se comprueba que el árbitro no sea el comprador o el vendedor. Una wallet con rol de árbitro que también compra o vende un coche puede darse la razón a sí misma.

**Prueba:** `test_VP05_ArbiterCanJudgeOwnSale`.

**Recomendación:**

```solidity
if (msg.sender == l.seller || msg.sender == l.buyer) revert ArbiterIsParty();
```

---

### VP-06 · Pausar el pasaporte también bloquea cerrar ventas ya pagadas 🟡 Baja

**Dónde:** `VehiclePassport._update` (`whenNotPaused`) y `VPassMarketplace._settle`.

**Qué pasa:** el comentario del marketplace dice que la pausa "nunca bloquea la salida de fondos". Es cierto para la pausa del marketplace, pero si se pausa el **pasaporte**, `confirmReceipt` y `resolve(true)` revierten, porque no se puede mover el NFT. El dinero no se pierde, pero queda bloqueado hasta que se quite la pausa.

**Prueba:** `test_VP06_PassportPauseBlocksSettlement`.

**Recomendación:** documentarlo, o dejar pasar las transferencias controladas aunque el pasaporte esté en pausa.

---

### VP-07 · El admin puede reasignar cualquier coche sin el dueño ⚪ Informativa (centralización)

**Dónde:** `VehiclePassport.adminReassign`, `setStatus` y `setHistoryHook`; `EntityRegistry.registerEntity`.

**Qué pasa:** el administrador puede mover cualquier NFT a cualquier dirección, marcar coches como robados o achatarrados, y dar de alta concesionarios falsos que creen pasaportes. Es **intencionado**: sirve para casos reales como herencias o wallets perdidas. Pero significa que los usuarios tienen que confiar en el administrador.

**Prueba:** `test_VP07_AdminCanReassignAnyVehicle`.

**Recomendación para producción:**
- poner el rol de admin en una **multisig** (por ejemplo una Safe, 2 de 3 firmas);
- usar un **timelock** (las acciones del admin se ejecutan, por ejemplo, 48 h después de anunciarse);
- exigir que el coche esté antes en estado `Disputed` para poder reasignarlo.

---

## 6. Hallazgos operativos y de la web

### OP-01 · El rol de administrador está en wallets normales 🟠 Media (operativa)

El `DEFAULT_ADMIN_ROLE` del `EntityRegistry` lo tienen dos cuentas de una sola clave: `vpass-deployer` (keystore de cast) y la cuenta "Admin" de Rabby `0x1993…81bB`. Si alguien roba una de esas claves, controla todo el sistema (ver VP-07). En **testnet es aceptable**. Para dinero real: multisig + timelock, y quitar el rol a las cuentas individuales con `revokeRole`.

### WEB-01 · La web no envía cabeceras de seguridad 🟡 Baja

Sin `X-Frame-Options` o `frame-ancestors`, otra web puede meter VPass dentro de un `<iframe>` invisible y engañar al usuario para que pulse botones que abren la wallet (*clickjacking*). La wallet siempre pide confirmación, pero conviene evitarlo. Recomendación para `next.config.ts`:

```ts
async headers() {
  return [{
    source: "/(.*)",
    headers: [
      { key: "X-Frame-Options", value: "DENY" },
      { key: "Content-Security-Policy", value: "frame-ancestors 'none'" },
      { key: "X-Content-Type-Options", value: "nosniff" },
      { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
    ],
  }];
},
```

### WEB-02 · Algunas transacciones se firman sin simularlas antes ⚪ Informativa

`/concesionario` y `/taller` simulan la transacción antes de firmar (`useSimulateContract`), pero `/marketplace` y `/admin` no. Si el contrato va a rechazarla, el usuario paga el gas igualmente y solo ve el error después. Pasó de verdad: un segundo "Poner en venta" falló en la cadena con `AlreadyListed`. Recomendación: simular también ahí.

### WEB-03 · La lista de anuncios depende de Blockscout ⚪ Informativa

Para saber qué coches se han anunciado, la web lee eventos de Blockscout, porque los nodos públicos borran los antiguos. Si Blockscout cae, la lista sale vacía o incompleta. **La integridad no se ve afectada**: el estado de cada anuncio (precio, vendedor, estado) se lee siempre del propio contrato. En producción se usaría un indexador propio (The Graph).

### Comprobaciones de la web sin problemas ✅

- `npm audit`: **0 vulnerabilidades** en las dependencias.
- No hay claves privadas ni secretos en el código. Las variables `NEXT_PUBLIC_*` solo contienen URLs públicas de nodos.
- `.env*` está en el `.gitignore` de `vpass-web`.
- Los datos de la blockchain (nombres de entidades, ficha del coche) se muestran como texto con React, que los escapa: **no hay XSS**. No se usa `dangerouslySetInnerHTML`.
- Las direcciones de los contratos están fijas en el código, no vienen de la URL ni del usuario.
- La comprobación de roles en la web es solo visual: quien decide es siempre el contrato.

### REPO-01 · Antes de subir a GitHub 🔴

La carpeta de los contratos tiene un `.env` con `SEPOLIA_RPC_URL` y `ETHERSCAN_API_KEY` y **no tiene `.gitignore`**. Antes del primer `git add`, crea un `.gitignore` como el de `gitignore-contratos.txt`. Comprueba con `git status` que `.env` **no** aparece. El keystore de cast (`~/.foundry/keystores/`) está fuera del proyecto, así que no se sube.

---

## 7. Cómo repetir la auditoría desde VS Code

Todo se hace en la terminal de VS Code (WSL), dentro de la carpeta de los contratos:

```bash
cd /mnt/c/Users/Ainhoa/vpass
```

**Tests, PoC y cobertura:**

```bash
forge test
forge test --match-contract AuditPoC -vv
forge coverage --report summary
```

**Slither** (solo la primera vez hay que instalarlo):

```bash
sudo apt install -y pipx && pipx ensurepath
pipx install slither-analyzer
```

Cierra y abre la terminal, y luego:

```bash
slither . --filter-paths "lib/|test/|script/"
```

**Dependencias de la web:**

```bash
cd vpass-web && npm audit
```

---

## 8. Conclusión

VPass tiene una base de seguridad sólida para un proyecto académico: escrow con estados claros, pagos *pull*, protección contra reentrada, NFTs que no se pueden sacar del sistema y buena cobertura de tests. Antes de un uso real habría que:

1. corregir **VP-01** (límite de km y corrección del admin);
2. si se aceptan pagos en ERC-20, corregir **VP-02** y **VP-03**;
3. añadir un plazo a las disputas (**VP-04**) y excluir al árbitro que es parte (**VP-05**);
4. mover el rol de admin a una multisig con timelock (**OP-01**, **VP-07**);
5. pedir una auditoría externa profesional.

---

## 9. Correcciones (versión 2)

Los hallazgos VP-01 a VP-06 se han corregido en el código del repositorio. **No se ha redesplegado:** las direcciones de Sepolia y la web siguen usando la v1, que es la versión verificada en Etherscan. La v1 queda guardada en la etiqueta de git `v1-sepolia`.

| ID | Corrección | Archivo |
|---|---|---|
| VP-01 | `MAX_KM_JUMP = 300.000` km entre registros (error `OdometerJumpTooHigh`) y `adminFixOdometer`, que solo funciona con el coche en estado `Disputed` y deja el evento `OdometerFixed` | `VehicleHistory.sol`, `VehiclePassport.sol` |
| VP-02 | Lista de tokens aprobados (`setPaymentToken`, error `TokenNotAllowed`) y comprobación del saldo recibido en `buy` | `VPassMarketplace.sol` |
| VP-03 | `buy(tokenId, expectedPrice)`: si el precio ha cambiado, error `PriceChanged` | `VPassMarketplace.sol` |
| VP-04 | `DISPUTE_TIMEOUT = 30 días` y `refundAfterDisputeTimeout`, que cualquiera puede llamar para devolver el dinero al comprador | `VPassMarketplace.sol` |
| VP-05 | `resolve` revierte con `ArbiterIsParty` si el árbitro es el vendedor o el comprador | `VPassMarketplace.sol` |
| VP-06 | La pausa del pasaporte ya no bloquea las transferencias controladas (cerrar ventas pagadas); el `mint` sigue bloqueado | `VehiclePassport.sol` |
| Slither | `indexed` en `FeeUpdated` y `HistoryHookSet` | ambos |

**WEB-01** también está corregido: `vpass-web/next.config.ts` envía `X-Frame-Options: DENY`, `frame-ancestors 'none'`, `nosniff`, `Referrer-Policy`, `Permissions-Policy` y HSTS en todas las páginas (comprobado con `curl -I`).

VP-07 y OP-01 no se corrigen en el código: se resuelven al desplegar, con el rol de admin en una multisig con timelock.

**Resultados de la v2:**

```
86 tests passed, 0 failed, 0 skipped
```

| Contrato | Líneas | Sentencias | Ramas | Funciones |
|---|---|---|---|---|
| EntityRegistry | 86,05 % | 85,00 % | 85,71 % | 90,91 % |
| VPassMarketplace | 98,26 % | 93,83 % | 79,07 % | 93,75 % |
| VehicleHistory | 96,08 % | 95,38 % | 87,50 % | 100 % |
| VehiclePassport | 97,65 % | 95,41 % | 75,00 % | 95,24 % |
| **Total** | **90,51 %** | **87,03 %** | **81,73 %** | **93,26 %** |

Slither: 18 avisos en 6 detectores, los mismos falsos positivos o de estilo ya revisados en la sección 4.2 (desaparece `unindexed-event-address`). Informe completo en `slither-informe-v2.txt`.

**Si algún día se despliega la v2**, la web tendría que cambiar la llamada a `buy` para pasar también el precio, y el admin tendría que aprobar el EURC con `setPaymentToken` antes de aceptar pagos en ese token.

*Auditoría hecha con ayuda de Claude (Anthropic). Herramientas: Slither 0.11, Foundry 1.10, npm audit.*
