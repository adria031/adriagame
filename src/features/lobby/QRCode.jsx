import { useMemo } from 'react';
import QRCode from 'qrcode';

export function QRPanel({ url, code, playing }) {
  const { size, path } = useMemo(() => {
    const { modules } = QRCode.create(url, { errorCorrectionLevel: 'M' });
    const commands = [];
    for (let y = 0; y < modules.size; y += 1) {
      for (let x = 0; x < modules.size; x += 1) {
        if (modules.get(y, x)) commands.push(`M${x + 4},${y + 4}h1v1h-1z`);
      }
    }
    return { size: modules.size + 8, path: commands.join('') };
  }, [url]);

  return (
    <section className="qr-panel" aria-labelledby="scan-title">
      <div className="screen-copy">
        <h2 id="scan-title">Escanea<br />{playing ? 'para volver' : 'para jugar'}</h2>
        <p>{playing ? 'Acceso para participantes inscritos' : 'Abre la cámara de tu móvil'}</p>
        <div className="session-code"><span>SESIÓN</span><strong>{code}</strong></div>
      </div>
      <a className="qr-link" href={url} target="_blank" rel="noreferrer" aria-label="Abrir la entrada móvil de esta sesión en una pestaña nueva">
        <svg viewBox={`0 0 ${size} ${size}`} shapeRendering="crispEdges" aria-hidden="true">
          <path fill="#fff" d={`M0 0H${size}V${size}H0Z`} />
          <path fill="#21182b" d={path} />
        </svg>
      </a>
    </section>
  );
}
