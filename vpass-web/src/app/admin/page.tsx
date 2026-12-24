"use client";

import { useEffect, useState } from "react";
import { formatEther, isAddress, keccak256, toBytes, zeroHash } from "viem";
import { useConnection, useReadContracts } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { marketAbi, registryAdminAbi } from "@/config/abis";
import { fecha, short } from "@/lib/vpass";
import { TIPOS_ENTIDAD } from "@/components/RoleBanner";
import { useEntidades, type EntidadRegistrada } from "@/hooks/useEntidades";
import { useAnuncios, type Anuncio } from "@/hooks/useAnuncios";
import { useTransaccion } from "@/hooks/useTransaccion";

// Roles de OpenZeppelin AccessControl: el de admin es bytes32(0); el de árbitro es el keccak256 de su nombre
const ROL_ADMIN = zeroHash;
const ROL_ARBITRO = keccak256(toBytes("ARBITER_ROLE"));

// Qué puede hacer cada tipo de entidad (para el panel informativo)
const PERMISOS = [
  { tipo: 1, texto: "Crea pasaportes (mint) de coches nuevos" },
  { tipo: 2, texto: "Añade revisiones y reparaciones" },
  { tipo: 3, texto: "Añade inspecciones ITV" },
  { tipo: 4, texto: "Añade siniestros" },
  { tipo: 5, texto: "Resuelve disputas del marketplace" },
];

