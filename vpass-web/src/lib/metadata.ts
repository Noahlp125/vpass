// Metadatos del NFT: la "ficha" del coche (marca, modelo, año...).
// En vez de subirlos a IPFS (que pide crear otra cuenta), los guardamos dentro del propio
// tokenURI como un "data URI": data:application/json;base64,....  Es un estándar que
// entienden OpenSea y los exploradores. Más adelante se puede cambiar a IPFS.

export type FichaCoche = {
  marca: string;
  modelo: string;
  anio: string;
  combustible: string;
  color?: string; // "Gris grafito", "Blanco perla"... (ver lib/colores.ts)
};

// Ficha → texto "data:application/json;base64,..."
export function crearTokenURI(vin: string, ficha: FichaCoche): string {
  const json = {
    name: `${ficha.marca} ${ficha.modelo}`.trim(),
    description: `Pasaporte digital VPass del vehículo ${vin}`,
    attributes: [
      { trait_type: "Marca", value: ficha.marca },
      { trait_type: "Modelo", value: ficha.modelo },
      { trait_type: "Año", value: ficha.anio },
      { trait_type: "Combustible", value: ficha.combustible },
      { trait_type: "Color", value: ficha.color ?? "" },
    ],
  };
  // TextEncoder convierte a bytes UTF-8 (para que las tildes y la ñ no se rompan) y btoa a base64
  const bytes = new TextEncoder().encode(JSON.stringify(json));
  const base64 = btoa(String.fromCharCode(...bytes));
  return `data:application/json;base64,${base64}`;
}

// Texto "data:application/json;base64,..." → ficha. Si no se puede leer, devuelve null.
export function leerTokenURI(uri: string | undefined): FichaCoche | null {
  const prefijo = "data:application/json;base64,";
  if (!uri || !uri.startsWith(prefijo)) return null;
  try {
    const bytes = Uint8Array.from(atob(uri.slice(prefijo.length)), (c) => c.charCodeAt(0));
    const json = JSON.parse(new TextDecoder().decode(bytes));
    const valor = (nombre: string) =>
      json.attributes?.find((a: { trait_type: string }) => a.trait_type === nombre)?.value ?? "";
    return { marca: valor("Marca"), modelo: valor("Modelo"), anio: valor("Año"), combustible: valor("Combustible"), color: valor("Color") };
  } catch {
    return null;
  }
}