// Gráfica de kilómetros: una línea que solo puede subir.
// Recibe los puntos (km de cada registro) y los dibuja en un SVG.
export function KmChart({ puntos }: { puntos: number[] }) {
  if (puntos.length < 2) {
    return <p className="text-sm text-tenue">Hacen falta al menos 2 lecturas de km para dibujar la gráfica.</p>;
  }

  const ancho = 680;
  const alto = 200;
  const margen = 24;
  const maximo = Math.max(...puntos) * 1.1;

  // Convertimos cada punto en coordenadas (x, y) dentro del SVG
  const coords = puntos.map((valor, i) => ({
    x: margen + (i * (ancho - 2 * margen)) / (puntos.length - 1),
    y: alto - margen - (valor / maximo) * (alto - 2 * margen),
  }));
  const linea = coords.map((c, i) => `${i === 0 ? "M" : "L"}${c.x} ${c.y}`).join(" ");
  const area = `${linea} L${coords.at(-1)!.x} ${alto - margen} L${coords[0].x} ${alto - margen} Z`;

  return (
    <svg viewBox={`0 0 ${ancho} ${alto}`} className="w-full" role="img" aria-label="Evolución de los kilómetros">
      <defs>
        <linearGradient id="kmg" x1="0" x2="0" y1="0" y2="1">
          <stop offset="0" stopColor="#7CF5C8" stopOpacity="0.22" />
          <stop offset="1" stopColor="#7CF5C8" stopOpacity="0" />
        </linearGradient>
      </defs>
      <path d={area} fill="url(#kmg)" />
      <path d={linea} fill="none" stroke="#7CF5C8" strokeWidth="1.75" strokeLinejoin="round" />
      {coords.map((c, i) => (
        <circle key={i} cx={c.x} cy={c.y} r="4" fill="#0E1013" stroke="#7CF5C8" strokeWidth="1.5" />
      ))}
    </svg>
  );
}