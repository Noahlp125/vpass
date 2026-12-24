import { keccak256, toBytes } from "viem";

// tokenId = keccak256(VIN), exactamente igual que tokenIdOf() en VehiclePassport.sol.
// Lo calculamos aquí para no tener que preguntar a la blockchain.
export function vinToTokenId(vin: string): bigint {
  return BigInt(keccak256(toBytes(vin)));
}

// Misma regla que isValidVin() del contrato: 17 caracteres, números y letras sin I, O ni Q.
export function isValidVin(vin: string): boolean {
  return /^[A-HJ-NPR-Z0-9]{17}$/.test(vin);
}

// Los enum de Solidity llegan como números (0, 1, 2...). Aquí les ponemos nombre.
export const ESTADOS = ["Activo", "Robado", "Dado de baja", "En disputa"] as const;

export const TIPOS_REGISTRO = [
  { nombre: "Revisión", tipo: "Service", color: "#93C5FD" },
  { nombre: "Reparación", tipo: "Repair", color: "#93C5FD" },
  { nombre: "ITV", tipo: "Inspection", color: "#7CF5C8" },
  { nombre: "Siniestro", tipo: "Accident", color: "#FBBF24" },
  { nombre: "Cambio de propietario", tipo: "OwnershipChange", color: "#C4B5FD" },
  { nombre: "Corrección", tipo: "Correction", color: "#A3A3AD" },
] as const;

// 0x4436...4996
export function short(address: string) {
  return `${address.slice(0, 6)}…${address.slice(-4)}`;
}

// Los timestamps de Solidity están en SEGUNDOS; JavaScript usa milisegundos.
export function fecha(timestamp: bigint | number) {
  return new Date(Number(timestamp) * 1000).toLocaleDateString("es-ES", {
    day: "2-digit",
    month: "short",
    year: "numeric",
  });
}

// 48250 → "48.250"
export function km(n: number) {
  return n.toLocaleString("es-ES");
}