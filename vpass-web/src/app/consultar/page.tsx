"use client";

import { useState } from "react";
import { useReadContract, useReadContracts } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { historyAbi, passportAbi } from "@/config/abis";
import { isValidVin, vinToTokenId, fecha, km, short } from "@/lib/vpass";
import { PassportCard } from "@/components/PassportCard";
import { KmChart } from "@/components/KmChart";
import { Historial } from "@/components/Historial";
import { leerTokenURI } from "@/lib/metadata";

export default function ConsultarPage() {
  const [texto, setTexto] = useState(""); // lo que escribes en la caja
  const [vin, setVin] = useState(""); // el VIN que se busca al pulsar "Buscar"

  const tokenId = vin ? vinToTokenId(vin) : undefined;

  // 1) ¿Existe un pasaporte para este VIN?
  const existe = useReadContract({
    address: CONTRACTS.vehiclePassport,
    abi: passportAbi,
    functionName: "exists",
    args: tokenId !== undefined ? [tokenId] : undefined,
    query: { enabled: tokenId !== undefined },
  });

  // 2) Si existe: datos del coche, dueño e historial (3 lecturas a la vez)
  const datos = useReadContracts({
    contracts: [
      { address: CONTRACTS.vehiclePassport, abi: passportAbi, functionName: "vehicle", args: [tokenId ?? BigInt(0)] },
      { address: CONTRACTS.vehiclePassport, abi: passportAbi, functionName: "ownerOf", args: [tokenId ?? BigInt(0)] },
      { address: CONTRACTS.vehicleHistory, abi: historyAbi, functionName: "records", args: [tokenId ?? BigInt(0)] },
      { address: CONTRACTS.vehiclePassport, abi: passportAbi, functionName: "tokenURI", args: [tokenId ?? BigInt(0)] },
    ],
    query: { enabled: existe.data === true },
  });

  const coche = datos.data?.[0]?.result;
  const dueno = datos.data?.[1]?.result;
  const registros = datos.data?.[2]?.result ?? [];
  const ficha = leerTokenURI(datos.data?.[3]?.result); // marca, modelo... (puede ser null)

  // Kilómetros para la gráfica: los de cada registro que tenga lectura (0 = sin lectura)
  const puntosKm = registros.filter((r) => r.odometerKm > 0).map((r) => r.odometerKm);

  function buscar(e: React.FormEvent) {
    e.preventDefault(); // evita que el formulario recargue la página
    setVin(texto.trim().toUpperCase());
  }

  const vinMal = vin !== "" && !isValidVin(vin);

  return (
    <div className="flex flex-col gap-10">
      {/* Cabecera + buscador */}
      <section className="flex flex-col gap-6">
        <h1 className="text-6xl font-semibold tracking-[-0.035em]">
          Consultar <span className="font-serif font-normal">un coche.</span>
        </h1>
        <form
          onSubmit={buscar}
          className="flex max-w-xl items-center gap-2 rounded-full border border-white/15 bg-white/[0.04] py-1.5 pl-6 pr-1.5"
        >
          <label htmlFor="vin" className="sr-only">VIN</label>
          <input
            id="vin"
            value={texto}
            onChange={(e) => setTexto(e.target.value)}
            placeholder="Escribe el VIN · 17 caracteres"
            className="h-12 min-w-0 flex-1 bg-transparent font-mono tracking-wider outline-none placeholder:text-tenue"
          />
          <button className="h-12 rounded-full bg-menta px-6 font-medium text-menta-oscuro transition-transform active:scale-[0.98]">
            Buscar
          </button>
        </form>
      </section>

      {/* Mensajes */}
      {vinMal && <p className="text-amber-400">Ese VIN no es válido: deben ser 17 caracteres, sin I, O ni Q.</p>}
      {existe.isLoading && <p className="text-suave">Buscando en la blockchain…</p>}
      {existe.data === false && !vinMal && <p className="text-suave">No hay ningún pasaporte para el VIN {vin}.</p>}
      {existe.error && <p className="text-red-400">No se pudo leer de Sepolia. Revisa tu conexión o el nodo RPC.</p>}

      {/* Resultado */}
      {coche && dueno && (
        <>
          <section className="grid gap-4 lg:grid-cols-12">
            <div className="lg:col-span-5">
              <PassportCard
                titulo={ficha ? `${ficha.marca} ${ficha.modelo}` : undefined}
                subtitulo={ficha ? [ficha.anio, ficha.combustible].filter(Boolean).join(" · ") : undefined}
                vin={coche.vin} odometerKm={coche.odometerKm} status={coche.status} owner={dueno} />
            </div>
            <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5 lg:col-span-7">
              <div className="grid h-full grid-cols-2 content-start gap-3 rounded-[22px] bg-superficie p-7">
                <Dato titulo="Kilómetros" valor={`${km(coche.odometerKm)} km`} />
                <Dato titulo="Última ITV" valor={coche.lastInspection ? fecha(coche.lastInspection) : "Ninguna"} />
                <Dato titulo="Dado de alta" valor={fecha(coche.mintedAt)} />
                <Dato titulo="Dado de alta por" valor={short(coche.mintedBy)} mono />
              </div>
            </div>
          </section>

          <section className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5">
            <div className="flex flex-col gap-4 rounded-[22px] bg-superficie p-7">
              <h2 className="text-xl font-semibold tracking-tight">Evolución del cuentakilómetros</h2>
              <KmChart puntos={puntosKm} />
            </div>
          </section>

          <section className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5">
            <div className="flex flex-col gap-7 rounded-[22px] bg-superficie p-8">
              <h2 className="text-2xl font-semibold tracking-tight">
                Historial <span className="font-normal text-tenue">· {registros.length} registros</span>
              </h2>
              <Historial registros={registros} />
            </div>
          </section>
        </>
      )}
    </div>
  );
}

// Casilla pequeña de dato (título + valor)
function Dato({ titulo, valor, mono }: { titulo: string; valor: string; mono?: boolean }) {
  return (
    <div className="flex flex-col gap-1.5 rounded-[18px] border border-linea bg-white/[0.03] px-5 py-4">
      <span className="text-[11px] uppercase tracking-[0.16em] text-tenue">{titulo}</span>
      <span className={`text-xl font-medium tracking-tight ${mono ? "font-mono text-base" : ""}`}>{valor}</span>
    </div>
  );
}