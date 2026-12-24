import { keccak256, toBytes, toHex, type PublicClient } from "viem";
import { DEPLOY_BLOCK } from "@/config/contracts";

// Los nodos públicos de Sepolia BORRAN los eventos antiguos (solo guardan unos 2 días).
// Por eso los eventos se buscan en Blockscout, un explorador gratuito que guarda todo
// y no pide clave. Si Blockscout falla, miramos solo los bloques recientes en el nodo.
const BLOCKSCOUT = "https://eth-sepolia.blockscout.com/api";

// "Huella" (topic0) de un evento: keccak256 de su firma, p. ej. "Listed(uint256,address,address,uint256,uint32)"
export const huella = (firma: string) => keccak256(toBytes(firma));

type Log = { topics: (string | null)[] };

// Devuelve los logs de un evento de un contrato, desde el despliegue hasta hoy.
export async function buscarEventos(cliente: PublicClient | undefined, contrato: string, topic0: string): Promise<Log[]> {
  try {
    const url = `${BLOCKSCOUT}?module=logs&action=getLogs&fromBlock=${DEPLOY_BLOCK}&toBlock=latest&address=${contrato}&topic0=${topic0}`;
    const j = await (await fetch(url)).json();
    if (j.status !== "1" && j.message !== "No records found") throw new Error(j.message);
    return j.result ?? [];
  } catch {
    if (!cliente) throw new Error("Sin conexión con Sepolia");
    const ultimo = await cliente.getBlockNumber();
    const desde = ultimo - BigInt(9000) > DEPLOY_BLOCK ? ultimo - BigInt(9000) : DEPLOY_BLOCK;
    return (await cliente.request({
      method: "eth_getLogs",
      params: [{ address: contrato as `0x${string}`, fromBlock: toHex(desde), toBlock: "latest", topics: [topic0 as `0x${string}`] }],
    })) as Log[];
  }
}