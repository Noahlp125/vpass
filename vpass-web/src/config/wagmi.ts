import { createConfig, fallback, http } from "wagmi";
import { sepolia } from "wagmi/chains";
import { injected } from "wagmi/connectors";

// Nodos para LEER de Sepolia. Son gratuitos y públicos, y por eso a veces limitan
// (error 429 = "demasiadas peticiones"). Con fallback(), si uno falla se usa el siguiente.
// Si en .env.local pones tu propia URL (Alchemy, Infura...), se prueba la primera.
const nodos = [
  process.env.NEXT_PUBLIC_SEPOLIA_RPC_URL,
  "https://ethereum-sepolia-rpc.publicnode.com",
  "https://sepolia.drpc.org",
].filter((url): url is string => !!url);

// Configuración de wagmi: en qué red trabajamos y cómo nos conectamos.
export const config = createConfig({
  chains: [sepolia], // solo Sepolia, la red de pruebas donde están tus contratos
  connectors: [injected()], // "injected" = la wallet del navegador (Rabby, MetaMask...)
  transports: {
    [sepolia.id]: fallback(nodos.map((url) => http(url))),
  },
  ssr: true, // necesario porque Next.js pinta la página también en el servidor
});
