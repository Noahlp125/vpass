"use client";

import { useState } from "react";
import { isAddress } from "viem";
import { useSimulateContract, useWaitForTransactionReceipt, useWriteContract } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { passportAbi } from "@/config/abis";
import { isValidVin } from "@/lib/vpass";
import { crearTokenURI } from "@/lib/metadata";
import { PassportCard } from "@/components/PassportCard";
import { FotoCoche } from "@/components/FotoCoche";
import { COLORES_COCHE } from "@/lib/colores";
import { RoleBanner, useEntidad } from "@/components/RoleBanner";

export default function ConcesionarioPage() {
  // Un único objeto con todos los campos del formulario
  const [form, setForm] = useState({
    vin: "",
    marca: "",
    modelo: "",
    anio: "",
    combustible: "Gasolina",
    color: "Gris grafito",
    km: "0",
    owner: "",
  });
  // Función que cambia un campo concreto: cambiar("marca") devuelve el onChange para ese campo
  const cambiar = (campo: keyof typeof form) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) =>
    setForm({ ...form, [campo]: e.target.value });

  const { activa, tipo } = useEntidad();
  const puedeCrear = activa && tipo === 1; // 1 = Concesionario

  const vin = form.vin.trim().toUpperCase();
  const vinOk = isValidVin(vin);
  const ownerOk = isAddress(form.owner.trim());
  const listo = puedeCrear && vinOk && ownerOk && form.marca !== "" && form.modelo !== "";

  // 1) SIMULAR: preguntamos al contrato "¿esto funcionaría?" sin gastar nada.
  //    Si el VIN ya existe o no tienes permiso, nos enteramos ANTES de firmar.
  const simulacion = useSimulateContract({
    address: CONTRACTS.vehiclePassport,
    abi: passportAbi,
    functionName: "mint",
    args: [
      form.owner.trim() as `0x${string}`,
      vin,
      Number(form.km), // uint32
      crearTokenURI(vin, form), // metadatos del coche
    ],
    query: { enabled: listo },
  });

  // 2) ESCRIBIR: abre MetaMask para firmar la transacción
  const escribir = useWriteContract();
  // 3) ESPERAR: a que la transacción entre en un bloque
  const recibo = useWaitForTransactionReceipt({ hash: escribir.data });
  const creado = recibo.data?.status === "success";

  function crear(e: React.FormEvent) {
    e.preventDefault();
    if (simulacion.data) escribir.writeContract(simulacion.data.request);
  }

  // El error que haya: primero el de la simulación, si no el de la firma
  const error = simulacion.error ?? escribir.error;

  return (
    <div className="flex flex-col gap-10">
      <section className="flex flex-col gap-5">
        <h1 className="text-6xl font-semibold tracking-[-0.035em]">
          Crear un <span className="font-serif font-normal">pasaporte.</span>
        </h1>
        <p className="max-w-xl text-lg leading-relaxed text-suave">
          Da de alta un coche nuevo. Cada VIN solo puede tener un pasaporte, y queda firmado por tu concesionario.
        </p>
      </section>

      <RoleBanner necesita={[1]} />

      <section className="grid items-start gap-5 lg:grid-cols-12">
        {/* Formulario (doble borde) */}
        <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5 lg:col-span-7">
          <form onSubmit={crear} className="flex flex-col gap-5 rounded-[22px] bg-superficie p-8">
            <h2 className="text-xl font-semibold tracking-tight">Datos del vehículo</h2>

            <Campo id="vin" etiqueta="VIN · 17 caracteres, sin I, O ni Q" valor={form.vin} onChange={cambiar("vin")} mono
              aviso={form.vin && !vinOk ? "VIN no válido" : undefined} />
            <div className="grid gap-3.5 sm:grid-cols-3">
              <Campo id="marca" etiqueta="Marca" valor={form.marca} onChange={cambiar("marca")} />
              <Campo id="modelo" etiqueta="Modelo" valor={form.modelo} onChange={cambiar("modelo")} />
              <Campo id="anio" etiqueta="Año" valor={form.anio} onChange={cambiar("anio")} />
            </div>
            <div className="grid gap-3.5 sm:grid-cols-2">
              <div className="flex flex-col gap-2">
                <label htmlFor="comb" className="text-[13px] font-medium text-suave">Combustible</label>
                <select id="comb" value={form.combustible} onChange={cambiar("combustible")} className={estiloCampo}>
                  <option>Gasolina</option><option>Diésel</option><option>Híbrido</option><option>Eléctrico</option>
                </select>
              </div>
              <Campo id="km" etiqueta="Kilómetros de entrega" valor={form.km} onChange={cambiar("km")} mono tipo="number" />
            </div>
            {/* Color de carrocería: círculos como en los configuradores de coches */}
            <div className="flex flex-col gap-2.5">
              <span className="text-[13px] font-medium text-suave">
                Color exterior · <span className="text-texto">{form.color}</span>
              </span>
              <div className="flex flex-wrap gap-3">
                {COLORES_COCHE.map((c) => (
                  <button
                    key={c.id}
                    type="button"
                    title={c.nombre}
                    aria-label={c.nombre}
                    onClick={() => setForm({ ...form, color: c.nombre })}
                    className={`h-10 w-10 rounded-full p-[3px] transition-transform active:scale-95 ${
                      form.color === c.nombre ? "ring-2 ring-menta" : "ring-1 ring-white/15 hover:ring-white/40"
                    }`}
                  >
                    <span
                      className="block h-full w-full rounded-full shadow-[inset_0_-6px_10px_rgba(0,0,0,0.35),inset_0_4px_8px_rgba(255,255,255,0.35)]"
                      style={{ background: c.hex }}
                    />
                  </button>
                ))}
              </div>
            </div>

            <Campo id="owner" etiqueta="Wallet del primer propietario" valor={form.owner} onChange={cambiar("owner")} mono
              placeholder="0x…" aviso={form.owner && !ownerOk ? "Dirección no válida" : undefined} />

            <div className="flex flex-wrap items-center gap-4 pt-1">
              <button
                disabled={!simulacion.data || escribir.isPending || recibo.isLoading}
                className="h-12 rounded-full bg-menta px-7 font-medium text-menta-oscuro transition-transform active:scale-[0.98] disabled:opacity-40"
              >
                {escribir.isPending ? "Firma en MetaMask…" : recibo.isLoading ? "Creando…" : "Crear pasaporte"}
              </button>
              <span className="text-sm text-tenue">MetaMask te pedirá firmar la transacción.</span>
            </div>

            {/* Resultado de la transacción */}
            {creado && (
              <p className="rounded-2xl bg-menta/10 px-4 py-3 text-sm text-menta">
                ¡Pasaporte creado! Búscalo en <a href="/consultar" className="underline">Consultar</a> con el VIN {vin}.{" "}
                <a href={`https://sepolia.etherscan.io/tx/${escribir.data}`} target="_blank" rel="noreferrer" className="underline">
                  Ver transacción
                </a>
              </p>
            )}
            {error && <p className="text-sm text-red-400">{mensajeError(error.message)}</p>}
            {recibo.data?.status === "reverted" && <p className="text-sm text-red-400">La transacción ha fallado en la blockchain.</p>}
          </form>
        </div>

        {/* Vista previa en directo */}
        <div className="flex flex-col gap-3.5 lg:col-span-5">
          <span className="text-[11px] uppercase tracking-[0.2em] text-tenue">Vista previa del NFT</span>
          {/* Ficha estilo catálogo: foto de estudio + datos principales */}
          <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5">
            <div className="flex flex-col gap-5 rounded-[22px] bg-superficie p-5">
              <div className="flex items-start justify-between gap-3 px-1">
                <div className="flex flex-col gap-0.5">
                  <span className="text-lg font-semibold tracking-tight">{`${form.marca} ${form.modelo}`.trim() || "Marca y modelo"}</span>
                  <span className="text-[13px] text-suave">{[form.anio, form.combustible].filter(Boolean).join(" · ")}</span>
                </div>
                <span className="rounded-full bg-menta/10 px-3 py-1 text-xs font-medium text-menta">Nuevo</span>
              </div>
              <FotoCoche color={form.color} />
              <div className="grid grid-cols-3 divide-x divide-white/10 text-center">
                <Dato valor={(Number(form.km) || 0).toLocaleString("es-ES")} unidad="km" texto="Kilometraje" />
                <Dato valor={form.anio || "—"} texto="Año" />
                <Dato valor={form.combustible} texto="Combustible" />
              </div>
            </div>
          </div>
          <PassportCard
            titulo={`${form.marca} ${form.modelo}`.trim() || undefined}
            subtitulo={[form.anio, form.combustible].filter(Boolean).join(" · ")}
            vin={vin || "—"}
            odometerKm={Number(form.km) || 0}
            status={0}
            owner={ownerOk ? form.owner.trim() : ""}
          />
        </div>
      </section>
    </div>
  );
}

