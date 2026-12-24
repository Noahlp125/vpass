import Image from "next/image";
import { colorDe } from "@/lib/colores";

// Foto de estudio del coche (fondo claro, vista 3/4), como en los catálogos de las marcas.
// Las fotos están en public/coches/<color>.webp. Si el coche no tiene color guardado,
// se elige uno a partir de la "semilla" (el tokenId), para que cada coche salga siempre igual.
export function FotoCoche({ color, semilla, compacta }: { color?: string; semilla?: bigint; compacta?: boolean }) {
  const c = colorDe(color, semilla);
  return (
    <div
      className={`relative overflow-hidden rounded-[18px] bg-white ${
        compacta ? "aspect-[5/3]" : "aspect-[16/9]"
      }`}
    >
      <Image
        src={`/coches/${c.id}.webp`}
        alt={`Coche color ${c.nombre}`}
        fill
        sizes="(max-width: 768px) 100vw, 480px"
        className="object-contain"
      />
    </div>
  );
}