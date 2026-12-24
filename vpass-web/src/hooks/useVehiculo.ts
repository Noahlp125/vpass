"use client";

import { useReadContract, useReadContracts } from "wagmi";
import { CONTRACTS } from "@/config/contracts";
import { historyAbi, passportAbi } from "@/config/abis";
import { isValidVin, vinToTokenId } from "@/lib/vpass";
import { leerTokenURI } from "@/lib/metadata";

// Hook propio: dado un VIN, lee todo lo que sabemos del coche.
// Es lo mismo que hace la página Consultar, empaquetado para reutilizarlo.
export function useVehiculo(vin: string) {
  const valido = isValidVin(vin);
  const tokenId = valido ? vinToTokenId(vin) : BigInt(0);

  const existe = useReadContract({
    address: CONTRACTS.vehiclePassport,
    abi: passportAbi,
    functionName: "exists",
    args: [tokenId],
    query: { enabled: valido },
  });

  const datos = useReadContracts({
    contracts: [
      { address: CONTRACTS.vehiclePassport, abi: passportAbi, functionName: "vehicle", args: [tokenId] },
      { address: CONTRACTS.vehicleHistory, abi: historyAbi, functionName: "records", args: [tokenId] },
      { address: CONTRACTS.vehiclePassport, abi: passportAbi, functionName: "tokenURI", args: [tokenId] },
    ],
    query: { enabled: existe.data === true },
  });

  return {
    tokenId,
    valido,
    existe: existe.data,
    cargando: existe.isLoading || datos.isLoading,
    coche: datos.data?.[0]?.result,
    registros: datos.data?.[1]?.result ?? [],
    ficha: leerTokenURI(datos.data?.[2]?.result),
    recargar: datos.refetch, // para volver a leer después de añadir un registro
  };
}