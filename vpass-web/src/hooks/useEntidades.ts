"use client";

import { useQuery } from "@tanstack/react-query";
import { getAddress } from "viem";
import { usePublicClient, useReadContracts } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { registryAdminAbi } from "@/config/abis";
import { buscarEventos, huella } from "@/lib/eventos";

// Lista de todas las entidades dadas de alta en el EntityRegistry.
// 1) Busca los eventos EntityRegistered → direcciones.  2) Lee la ficha actual de cada una.
export function useEntidades() {
  const cliente = usePublicClient();
  const eventos = useQuery({
    queryKey: ["entidades-registradas"],
    retry: 2,
    queryFn: async () => {
      const logs = await buscarEventos(cliente, CONTRACTS.entityRegistry, huella("EntityRegistered(address,uint8,string,string)"));
      // topics[1] = la dirección (indexed), rellenada con ceros a 32 bytes: nos quedamos con los últimos 20
      return [...new Set(logs.map((l) => getAddress(`0x${l.topics[1]!.slice(-40)}`)))];
    },
  });

  const direcciones = eventos.data ?? [];
  const fichas = useReadContracts({
    contracts: direcciones.map(
      (d) => ({ address: CONTRACTS.entityRegistry, abi: registryAdminAbi, functionName: "entity", args: [d] }) as const,
    ),
    query: { enabled: direcciones.length > 0 },
  });

  const entidades = direcciones.flatMap((direccion, i) => {
    const e = fichas.data?.[i]?.result;
    return e ? [{ direccion, ...e, activa: e.revokedAt === BigInt(0) }] : [];
  });

  return {
    entidades,
    cargando: eventos.isLoading || fichas.isLoading,
    error: eventos.error ?? fichas.error,
    recargar: () => {
      eventos.refetch();
      fichas.refetch();
    },
  };
}

export type EntidadRegistrada = ReturnType<typeof useEntidades>["entidades"][number];