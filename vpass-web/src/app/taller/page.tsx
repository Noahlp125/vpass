"use client";

import { useEffect, useState } from "react";
import { keccak256 } from "viem";
import { useSimulateContract, useWaitForTransactionReceipt, useWriteContract } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { historyAbi } from "@/config/abis";
import { km as formatoKm } from "@/lib/vpass";
import { useVehiculo } from "@/hooks/useVehiculo";
import { RoleBanner, useEntidad } from "@/components/RoleBanner";
import { KmChart } from "@/components/KmChart";

// Tipos de registro que se pueden añadir desde aquí, y qué entidad puede firmar cada uno.
// kind = posición en el enum EventType de VehicleHistory.sol; entidad = posición en EntityKind.
const TIPOS = [
  { kind: 0, nombre: "Revisión", detalle: "Mantenimiento periódico", entidad: 2 },
  { kind: 1, nombre: "Reparación", detalle: "Avería, chapa o pintura", entidad: 2 },
  { kind: 2, nombre: "ITV", detalle: "Solo estaciones ITV", entidad: 3 },
  { kind: 3, nombre: "Siniestro", detalle: "Solo aseguradoras", entidad: 4 },
];

export default function TallerPage() {
  const [texto, setTexto] = useState("");
  const [vin, setVin] = useState("");
  const [kind, setKind] = useState<number | null>(null);
  const [km, setKm] = useState("");
  const [doc, setDoc] = useState<{ nombre: string; hash: `0x${string}` } | null>(null);

  const { tipo: miEntidad } = useEntidad();
  const v = useVehiculo(vin);
  const kmActual = v.coche?.odometerKm ?? 0;
  const kmNuevo = km === "" ? 0 : Number(km); // vacío = 0 = "sin lectura de km"
  const kmMal = kmNuevo !== 0 && kmNuevo < kmActual;

  // Al elegir un archivo calculamos su huella (hash). El archivo NO se sube a ningún sitio:
  // en la blockchain solo queda el hash, que sirve para demostrar que el PDF no se ha cambiado.
  async function elegirArchivo(e: React.ChangeEvent<HTMLInputElement>) {
    const archivo = e.target.files?.[0];
    if (!archivo) return setDoc(null);
    const bytes = new Uint8Array(await archivo.arrayBuffer());
    setDoc({ nombre: archivo.name, hash: keccak256(bytes) });
  }

  const listo = v.existe === true && kind !== null && doc !== null && !kmMal;

  // Simular → firmar → esperar (igual que en el W3)
  const simulacion = useSimulateContract({
    address: CONTRACTS.vehicleHistory,
    abi: historyAbi,
    functionName: "addRecord",
    args: [v.tokenId, kind ?? 0, kmNuevo, doc?.hash ?? "0x", ""],
    query: { enabled: listo },
  });
  const escribir = useWriteContract();
  const recibo = useWaitForTransactionReceipt({ hash: escribir.data });
  const guardado = recibo.data?.status === "success";
  const error = simulacion.error ?? escribir.error;

  // Cuando se guarda, volvemos a leer el coche para que la gráfica se actualice
  const recargar = v.recargar;
  useEffect(() => {
    if (guardado) recargar();
  }, [guardado, recargar]);

  function buscar(e: React.FormEvent) {
    e.preventDefault();
    setVin(texto.trim().toUpperCase());
  }

  function guardar(e: React.FormEvent) {
    e.preventDefault();
    if (simulacion.data) escribir.writeContract(simulacion.data.request);
  }

  const puntosKm = v.registros.filter((r) => r.odometerKm > 0).map((r) => r.odometerKm);

  return (
    <div className="flex flex-col gap-10">
      <section className="flex flex-col gap-5">
        <h1 className="text-6xl font-semibold tracking-[-0.035em]">
          Añadir un <span className="font-serif font-normal">registro.</span>
        </h1>
        <p className="max-w-xl text-lg leading-relaxed text-suave">
          Cada evento queda firmado con tu wallet y enlazado a la huella de su documento.
        </p>
      </section>

      <RoleBanner necesita={[2, 3, 4]} />

      <section className="grid items-start gap-5 lg:grid-cols-12">
        {/* Formulario */}
        <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5 lg:col-span-7">
          <div className="flex flex-col gap-6 rounded-[22px] bg-superficie p-8">
            {/* 1. Buscar coche */}
            <form onSubmit={buscar} className="flex items-center gap-2 rounded-full border border-linea bg-white/[0.04] py-1.5 pl-5 pr-1.5">
              <label htmlFor="vin" className="sr-only">VIN</label>
              <input id="vin" value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="VIN del coche"
                className="h-11 min-w-0 flex-1 bg-transparent font-mono tracking-wider outline-none placeholder:text-tenue" />
              <button className="h-11 rounded-full border border-white/15 bg-white/5 px-5 text-sm font-medium">Buscar</button>
            </form>
            {vin && !v.valido && <p className="text-sm text-amber-400">VIN no válido.</p>}
            {v.existe === false && <p className="text-sm text-suave">No hay pasaporte para ese VIN.</p>}

            {v.coche && (
              <form onSubmit={guardar} className="flex flex-col gap-6">
                {/* 2. Tipo de registro */}
                <fieldset className="flex flex-col gap-3">
                  <legend className="mb-3 text-[13px] font-medium text-suave">Tipo de registro</legend>
                  <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
                    {TIPOS.map((t) => {
                      const permitido = t.entidad === miEntidad;
                      const elegido = kind === t.kind;
                      return (
                        <button key={t.kind} type="button" disabled={!permitido} aria-pressed={elegido}
                          onClick={() => setKind(t.kind)}
                          className={`flex min-h-24 flex-col gap-1 rounded-[18px] p-4 text-left transition-colors ${
                            elegido ? "border border-menta/50 bg-menta/[0.07]" : "border border-linea bg-white/[0.02]"
                          } disabled:opacity-40`}>
                          <span className={`font-medium ${elegido ? "text-menta" : ""}`}>{t.nombre}</span>
                          <span className="text-xs text-tenue">{permitido ? t.detalle : "Sin permiso"}</span>
                        </button>
                      );
                    })}
                  </div>
                </fieldset>

                {/* 3. Kilómetros */}
                <div className="flex flex-col gap-2">
                  <label htmlFor="km" className="text-[13px] font-medium text-suave">Kilómetros actuales</label>
                  <input id="km" type="number" value={km} onChange={(e) => setKm(e.target.value)} placeholder={String(kmActual)}
                    className="h-13 rounded-[14px] border border-linea bg-[#0A0B0D] px-4 font-mono outline-none focus:border-menta/50" />
                  <span className={`text-xs ${kmMal ? "text-red-400" : "text-tenue"}`}>
                    {kmMal
                      ? `No puede ser menor que ${formatoKm(kmActual)}: el contrato lo rechazaría.`
                      : `Igual o mayor que ${formatoKm(kmActual)}. Déjalo vacío si este evento no tiene lectura de km.`}
                  </span>
                </div>

                {/* 4. Documento */}
                <div className="flex flex-col gap-2">
                  <label htmlFor="doc" className="text-[13px] font-medium text-suave">Documento justificativo (PDF, foto…)</label>
                  <input id="doc" type="file" onChange={elegirArchivo}
                    className="rounded-[14px] border border-dashed border-white/15 bg-white/[0.02] p-4 text-sm text-suave file:mr-4 file:rounded-full file:border-0 file:bg-white/10 file:px-4 file:py-2 file:text-texto" />
                  {doc && <span className="font-mono text-xs text-tenue">{doc.nombre} · huella {doc.hash.slice(0, 10)}…</span>}
                </div>

                <div className="flex flex-wrap items-center gap-4">
                  <button disabled={!simulacion.data || escribir.isPending || recibo.isLoading}
                    className="h-12 rounded-full bg-menta px-7 font-medium text-menta-oscuro transition-transform active:scale-[0.98] disabled:opacity-40">
                    {escribir.isPending ? "Firma en tu wallet…" : recibo.isLoading ? "Guardando…" : "Firmar y guardar"}
                  </button>
                </div>

                {guardado && (
                  <p className="rounded-2xl bg-menta/10 px-4 py-3 text-sm text-menta">
                    ¡Registro guardado en el historial!{" "}
                    <a href={`https://sepolia.etherscan.io/tx/${escribir.data}`} target="_blank" rel="noreferrer" className="underline">Ver transacción</a>
                  </p>
                )}
                {error && <p className="text-sm text-red-400">{mensajeError(error.message)}</p>}
              </form>
            )}
          </div>
        </div>

        {/* Contexto del coche */}
        {v.coche && (
          <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5 lg:col-span-5">
            <div className="flex flex-col gap-4 rounded-[22px] bg-superficie p-7">
              <span className="text-[11px] uppercase tracking-[0.2em] text-tenue">Vehículo</span>
              <span className="text-xl font-semibold tracking-tight">
                {v.ficha ? `${v.ficha.marca} ${v.ficha.modelo}` : "Vehículo verificado"}
              </span>
              <span className="font-mono text-xs text-suave">{v.coche.vin}</span>
              <span className="text-4xl font-light tracking-[-0.04em]">
                {formatoKm(kmActual)} <span className="text-base tracking-normal text-suave">km · último dato</span>
              </span>
              <KmChart puntos={puntosKm} />
              <span className="text-sm text-tenue">{v.registros.length} registros en el historial</span>
            </div>
          </div>
        )}
      </section>
    </div>
  );
}

function mensajeError(msg: string) {
  if (msg.includes("User rejected") || msg.includes("User denied")) return "Has cancelado la firma.";
  if (msg.includes("OdometerRollback")) return "Los kilómetros no pueden bajar.";
  if (msg.includes("NotAuthorized")) return "Tu wallet no puede firmar este tipo de registro.";
  if (msg.includes("VehicleNotWritable")) return "Este coche está dado de baja: ya no admite registros.";
  if (msg.includes("MissingDocument")) return "Falta el documento.";
  return "No se pudo guardar el registro. Mira la consola del navegador (F12).";
}