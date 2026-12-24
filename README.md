# VPass · Pasaporte digital del vehículo

Proyecto final del máster de desarrollo blockchain. Cada coche es un **NFT ERC-721** identificado por su número de bastidor (VIN). Talleres, ITV, aseguradoras y concesionarios verificados añaden su historial; el **cuentakilómetros solo puede subir**; y la compraventa de segunda mano se hace con un **escrow** que mueve a la vez el NFT y el pago.

## Contratos en Sepolia (v1, verificados en Etherscan)

| Contrato | Dirección |
|---|---|
| EntityRegistry | [0x029b94559913f8bf452cea16fc57285564458f5a](https://sepolia.etherscan.io/address/0x029b94559913f8bf452cea16fc57285564458f5a) |
| VehiclePassport | [0x169944a918BB778A59fe0Eefcf5C6B10BaB86940](https://sepolia.etherscan.io/address/0x169944a918BB778A59fe0Eefcf5C6B10BaB86940) |
| VehicleHistory | [0x20642eac0dd2edbcc63ec0d27f8353294dc6698a](https://sepolia.etherscan.io/address/0x20642eac0dd2edbcc63ec0d27f8353294dc6698a) |
| VPassMarketplace | [0x1128f6860D7545Bf307cDd5EaD38818cf86775Dc](https://sepolia.etherscan.io/address/0x1128f6860D7545Bf307cDd5EaD38818cf86775Dc) |

## Versiones

- **v1** (etiqueta `v1-sepolia`): el código desplegado en Sepolia y usado por la web.
- **v2** (rama `main`): corrige los hallazgos VP-01 a VP-06 de la auditoría. No está desplegada.

## Estructura

```
src/            Contratos (Solidity 0.8.24, OpenZeppelin 5.1)
test/           Tests unitarios, fuzz, invariantes y de auditoría (Foundry)
script/         Script de despliegue
auditoria/      Informe de seguridad (AUDITORIA.md) e informes de Slither
vpass-web/      Web (Next.js 16 + wagmi + viem)
```

## Cómo probarlo

```bash
forge build
forge test                       # 86 tests
forge coverage --report summary

cd vpass-web
npm install
npm run dev                      # http://localhost:3000
```

## Seguridad

Ver [auditoria/AUDITORIA.md](auditoria/AUDITORIA.md): sin hallazgos críticos ni altos; los medios y bajos están corregidos en la v2.

> Proyecto académico en testnet. No usar con dinero real sin una auditoría profesional.