// Un dato grande con su etiqueta debajo (como "320 mi · Range")
function Dato({ valor, unidad, texto }: { valor: string; unidad?: string; texto: string }) {
  return (
    <div className="flex flex-col gap-0.5 px-2">
      <span className="text-xl font-medium tracking-tight">
        {valor}
        {unidad && <span className="ml-0.5 text-xs text-suave">{unidad}</span>}
      </span>
      <span className="text-xs text-tenue">{texto}</span>
    </div>
  );
}

// Traduce los errores más típicos a un mensaje claro
function mensajeError(msg: string) {
  if (msg.includes("User rejected")) return "Has cancelado la firma en MetaMask.";
  if (msg.includes("AlreadyMinted")) return "Ese VIN ya tiene pasaporte.";
  if (msg.includes("NotMinter")) return "Tu wallet no tiene permiso de concesionario.";
  if (msg.includes("InvalidVin")) return "El contrato dice que el VIN no es válido.";
  return "No se pudo crear el pasaporte. Mira la consola del navegador (F12) para más detalle.";
}

const estiloCampo =
  "h-13 w-full rounded-[14px] border border-linea bg-[#0A0B0D] px-4 text-[15px] text-texto outline-none focus:border-menta/50";

// Campo de formulario reutilizable (etiqueta + caja + aviso opcional)
function Campo(props: {
  id: string;
  etiqueta: string;
  valor: string;
  onChange: (e: React.ChangeEvent<HTMLInputElement>) => void;
  mono?: boolean;
  tipo?: string;
  placeholder?: string;
  aviso?: string;
}) {
  return (
    <div className="flex min-w-0 flex-col gap-2">
      <label htmlFor={props.id} className="text-[13px] font-medium text-suave">{props.etiqueta}</label>
      <input
        id={props.id}
        type={props.tipo ?? "text"}
        value={props.valor}
        onChange={props.onChange}
        placeholder={props.placeholder}
        className={`${estiloCampo} ${props.mono ? "font-mono text-sm tracking-wide" : ""}`}
      />
      {props.aviso && <span className="text-xs text-amber-400">{props.aviso}</span>}
    </div>
  );
}