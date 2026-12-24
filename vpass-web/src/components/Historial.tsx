"use client";

import { useReadContracts } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { registryAbi } from "@/config/abis";
import { TIPOS_REGISTRO, fecha, km, short } from "@/lib/vpass";

// Un registro tal y como lo devuelve VehicleHistory.records()
export type Registro = {
  kind: number;
  odometerKm: number;
  timestamp: bigint;
  issuer: `0x${string}`;
  docHash: `0x${string}`;
  docCid: string;
  refIndex: number;
};

// Línea de tiempo del historial, del más reciente al más antiguo.
export function Historial({ registros }: { registros: readonly Registro[] }) {
  // Pedimos al EntityRegistry el nombre de cada entidad que firmó un registro (una llamada por registro)
  const nombres = useReadContracts({
    contracts: registros.map((r) => ({
      address: CONTRACTS.entityRegistry,
      abi: registryAbi,
      functionName: "entity",
      args: [r.issuer],
    })),
  });

  if (registros.length === 0) {
    return <p className="text-suave">Este coche todavía no tiene registros en su historial.</p>;
  }

  // Copiamos la lista con su posición original y le damos la vuelta (más reciente primero)
  const lista = registros.map((r, i) => ({ ...r, i })).reverse();

  return (
    <ol className="flex flex-col">
      {lista.map((r) => {
        const tipo = TIPOS_REGISTRO[r.kind];
        const entidad = nombres.data?.[r.i]?.result;
        const quien = entidad?.name || (tipo?.tipo === "OwnershipChange" ? "VPass (automático)" : short(r.issuer));
        const ultimo = r.i === 0;
        return (
          <li key={r.i} className="relative flex gap-5 pb-7">
            {!ultimo && <span aria-hidden className="absolute bottom-0 left-[19px] top-11 w-px bg-white/10" />}
            <span className="flex h-10 w-10 flex-none items-center justify-center rounded-full border border-white/15 bg-white/[0.03]">
              <span className="h-2 w-2 rounded-full" style={{ background: tipo?.color, boxShadow: `0 0 14px ${tipo?.color}` }} />
            </span>
            <div className="flex min-w-0 flex-1 flex-wrap justify-between gap-x-6 gap-y-2 rounded-[18px] border border-linea bg-white/[0.02] px-5 py-4">
              <div className="flex min-w-0 flex-col gap-1.5">
                <div className="flex flex-wrap items-center gap-2.5">
                  <span className="font-medium">{tipo?.nombre ?? "Registro"}</span>
                  <span className="rounded-full bg-white/5 px-2.5 py-0.5 text-xs text-suave">{tipo?.tipo}</span>
                </div>
                <span className="text-sm text-suave">
                  {quien} <span className="text-menta">· verificado</span>
                </span>
                {r.docHash !== "0x0000000000000000000000000000000000000000000000000000000000000000" && (
                  <span className="font-mono text-xs text-tenue">doc {short(r.docHash)}</span>
                )}
              </div>
              <div className="flex flex-col items-end gap-1 text-sm">
                <span>{fecha(r.timestamp)}</span>
                <span className="font-mono text-suave">{r.odometerKm ? `${km(r.odometerKm)} km` : "—"}</span>
              </div>
            </div>
          </li>
        );
      })}
    </ol>
  );
}