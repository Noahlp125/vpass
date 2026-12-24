// Colores de carrocería disponibles. El "id" es el nombre de la foto en public/coches/ (archivos .webp).
export const COLORES_COCHE = [
  { id: "grafito", nombre: "Gris grafito", hex: "#4B4F55" },
  { id: "blanco", nombre: "Blanco perla", hex: "#F2F2F0" },
  { id: "negro", nombre: "Negro", hex: "#111214" },
  { id: "azul", nombre: "Azul profundo", hex: "#1E3F9A" },
  { id: "rojo", nombre: "Rojo metalizado", hex: "#A3141F" },
] as const;

export type ColorCoche = (typeof COLORES_COCHE)[number];

// Busca el color por su nombre ("Azul profundo"). Si no existe, usa la semilla (tokenId) para elegir uno.
export function colorDe(nombre?: string, semilla?: bigint): ColorCoche {
  const porNombre = COLORES_COCHE.find((c) => c.nombre === nombre);
  if (porNombre) return porNombre;
  const i = semilla === undefined ? 0 : Number(semilla % BigInt(COLORES_COCHE.length));
  return COLORES_COCHE[i];
}