export default function AdminPage() {
  const { address } = useConnection();
  const { entidades, cargando, error, recargar } = useEntidades();
  const { anuncios, recargar: recargarAnuncios } = useAnuncios();
  const tx = useTransaccion();

  // ¿La wallet conectada es admin del EntityRegistry? ¿Es árbitro?
  const roles = useReadContracts({
    contracts: [
      { address: CONTRACTS.entityRegistry, abi: registryAdminAbi, functionName: "hasRole", args: [ROL_ADMIN, address!] },
      { address: CONTRACTS.entityRegistry, abi: registryAdminAbi, functionName: "hasRole", args: [ROL_ARBITRO, address!] },
    ],
    query: { enabled: !!address },
  });
  const esAdmin = roles.data?.[0]?.result === true;
  const esArbitro = roles.data?.[1]?.result === true;

  // Cuando una transacción se confirma, volvemos a leer todo
  useEffect(() => {
    if (tx.hecho) {
      recargar();
      recargarAnuncios();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tx.hecho]);

  const activas = entidades.filter((e) => e.activa);
  const disputas = anuncios.filter((a) => a.state === 3);
  const enVenta = anuncios.filter((a) => a.state === 1);

  return (
    <div className="flex flex-col gap-10">
      <section className="flex flex-col gap-5">
        <h1 className="text-6xl font-semibold tracking-[-0.035em]">
          Panel de <span className="font-serif font-normal">control.</span>
        </h1>
        <p className="max-w-xl text-lg leading-relaxed text-suave">
          Quién puede escribir en los pasaportes lo decides tú. Da de alta talleres, concesionarios o ITV, revócalos si
          hacen trampas y resuelve las disputas del marketplace.
        </p>
      </section>

      <BannerRol conectado={!!address} cargando={roles.isLoading} esAdmin={esAdmin} esArbitro={esArbitro} />

      {/* Cifras rápidas */}
      <section className="grid gap-4 sm:grid-cols-3">
        <Cifra numero={activas.length} texto="Entidades activas" />
        <Cifra numero={enVenta.length} texto="Coches en venta" />
        <Cifra numero={disputas.length} texto="Disputas abiertas" alerta={disputas.length > 0} />
      </section>

      {tx.pendiente && <Nota color="suave" texto="Esperando la firma o la confirmación del bloque…" />}
      {tx.hecho && <Nota color="menta" texto="¡Hecho! Operación confirmada." />}
      {tx.error && <Nota color="rojo" texto={tx.error} />}

      {/* Alta + permisos */}
      <section className="grid items-start gap-5 lg:grid-cols-12">
        <div className="lg:col-span-7">
          <FormAlta tx={tx} habilitado={esAdmin} />
        </div>
        <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5 lg:col-span-5">
          <div className="flex flex-col gap-4 rounded-[22px] bg-superficie p-7">
            <span className="text-[11px] uppercase tracking-[0.2em] text-tenue">Tipos y permisos</span>
            {PERMISOS.map((p) => (
              <div key={p.tipo} className="flex items-center justify-between gap-4 border-b border-linea pb-3 last:border-0 last:pb-0">
                <span className="rounded-full bg-white/5 px-3 py-1 text-xs font-medium">{TIPOS_ENTIDAD[p.tipo]}</span>
                <span className="text-right text-sm text-suave">{p.texto}</span>
              </div>
            ))}
            <p className="text-xs leading-relaxed text-tenue">
              Una dirección solo puede tener un tipo. Si revocas una entidad, su historial se conserva, pero ya no puede
              escribir y no puede volver a registrarse con la misma dirección.
            </p>
          </div>
        </div>
      </section>

      {/* Lista de entidades */}
      <section className="flex flex-col gap-5">
        <h2 className="text-3xl font-semibold tracking-tight">
          Entidades <span className="font-light text-tenue">· {entidades.length}</span>
        </h2>
        {cargando && <p className="text-suave">Leyendo el EntityRegistry…</p>}
        {error && (
          <p className="text-sm text-red-400">
            No se pudieron leer las entidades. <button onClick={recargar} className="underline">Reintentar</button>
          </p>
        )}
        <div className="flex flex-col gap-3">
          {entidades.map((e) => (
            <FilaEntidad key={e.direccion} e={e} puedeRevocar={esAdmin && !tx.pendiente} tx={tx} />
          ))}
        </div>
      </section>

      {/* Disputas */}
      <section className="flex flex-col gap-5">
        <h2 className="text-3xl font-semibold tracking-tight">
          Disputas <span className="font-light text-tenue">· {disputas.length}</span>
        </h2>
        {disputas.length === 0 && <p className="text-suave">No hay ninguna disputa abierta. 👌</p>}
        <div className="grid gap-4 md:grid-cols-2">
          {disputas.map((a) => (
            <TarjetaDisputa key={a.tokenId.toString()} a={a} habilitado={esArbitro && !tx.pendiente} tx={tx} />
          ))}
        </div>
      </section>
    </div>
  );
}

// ---------- Formulario de alta ----------
function FormAlta({ tx, habilitado }: { tx: ReturnType<typeof useTransaccion>; habilitado: boolean }) {
  const [direccion, setDireccion] = useState("");
  const [tipo, setTipo] = useState(2);
  const [nombre, setNombre] = useState("");
  const [cif, setCif] = useState("");
  const dirOk = isAddress(direccion.trim());
  const listo = habilitado && dirOk && nombre.trim() !== "";

  function darDeAlta(e: React.FormEvent) {
    e.preventDefault();
    tx.enviar({
      address: CONTRACTS.entityRegistry,
      abi: registryAdminAbi,
      functionName: "registerEntity",
      args: [direccion.trim() as `0x${string}`, tipo, nombre.trim(), cif.trim()],
    });
  }

  return (
    <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5">
      <form onSubmit={darDeAlta} className="flex flex-col gap-5 rounded-[22px] bg-superficie p-8">
        <h2 className="text-xl font-semibold tracking-tight">Dar de alta una entidad</h2>
        <label className={etiqueta}>
          Wallet de la entidad
          <input value={direccion} onChange={(e) => setDireccion(e.target.value)} placeholder="0x…" className={`${campo} font-mono text-sm`} />
          {direccion && !dirOk && <span className="text-xs text-amber-400">Dirección no válida</span>}
        </label>
        <div className="flex flex-col gap-2.5">
          <span className="text-[13px] font-medium text-suave">Tipo</span>
          <div className="flex flex-wrap gap-2">
            {[1, 2, 3, 4, 5].map((t) => (
              <button
                key={t}
                type="button"
                onClick={() => setTipo(t)}
                className={`rounded-full px-4 py-2 text-sm transition-colors ${
                  tipo === t ? "bg-menta text-menta-oscuro" : "bg-white/5 text-suave hover:bg-white/10"
                }`}
              >
                {TIPOS_ENTIDAD[t]}
              </button>
            ))}
          </div>
        </div>
        <div className="grid gap-3.5 sm:grid-cols-[2fr_1fr]">
          <label className={etiqueta}>
            Nombre comercial
            <input value={nombre} onChange={(e) => setNombre(e.target.value)} placeholder="Taller Hermanos Ruiz" className={campo} />
          </label>
          <label className={etiqueta}>
            CIF
            <input value={cif} onChange={(e) => setCif(e.target.value)} placeholder="B12345678" className={`${campo} font-mono text-sm`} />
          </label>
        </div>
        <div className="flex flex-wrap items-center gap-4 pt-1">
          <button
            disabled={!listo || tx.pendiente}
            className="h-12 rounded-full bg-menta px-7 font-medium text-menta-oscuro transition-transform active:scale-[0.98] disabled:opacity-40"
          >
            Dar de alta
          </button>
          <span className="text-sm text-tenue">Recibirá el rol de {TIPOS_ENTIDAD[tipo]} al momento.</span>
        </div>
      </form>
    </div>
  );
}

// ---------- Una fila de la lista de entidades ----------
function FilaEntidad({ e, puedeRevocar, tx }: { e: EntidadRegistrada; puedeRevocar: boolean; tx: ReturnType<typeof useTransaccion> }) {
  const [abierto, setAbierto] = useState(false);
  const [motivo, setMotivo] = useState("");

  return (
    <div className="rounded-[22px] border border-linea bg-white/[0.02] px-6 py-4">
      <div className="flex flex-wrap items-center gap-x-6 gap-y-3">
        <div className="flex min-w-[220px] flex-1 flex-col gap-0.5">
          <span className="font-medium">{e.name}</span>
          <span className="font-mono text-xs text-tenue">
            {short(e.direccion)} · {e.taxId || "sin CIF"}
          </span>
        </div>
        <span className="rounded-full bg-white/5 px-3 py-1 text-xs font-medium">{TIPOS_ENTIDAD[e.kind]}</span>
        <span className="w-28 text-sm text-suave">Alta {fecha(e.registeredAt)}</span>
        <span
          className={`rounded-full px-3 py-1 text-xs font-medium ${
            e.activa ? "bg-menta/10 text-menta" : "bg-red-400/10 text-red-300"
          }`}
        >
          {e.activa ? "Activa" : `Revocada ${fecha(e.revokedAt)}`}
        </span>
        {e.activa && (
          <button
            disabled={!puedeRevocar}
            onClick={() => setAbierto(!abierto)}
            className="rounded-full border border-red-400/30 px-4 py-1.5 text-sm text-red-300 transition-colors hover:bg-red-400/10 disabled:opacity-40"
          >
            Revocar
          </button>
        )}
      </div>
      {abierto && e.activa && (
        <div className="mt-4 flex flex-wrap items-center gap-3 border-t border-linea pt-4">
          <input
            value={motivo}
            onChange={(ev) => setMotivo(ev.target.value)}
            placeholder="Motivo (queda público en la blockchain)"
            className={`${campo} h-11 flex-1`}
          />
          <button
            disabled={!motivo.trim() || !puedeRevocar}
            onClick={() =>
              tx.enviar({
                address: CONTRACTS.entityRegistry,
                abi: registryAdminAbi,
                functionName: "revokeEntity",
                args: [e.direccion, motivo.trim()],
              })
            }
            className="h-11 rounded-full bg-red-400/90 px-5 text-sm font-medium text-black disabled:opacity-40"
          >
            Confirmar revocación
          </button>
        </div>
      )}
    </div>
  );
}

// ---------- Una disputa abierta ----------
function TarjetaDisputa({ a, habilitado, tx }: { a: Anuncio; habilitado: boolean; tx: ReturnType<typeof useTransaccion> }) {
  const resolver = (pagarVendedor: boolean) =>
    tx.enviar({ address: CONTRACTS.marketplace, abi: marketAbi, functionName: "resolve", args: [a.tokenId, pagarVendedor] });

  return (
    <div className="rounded-[28px] border border-amber-400/20 bg-white/[0.02] p-1.5">
      <div className="flex flex-col gap-5 rounded-[22px] bg-superficie p-6">
        <div className="flex items-start justify-between gap-3">
          <div className="flex flex-col gap-1">
            <span className="text-[11px] uppercase tracking-[0.2em] text-amber-300">En disputa</span>
            <span className="text-xl font-semibold tracking-tight">{a.ficha ? `${a.ficha.marca} ${a.ficha.modelo}` : a.coche.vin}</span>
            <span className="font-mono text-xs text-tenue">{a.coche.vin}</span>
          </div>
          <span className="text-2xl font-light tracking-tight">
            {formatEther(a.price)} <span className="text-sm text-suave">ETH</span>
          </span>
        </div>
        <div className="grid grid-cols-2 gap-3 text-sm">
          <div className="flex flex-col gap-0.5 rounded-xl bg-white/[0.03] px-3 py-2.5">
            <span className="text-[11px] text-tenue">Vendedor</span>
            <span className="font-mono">{short(a.seller)}</span>
          </div>
          <div className="flex flex-col gap-0.5 rounded-xl bg-white/[0.03] px-3 py-2.5">
            <span className="text-[11px] text-tenue">Comprador</span>
            <span className="font-mono">{short(a.buyer)}</span>
          </div>
        </div>
        <div className="flex flex-wrap gap-3">
          <button
            disabled={!habilitado}
            onClick={() => resolver(true)}
            className="h-11 rounded-full bg-menta px-5 text-sm font-medium text-menta-oscuro disabled:opacity-40"
          >
            Dar la razón al vendedor
          </button>
          <button
            disabled={!habilitado}
            onClick={() => resolver(false)}
            className="h-11 rounded-full border border-linea px-5 text-sm font-medium hover:bg-white/5 disabled:opacity-40"
          >
            Devolver el dinero al comprador
          </button>
        </div>
        {!habilitado && <span className="text-xs text-tenue">Solo una wallet registrada como Árbitro puede resolver.</span>}
      </div>
    </div>
  );
}

// ---------- Piezas pequeñas ----------
function BannerRol(props: { conectado: boolean; cargando: boolean; esAdmin: boolean; esArbitro: boolean }) {
  if (!props.conectado) return <Nota color="ambar" texto="Conecta tu wallet (arriba a la derecha) para continuar." />;
  if (props.cargando) return <Nota color="suave" texto="Comprobando tus permisos…" />;
  if (!props.esAdmin && !props.esArbitro)
    return <Nota color="ambar" texto="Esta wallet no es administradora ni árbitro. Puedes ver el panel, pero no cambiar nada." />;
  return (
    <div className="flex flex-wrap items-center justify-between gap-3 rounded-full border border-menta/20 bg-menta/[0.06] py-3.5 pl-5 pr-3.5">
      <span className="text-[15px]">
        Wallet verificada como{" "}
        <strong className="font-semibold text-menta">
          {[props.esAdmin && "Administrador", props.esArbitro && "Árbitro"].filter(Boolean).join(" y ")}
        </strong>
      </span>
      <span className="rounded-full bg-white/5 px-3 py-1.5 font-mono text-xs text-suave">AccessControl · rol activo</span>
    </div>
  );
}

function Cifra({ numero, texto, alerta }: { numero: number; texto: string; alerta?: boolean }) {
  return (
    <div className="rounded-[24px] border border-linea bg-white/[0.02] px-6 py-5">
      <span className={`text-5xl font-light tracking-[-0.04em] ${alerta ? "text-amber-300" : ""}`}>{numero}</span>
      <p className="mt-1 text-sm text-suave">{texto}</p>
    </div>
  );
}

function Nota({ texto, color }: { texto: string; color: "menta" | "rojo" | "ambar" | "suave" }) {
  const estilos = {
    menta: "border-menta/20 bg-menta/[0.06] text-menta",
    rojo: "border-red-400/25 bg-red-400/[0.06] text-red-300",
    ambar: "border-amber-400/25 bg-amber-400/[0.06] text-amber-200",
    suave: "border-linea bg-white/[0.02] text-suave",
  };
  return <div className={`rounded-full border px-5 py-3.5 text-[15px] ${estilos[color]}`}>{texto}</div>;
}

const etiqueta = "flex flex-col gap-2 text-[13px] font-medium text-suave";
const campo = "h-12 w-full rounded-[14px] border border-linea bg-[#0A0B0D] px-4 text-[15px] text-texto outline-none focus:border-menta/50";