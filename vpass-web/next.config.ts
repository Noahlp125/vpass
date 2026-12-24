import type { NextConfig } from "next";

// [Auditoría WEB-01] Cabeceras de seguridad en todas las páginas
const cabecerasSeguridad = [
  // Nadie puede meter VPass dentro de un iframe (evita el clickjacking)
  { key: "X-Frame-Options", value: "DENY" },
  { key: "Content-Security-Policy", value: "frame-ancestors 'none'" },
  // El navegador no "adivina" el tipo de los archivos
  { key: "X-Content-Type-Options", value: "nosniff" },
  // No se envía la URL completa a otras webs
  { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
  // La web no necesita cámara, micrófono ni ubicación
  { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
  // Solo HTTPS (Vercel ya lo usa siempre)
  { key: "Strict-Transport-Security", value: "max-age=63072000; includeSubDomains" },
];

const nextConfig: NextConfig = {
  async headers() {
    return [{ source: "/:path*", headers: cabecerasSeguridad }];
  },
  cacheComponents: true,
  partialPrefetching: true,
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
