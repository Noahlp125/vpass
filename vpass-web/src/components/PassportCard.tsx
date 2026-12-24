import { ESTADOS, km, short } from "@/lib/vpass";

type Props = {
  titulo?: string; // p. ej. "Seat León 1.5 TSI" (opcional)
  subtitulo?: string; // p. ej. "2024 · Gasolina" (opcional)
  vin: string;
  odometerKm: number;
  status: number;
  owner: string;
};

// La tarjeta-pasaporte del prediseño (doble borde, chip dorado y círculos decorativos).
export function PassportCard({ titulo, subtitulo, vin, odometerKm, status, owner }: Props) {
  const activo = status === 0;
  return (
    <div className="rounded-[30px] bg-gradient-to-br from-white/15 to-white/[0.02] p-1.5 shadow-[0_40px_100px_-40px_rgba(124,245,200,0.35)]">
      <div className="relative flex flex-col gap-6 overflow-hidden rounded-[24px] bg-gradient-to-br from-[#15191D] via-[#0C0E10] to-[#101A17] p-7 shadow-[inset_0_1px_0_rgba(255,255,255,0.08)]">
        <div aria-hidden className="absolute -right-20 -top-20 h-60 w-60 rounded-full border border-menta/20" />
        <div aria-hidden className="absolute -right-10 -top-10 h-40 w-40 rounded-full border border-menta/10" />

        <div className="flex items-start justify-between">
          <div className="flex flex-col gap-1.5">
            <span className="text-[11px] uppercase tracking-[0.22em] text-tenue">Pasaporte digital · ERC-721</span>
            <span className="text-2xl font-semibold tracking-tight">{titulo || "Vehículo verificado"}</span>
            {subtitulo && <span className="text-sm text-suave">{subtitulo}</span>}
          </div>
          <div className="h-9 w-12 rounded-lg bg-gradient-to-br from-[#E8D9A8] to-[#9C8A55]" />
        </div>

        <div className="flex items-end justify-between gap-4">
          <div className="flex flex-col gap-1">
            <span className="text-xs text-tenue">Cuentakilómetros verificado</span>
            <span className="text-5xl font-light leading-none tracking-[-0.04em]">
              {km(odometerKm)}
              <span className="ml-1.5 text-lg text-suave">km</span>
            </span>
          </div>
          <span
            className={`rounded-full px-3 py-1 text-xs font-medium ${
              activo ? "bg-menta/10 text-menta" : "bg-amber-400/10 text-amber-400"
            }`}
          >
            {ESTADOS[status] ?? "Desconocido"}
          </span>
        </div>

        <div className="grid grid-cols-2 gap-3.5 border-t border-dashed border-white/10 pt-4">
          <div className="flex flex-col gap-1">
            <span className="text-[11px] uppercase tracking-[0.16em] text-tenue">VIN</span>
            <span className="font-mono text-[13px] tracking-wider">{vin}</span>
          </div>
          <div className="flex flex-col gap-1">
            <span className="text-[11px] uppercase tracking-[0.16em] text-tenue">Propietario</span>
            <span className="font-mono text-[13px]">{owner ? short(owner) : "—"}</span>
          </div>
        </div>
      </div>
    </div>
  );
}