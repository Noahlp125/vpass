"use client";

import { useEffect, useState } from "react";
import { formatEther, parseEther, zeroAddress } from "viem";
import { useConnection, useReadContract } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { marketAbi } from "@/config/abis";
import { isValidVin, km, short, vinToTokenId } from "@/lib/vpass";
import { useAnuncios, ESTADO_ANUNCIO, type Anuncio } from "@/hooks/useAnuncios";
import { useTransaccion } from "@/hooks/useTransaccion";
import { FotoCoche } from "@/components/FotoCoche";

export default function MarketplacePage() {
  const { address } = useConnection();
  const { anuncios, cargando, error: errorAnuncios, recargar } = useAnuncios();
  const tx = useTransaccion(); // una sola transacción a la vez para toda la página

  // Saldo pendiente de retirar (patrón "pull": el contrato guarda el dinero y tú lo retiras)
  const saldo = useReadContract({
    address: CONTRACTS.marketplace,
    abi: marketAbi,
    functionName: "pendingWithdrawals",
    args: [zeroAddress, address ?? zeroAddress],
    query: { enabled: !!address },
  });

  // Cuando una transacción se confirma, volvemos a leer todo
  const recargarSaldo = saldo.refetch;
  useEffect(() => {
    if (tx.hecho) {
      recargar();
      recargarSaldo();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tx.hecho]);

  const yo = address?.toLowerCase();
  const enVenta = anuncios.filter((a) => a.state === 1);
  // Mis operaciones abiertas: donde soy comprador o vendedor y aún no ha terminado
  const mias = anuncios.filter(
    (a) => (a.buyer.toLowerCase() === yo || a.seller.toLowerCase() === yo) && [1, 2, 3].includes(a.state),
  );

  // Atajo para llamar a una función del marketplace
  const llamar = (functionName: "cancel" | "confirmReceipt" | "openDispute" | "claimAfterTimeout", tokenId: bigint) =>
    tx.enviar({ address: CONTRACTS.marketplace, abi: marketAbi, functionName, args: [tokenId] });
  const comprar = (a: Anuncio) =>
    tx.enviar({ address: CONTRACTS.marketplace, abi: marketAbi, functionName: "buy", args: [a.tokenId], value: a.price });

  return (
    <div className="flex flex-col gap-10">
      <section className="flex flex-col gap-5">
        <h1 className="text-6xl font-semibold tracking-[-0.035em]">
          Compra sin <span className="font-serif font-normal">miedo.</span>
        </h1>
        <p className="max-w-xl text-lg leading-relaxed text-suave">
          Tu dinero espera en el contrato hasta que tienes el coche. Al confirmar, coche y dinero cambian de manos a la vez.
        </p>
      </section>

      {/* Estado de la última transacción */}
      {tx.pendiente && <Aviso color="text-suave">Esperando a la blockchain…</Aviso>}
      {tx.hecho && <Aviso color="text-menta">¡Hecho! Operación confirmada.</Aviso>}
      {tx.error && <Aviso color="text-red-400">{tx.error}</Aviso>}

      {/* Mis operaciones */}
      {mias.map((a) => (
        <Operacion key={a.tokenId.toString()} a={a} soyComprador={a.buyer.toLowerCase() === yo} llamar={llamar} ocupado={tx.pendiente} />
      ))}

      {/* Poner en venta + saldo */}
      <section className="grid items-start gap-5 lg:grid-cols-12">
        <div className="lg:col-span-8">
          <FormVenta tx={tx} />
        </div>
        <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5 lg:col-span-4">
          <div className="flex flex-col gap-4 rounded-[22px] bg-superficie p-7">
            <span className="text-[11px] uppercase tracking-[0.16em] text-tenue">Saldo para retirar</span>
            <span className="text-4xl font-light tracking-[-0.03em]">
              {saldo.data ? formatEther(saldo.data) : "0"} <span className="text-base text-suave">ETH</span>
            </span>
            <button
              disabled={!saldo.data || tx.pendiente}
              onClick={() => tx.enviar({ address: CONTRACTS.marketplace, abi: marketAbi, functionName: "withdraw", args: [zeroAddress] })}
              className="h-11 rounded-full border border-white/15 bg-white/5 text-sm font-medium disabled:opacity-40"
            >
              Retirar a mi wallet
            </button>
            <span className="text-xs text-tenue">Lo que cobras por ventas (o te devuelven) se queda aquí hasta que lo retiras.</span>
          </div>
        </div>
      </section>

      {/* Coches en venta */}
      <section className="flex flex-col gap-6 pt-4">
        <h2 className="text-4xl font-semibold tracking-[-0.03em]">
          En venta <span className="font-light text-tenue">· {enVenta.length}</span>
        </h2>
        {cargando && <p className="text-suave">Buscando anuncios…</p>}
        {errorAnuncios && (
          <p className="text-sm text-red-400">
            No se pudieron leer los anuncios de Sepolia.{" "}
            <button onClick={recargar} className="underline">Reintentar</button>
          </p>
        )}
        {!cargando && !errorAnuncios && enVenta.length === 0 && <p className="text-suave">Todavía no hay coches en venta.</p>}
        <div className="grid gap-5 md:grid-cols-2 lg:grid-cols-3">
          {enVenta.map((a) => (
            <TarjetaVenta key={a.tokenId.toString()} a={a} esMio={a.seller.toLowerCase() === yo}
              conectado={!!address} ocupado={tx.pendiente} onComprar={() => comprar(a)} />
          ))}
        </div>
      </section>
    </div>
  );
}

// ---------- Tarjeta de un coche en venta ----------
function TarjetaVenta(props: { a: Anuncio; esMio: boolean; conectado: boolean; ocupado: boolean; onComprar: () => void }) {
  const { a } = props;
  return (
    <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5">
      <div className="flex flex-col gap-4 rounded-[22px] bg-superficie p-4">
        <div className="relative">
          <FotoCoche color={a.ficha?.color} semilla={a.tokenId} compacta />
          <span className="absolute left-3.5 top-3.5 rounded-full bg-black/80 px-3 py-1 text-xs font-medium text-menta">Historial verificado</span>
        </div>
        <div className="flex flex-col gap-1 px-1">
          <span className="text-lg font-medium">{a.ficha ? `${a.ficha.marca} ${a.ficha.modelo}` : "Vehículo"}</span>
          <span className="font-mono text-xs text-tenue">{a.coche.vin}</span>
        </div>
        <div className="grid grid-cols-3 gap-2 px-1">
          <MiniDato t="Km" v={km(a.coche.odometerKm)} />
          <MiniDato t="Año" v={a.ficha?.anio || "—"} />
          <MiniDato t="Entrega" v={`${a.deliveryDays} días`} />
        </div>
        <div className="flex items-center justify-between gap-3 border-t border-linea px-1 pt-4">
          <span className="text-3xl font-light tracking-[-0.03em]">
            {formatEther(a.price)} <span className="text-sm text-suave">ETH</span>
          </span>
          {props.esMio ? (
            <span className="text-sm text-tenue">Es tu anuncio</span>
          ) : (
            <button disabled={!props.conectado || props.ocupado} onClick={props.onComprar}
              className="h-11 rounded-full bg-menta px-6 text-sm font-medium text-menta-oscuro transition-transform active:scale-[0.98] disabled:opacity-40">
              Comprar
            </button>
          )}
        </div>
        <a href="/consultar" className="px-1 text-xs text-suave hover:text-menta">Ver historial completo en Consultar →</a>
      </div>
    </div>
  );
}

// ---------- Operación en curso (comprador o vendedor) ----------
function Operacion(props: {
  a: Anuncio;
  soyComprador: boolean;
  ocupado: boolean;
  llamar: (fn: "cancel" | "confirmReceipt" | "openDispute" | "claimAfterTimeout", id: bigint) => void;
}) {
  const { a, soyComprador, llamar, ocupado } = props;
  // La hora actual se guarda en estado y se actualiza cada minuto (React no permite leer el reloj al pintar).
  const [ahora, setAhora] = useState(() => Math.floor(Date.now() / 1000));
  useEffect(() => {
    const t = setInterval(() => setAhora(Math.floor(Date.now() / 1000)), 60_000);
    return () => clearInterval(t);
  }, []);
  const finPlazo = Number(a.deadline);
  const quedan = finPlazo - ahora;
  const plazoTexto = quedan > 0 ? `${Math.floor(quedan / 86400)}d ${Math.floor((quedan % 86400) / 3600)}h` : "terminado";
  const pasos = ["Anunciado", "Pagado en escrow", soyComprador ? "Confirmar recepción" : "Esperando al comprador", "Venta completada"];
  const actual = a.state === 1 ? 1 : 2; // índice del paso en curso

  const boton = "h-11 rounded-full px-5 text-sm font-medium transition-transform active:scale-[0.98] disabled:opacity-40";

  return (
    <section className="rounded-[28px] border border-menta/15 bg-white/[0.025] p-1.5 shadow-[0_40px_120px_-60px_rgba(124,245,200,0.35)]">
      <div className="flex flex-col gap-6 rounded-[22px] bg-superficie p-8">
        <div className="flex flex-wrap items-start justify-between gap-5">
          <div className="flex flex-col gap-2">
            <span className="text-[11px] uppercase tracking-[0.2em] text-tenue">
              {soyComprador ? "Tu compra en curso" : "Tu venta en curso"} · {ESTADO_ANUNCIO[a.state]}
            </span>
            <span className="text-2xl font-semibold tracking-tight">{a.ficha ? `${a.ficha.marca} ${a.ficha.modelo}` : a.coche.vin}</span>
          </div>
          <div className="flex gap-7">
            <Grande t={a.state === 1 ? "Precio" : "En escrow"} v={`${formatEther(a.price)} ETH`} />
            {a.state >= 2 && <Grande t="Plazo de entrega" v={plazoTexto} />}
          </div>
        </div>

        {/* Pasos del escrow */}
        <ol className="flex flex-wrap gap-4">
          {pasos.map((p, i) => (
            <li key={p} className="flex min-w-36 flex-1 flex-col gap-3">
              <div className="flex items-center gap-2.5">
                <span className={`flex h-8 w-8 flex-none items-center justify-center rounded-full font-mono text-xs ${
                  i < actual ? "bg-menta text-menta-oscuro" : i === actual ? "border border-menta text-menta" : "border border-white/15 text-suave"}`}>
                  {i < actual ? "✓" : i + 1}
                </span>
                <span className={`h-px flex-1 ${i < actual ? "bg-menta" : "bg-white/15"}`} />
              </div>
              <span className={`text-sm font-medium ${i <= actual ? "" : "text-suave"}`}>{p}</span>
            </li>
          ))}
        </ol>

        {/* Botones según quién soy y en qué estado está */}
        <div className="flex flex-wrap items-center gap-3 border-t border-linea pt-5">
          {a.state === 1 && !soyComprador && (
            <button disabled={ocupado} onClick={() => llamar("cancel", a.tokenId)} className={`${boton} border border-white/15 bg-white/5`}>
              Retirar anuncio
            </button>
          )}
          {a.state === 2 && soyComprador && (
            <>
              <button disabled={ocupado} onClick={() => llamar("confirmReceipt", a.tokenId)} className={`${boton} bg-menta text-menta-oscuro`}>
                He recibido el coche
              </button>
              <button disabled={ocupado || quedan <= 0} onClick={() => llamar("openDispute", a.tokenId)} className={`${boton} border border-red-400/35 text-red-400`}>
                Abrir disputa
              </button>
            </>
          )}
          {a.state === 2 && !soyComprador && (
            <button disabled={ocupado || quedan > 0} onClick={() => llamar("claimAfterTimeout", a.tokenId)} className={`${boton} border border-white/15 bg-white/5`}>
              Reclamar el pago (cuando acabe el plazo)
            </button>
          )}
          {a.state === 3 && <span className="text-sm text-amber-300">Disputa abierta: la resolverá un árbitro.</span>}
          <span className="text-sm text-tenue">
            {soyComprador ? `Vendedor ${short(a.seller)}` : a.state >= 2 ? `Comprador ${short(a.buyer)}` : "Aún no hay comprador"}
          </span>
        </div>
      </div>
    </section>
  );
}

// ---------- Formulario para poner un coche en venta ----------
function FormVenta({ tx }: { tx: ReturnType<typeof useTransaccion> }) {
  const [vin, setVin] = useState("");
  const [precio, setPrecio] = useState("");
  const [dias, setDias] = useState("7");
  const V = vin.trim().toUpperCase();
  const listo = isValidVin(V) && Number(precio) > 0 && Number(dias) >= 1 && Number(dias) <= 60;

  function vender(e: React.FormEvent) {
    e.preventDefault();
    tx.enviar({
      address: CONTRACTS.marketplace,
      abi: marketAbi,
      functionName: "list",
      // parseEther("0.5") → 500000000000000000 wei. zeroAddress = cobrar en ETH (no en un token ERC-20)
      args: [vinToTokenId(V), parseEther(precio), Number(dias), zeroAddress],
    });
  }

  const campo = "h-12 w-full rounded-[14px] border border-linea bg-[#0A0B0D] px-4 font-mono text-sm outline-none focus:border-menta/50";
  return (
    <div className="rounded-[28px] border border-linea bg-white/[0.025] p-1.5">
      <form onSubmit={vender} className="flex flex-col gap-5 rounded-[22px] bg-superficie p-8">
        <h2 className="text-xl font-semibold tracking-tight">Poner mi coche en venta</h2>
        <div className="grid gap-3.5 sm:grid-cols-[2fr_1fr_1fr]">
          <label className="flex flex-col gap-2 text-[13px] font-medium text-suave">VIN de tu coche
            <input value={vin} onChange={(e) => setVin(e.target.value)} className={campo} />
          </label>
          <label className="flex flex-col gap-2 text-[13px] font-medium text-suave">Precio (ETH)
            <input value={precio} onChange={(e) => setPrecio(e.target.value)} placeholder="0.001" className={campo} />
          </label>
          <label className="flex flex-col gap-2 text-[13px] font-medium text-suave">Días de entrega
            <input type="number" value={dias} onChange={(e) => setDias(e.target.value)} className={campo} />
          </label>
        </div>
        <div className="flex flex-wrap items-center gap-4">
          <button disabled={!listo || tx.pendiente}
            className="h-12 rounded-full bg-menta px-7 font-medium text-menta-oscuro transition-transform active:scale-[0.98] disabled:opacity-40">
            Poner en venta
          </button>
          <span className="text-sm text-tenue">Solo el dueño del coche puede anunciarlo. Comisión de VPass: 1 %.</span>
        </div>
      </form>
    </div>
  );
}

// ---------- Piezas pequeñas ----------
function MiniDato({ t, v }: { t: string; v: string }) {
  return (
    <div className="flex flex-col gap-0.5 rounded-xl bg-white/[0.03] px-3 py-2.5">
      <span className="text-[11px] text-tenue">{t}</span>
      <span className="text-sm">{v}</span>
    </div>
  );
}
function Grande({ t, v }: { t: string; v: string }) {
  return (
    <div className="flex flex-col gap-1">
      <span className="text-[11px] uppercase tracking-[0.16em] text-tenue">{t}</span>
      <span className="text-2xl font-light tracking-[-0.03em]">{v}</span>
    </div>
  );
}
function Aviso({ color, children }: { color: string; children: React.ReactNode }) {
  return <p className={`rounded-2xl border border-linea bg-white/[0.03] px-5 py-3 text-sm ${color}`}>{children}</p>;
}
