"use client";

import { useConnection, useConnect, useConnectors, useDisconnect, useSwitchChain } from "wagmi";
import { sepolia } from "wagmi/chains";

// Acorta una dirección: 0x4436…4996
function short(address: string) {
  return `${address.slice(0, 6)}…${address.slice(-4)}`;
}

// Estilo común de los botones en forma de píldora
const pildora = "inline-flex h-10 items-center rounded-full px-4 text-sm font-medium transition-transform duration-300 active:scale-[0.98]";

export function ConnectButton() {
  const { address, isConnected, chainId } = useConnection(); // ¿hay wallet conectada?
  const connectors = useConnectors(); // wallets disponibles (aquí, MetaMask)
  const connect = useConnect();
  const disconnect = useDisconnect();
  const switchChain = useSwitchChain();

  // 1) No conectada: botón menta para conectar
  if (!isConnected) {
    return (
      <div className="flex flex-col items-end gap-1">
        <button
          onClick={() => connect.mutate({ connector: connectors[0] })}
          disabled={connect.isPending}
          className={`${pildora} bg-menta text-menta-oscuro disabled:opacity-50`}
        >
          {connect.isPending ? "Conectando…" : "Conectar wallet"}
        </button>
        {connect.error && <p className="text-xs text-red-400">No se pudo conectar. ¿Tienes MetaMask?</p>}
      </div>
    );
  }

  // 2) Conectada pero en otra red: botón ámbar para cambiar a Sepolia
  if (chainId !== sepolia.id) {
    return (
      <button onClick={() => switchChain.mutate({ chainId: sepolia.id })} className={`${pildora} bg-amber-400 text-black`}>
        Cambiar a Sepolia
      </button>
    );
  }

  // 3) Conectada y en Sepolia: punto verde, red y dirección
  return (
    <div className="flex items-center gap-1.5 rounded-full border border-linea bg-white/5 py-1 pl-3.5 pr-1">
      <span className="flex items-center gap-2 text-xs text-suave">
        <span className="h-1.5 w-1.5 rounded-full bg-menta shadow-[0_0_10px_#7CF5C8]" />
        Sepolia
      </span>
      <button
        onClick={() => disconnect.mutate()}
        title="Desconectar"
        className={`${pildora} h-9 bg-white/10 font-mono text-[13px] text-texto hover:bg-white/15`}
      >
        {short(address!)}
      </button>
    </div>
  );
}   