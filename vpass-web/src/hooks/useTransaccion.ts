"use client";

import { useWaitForTransactionReceipt, useWriteContract } from "wagmi";

// Hook propio para cualquier escritura: firmar + esperar el recibo.
// tx.enviar({ address, abi, functionName, args, value })  → abre la wallet
// tx.pendiente → esperando firma o bloque · tx.hecho → confirmada · tx.error → texto del error
export function useTransaccion() {
  const escribir = useWriteContract();
  const recibo = useWaitForTransactionReceipt({ hash: escribir.data });

  return {
    enviar: escribir.writeContract,
    pendiente: escribir.isPending || recibo.isLoading,
    hecho: recibo.data?.status === "success",
    hash: escribir.data,
    error: escribir.error ? traducir(escribir.error.message) : recibo.data?.status === "reverted" ? "La transacción ha fallado." : null,
    reiniciar: escribir.reset,
  };
}

function traducir(msg: string) {
  if (msg.includes("User rejected") || msg.includes("User denied")) return "Has cancelado la firma.";
  if (msg.includes("NotOwner")) return "Ese coche no es tuyo.";
  if (msg.includes("AlreadyListed")) return "Ese coche ya está en venta.";
  if (msg.includes("InvalidPrice")) return "El precio no puede ser 0.";
  if (msg.includes("InvalidDeliveryDays")) return "El plazo de entrega debe ser de 1 a 60 días.";
  if (msg.includes("SellerCannotBuy")) return "No puedes comprar tu propio coche.";
  if (msg.includes("DeadlineNotReached")) return "Aún no ha terminado el plazo de entrega.";
  if (msg.includes("DeadlinePassed")) return "El plazo de entrega ya ha terminado.";
  if (msg.includes("NothingToWithdraw")) return "No tienes saldo para retirar.";
  if (msg.includes("AlreadyRegistered")) return "Esa dirección ya está registrada (o fue revocada y no puede volver).";
  if (msg.includes("NotRegistered")) return "Esa entidad no está activa.";
  if (msg.includes("EmptyName")) return "Falta el nombre de la entidad.";
  if (msg.includes("NotArbiter")) return "Solo el árbitro puede resolver disputas.";
  if (msg.includes("AccessControlUnauthorizedAccount")) return "Tu wallet no es administradora.";
  if (msg.includes("insufficient funds")) return "No tienes suficiente ETH en esta cuenta.";
  return "No se pudo completar la operación. Mira la consola (F12).";
}