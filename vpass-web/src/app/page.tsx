import { CONTRACTS } from "@/config/contracts";

// Página de inicio (versión W1: portada + lista de contratos)
export default function Home() {
  return (
    <div className="flex flex-col gap-16">
      {/* Portada */}
      <section className="flex max-w-3xl flex-col gap-7">
        <span className="inline-flex w-max items-center gap-2 rounded-full border border-linea bg-white/[0.03] px-3 py-1.5 text-[11px] font-medium uppercase tracking-[0.2em] text-suave">
          <span className="h-1.5 w-1.5 rounded-full bg-menta shadow-[0_0_12px_#7CF5C8]" />
          Pasaporte digital del vehículo
        </span>
        <h1 className="text-6xl font-semibold leading-[1.02] tracking-[-0.035em] md:text-7xl">
          La historia real de cada coche, <span className="font-serif font-normal text-menta">sin trampas.</span>
        </h1>
        <p className="max-w-xl text-lg leading-relaxed text-suave">
          Un NFT por vehículo. Solo talleres, ITV, aseguradoras y concesionarios verificados escriben en su historial, y
          el cuentakilómetros nunca puede bajar.
        </p>
      </section>

      {/* Tarjeta con doble borde: marco exterior fino + caja interior */}
      <section className="max-w-2xl rounded-[28px] border border-linea bg-white/[0.025] p-1.5">
        <div className="rounded-[22px] bg-superficie p-7 shadow-[inset_0_1px_0_rgba(255,255,255,0.06)]">
          <h2 className="mb-4 text-xl font-semibold tracking-tight">Desplegado en Sepolia</h2>
          <ul>
            {Object.entries(CONTRACTS).map(([name, address]) => (
              <li key={name} className="flex justify-between gap-4 border-t border-linea py-3 text-sm">
                <span>{name}</span>
                <a
                  href={`https://sepolia.etherscan.io/address/${address}`}
                  target="_blank"
                  rel="noreferrer"
                  className="font-mono text-[13px] text-menta hover:underline"
                >
                  {address.slice(0, 6)}…{address.slice(-4)}
                </a>
              </li>
            ))}
          </ul>
        </div>
      </section>
    </div>
  );
}