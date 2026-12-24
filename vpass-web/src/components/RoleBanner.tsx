"use client";

import { useConnection, useReadContract } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { registryAbi } from "@/config/abis";

// Tipos de entidad, en el mismo orden que el enum EntityKind de EntityRegistry.sol
export const TIPOS_ENTIDAD = ["Ninguno", "Concesionario", "Taller", "ITV", "Aseguradora", "Árbitro"] as const;

// Hook propio: lee del EntityRegistry quién es la wallet conectada.
export function useEntidad() {
  const { address } = useConnection();
  const lectura = useReadContract({
    address: CONTRACTS.entityRegistry,
    abi: registryAbi,
    functionName: "entity",
    args: address ? [address] : undefined,
    query: { enabled: !!address },
  });
  const e = lectura.data;
  return {
    address,
    cargando: lectura.isLoading,
    tipo: e?.kind ?? 0, // 0 = no registrada
    nombre: e?.name ?? "",
    activa: !!e && e.kind !== 0 && e.revokedAt === BigInt(0),
  };
}

// Franja verde "Wallet verificada como ..." o aviso si no tiene permiso.
// `necesita` = qué tipo de entidad hace falta para esta página (1 = Concesionario, 2 = Taller...)
export function RoleBanner({ necesita }: { necesita: number[] }) {
  const { address, cargando, tipo, nombre, activa } = useEntidad();

  if (!address) return <Aviso texto="Conecta tu wallet (arriba a la derecha) para continuar." />;
  if (cargando) return <Aviso texto="Comprobando tu wallet en el EntityRegistry…" />;
  if (!activa || !necesita.includes(tipo)) {
    const quien = necesita.map((t) => TIPOS_ENTIDAD[t]).join(" / ");
    return <Aviso texto={`Esta wallet no está registrada como ${quien}. Pide al administrador que la dé de alta.`} />;
  }

  return (
    <div className="flex flex-wrap items-center justify-between gap-3 rounded-full border border-menta/20 bg-menta/[0.06] py-3.5 pl-5 pr-3.5">
      <span className="text-[15px]">
        Wallet verificada como <strong className="font-semibold text-menta">{TIPOS_ENTIDAD[tipo]}</strong>
        <span className="text-tenue"> · </span>
        {nombre}
      </span>
      <span className="rounded-full bg-white/5 px-3 py-1.5 font-mono text-xs text-suave">EntityRegistry · rol activo</span>
    </div>
  );
}

function Aviso({ texto }: { texto: string }) {
  return (
    <div className="rounded-full border border-amber-400/25 bg-amber-400/[0.06] px-5 py-3.5 text-[15px] text-amber-200">{texto}</div>
  );
}