import { useEffect, useRef } from 'react';

// Vibra el móvil una vez por cada «te toca» nuevo (la clave cambia). Si el navegador no sabe vibrar, no pasa nada.
export function useTurnBuzz(key) {
  const last = useRef(null);
  useEffect(() => {
    if (!key || key === last.current) return;
    last.current = key;
    try { navigator.vibrate?.([70, 50, 70]); } catch { /* sin vibración */ }
  }, [key]);
}
