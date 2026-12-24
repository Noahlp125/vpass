// Direcciones de los contratos de VPass desplegados en Sepolia.
// Son públicas: cualquiera puede verlas en Etherscan.
export const CONTRACTS = {
  entityRegistry: "0x029b94559913f8bf452cea16fc57285564458f5a",
  vehiclePassport: "0x169944a918BB778A59fe0Eefcf5C6B10BaB86940",
  vehicleHistory: "0x20642eac0dd2edbcc63ec0d27f8353294dc6698a",
  marketplace: "0x1128f6860D7545Bf307cDd5EaD38818cf86775Dc",
} as const;

// Bloque en el que se desplegaron los contratos: para buscar eventos (anuncios) desde ahí, no desde el principio de Sepolia.
export const DEPLOY_BLOCK = BigInt(12331886);