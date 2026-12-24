"use client";

import { useQuery } from "@tanstack/react-query";
import { usePublicClient, useReadContracts } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { buscarEventos, huella } from "@/lib/eventos";
import { marketAbi, passportAbi } from "@/config/abis";
import { leerTokenURI } from "@/lib/metadata";

// Estados del enum State de VPassMarketplace.sol
export const ESTADO_ANUNCIO = ["—", "En venta", "Pagado (escrow)", "En disputa", "Vendido", "Reembolsado", "Cancelado"] as const;

// 1) Busca los eventos Listed del marketplace para saber QUÉ coches se han anunciado alguna vez.
// 2) Para cada uno lee el anuncio actual, el coche y su ficha.
export function useAnuncios() {
  const cliente = usePublicClient();
  const eventos = useQuery({
    queryKey: ["anuncios-listed"],
    retry: 2,
    queryFn: async () => {
      // Eventos Listed (en lib/eventos.ts se explica por qué se buscan en Blockscout)
      const logs = await buscarEventos(cliente, CONTRACTS.marketplace, huella("Listed(uint256,address,address,uint256,uint32)"));
      // topics[1] es el tokenId (es "indexed" en el evento). Sin repetir: un coche puede anunciarse varias veces
      return [...new Set(logs.map((l) => BigInt(l.topics[1]!).toString()))].map((t) => BigInt(t));
    },
  });

  const ids = eventos.data ?? [];

  // 3 lecturas por coche: anuncio, datos del coche y ficha (tokenURI)
  const lecturas = useReadContracts({
    contracts: ids.flatMap((id) => [
      { address: CONTRACTS.marketplace, abi: marketAbi, functionName: "listings", args: [id] } as const,
      { address: CONTRACTS.vehiclePassport, abi: passportAbi, functionName: "vehicle", args: [id] } as const,
      { address: CONTRACTS.vehiclePassport, abi: passportAbi, functionName: "tokenURI", args: [id] } as const,
    ]),
    query: { enabled: ids.length > 0 },
  });

  const anuncios = ids.flatMap((tokenId, i) => {
    const l = lecturas.data?.[i * 3]?.result as
      | readonly [`0x${string}`, `0x${string}`, `0x${string}`, bigint, number, number, bigint, bigint, number]
      | undefined;
    const coche = lecturas.data?.[i * 3 + 1]?.result as { vin: string; odometerKm: number } | undefined;
    const uri = lecturas.data?.[i * 3 + 2]?.result as string | undefined;
    if (!l || !coche) return [];
    const [seller, buyer, , price, deliveryDays, , fundedAt, deadline, state] = l;
    return [{ tokenId, seller, buyer, price, deliveryDays, fundedAt, deadline, state, coche, ficha: leerTokenURI(uri) }];
  });

  return {
    anuncios,
    cargando: eventos.isLoading || lecturas.isLoading,
    error: eventos.error ?? lecturas.error,
    recargar: () => {
      eventos.refetch();
      lecturas.refetch();
    },
  };
}

export type Anuncio = ReturnType<typeof useAnuncios>["anuncios"][number];