// Temas de música de Adria Game (archivos en public/media/music, generados con scripts/musica_juego.py).
// MUSIC_LOOP es la duración exacta de cada bucle, para que empalme sin hueco al repetirse.
export const MUSIC_LOOP = Object.freeze({
  sala: 37.6471, fiesta: 30.9677, respondelo: 34.2857, adivinalo: 32.5424,
  dibujalo: 40.0, mentiroso: 36.9231, votacion: 30.0, podio: 32.0,
});

// Qué tema suena en cada momento. Las fases vienen del servidor; esto solo elige la música.
export function musicTrack({ fiestaPhase, showFiesta, drawingPhase, liePhase, quizPhase, matchScene, inMatch, inFiesta }) {
  if (showFiesta) {
    if (fiestaPhase === 'countdown') return null; // el vídeo lleva su propio sonido
    if (['podium', 'awards', 'finished'].includes(fiestaPhase)) return 'podio';
    if (['final_show', 'final_vote', 'final_reveal'].includes(fiestaPhase)) return 'votacion';
    return 'fiesta';
  }
  if (drawingPhase) {
    if (['vote', 'reveal', 'chain'].includes(drawingPhase)) return 'votacion';
    if (['scores', 'finished'].includes(drawingPhase)) return 'podio';
    return 'dibujalo';
  }
  if (liePhase) {
    if (['vote', 'reveal'].includes(liePhase)) return 'votacion';
    if (['scores', 'finished'].includes(liePhase)) return 'podio';
    return 'mentiroso';
  }
  if (quizPhase) return quizPhase === 'finished' ? 'podio' : 'adivinalo';
  if (inMatch) {
    if (['voting', 'reveal'].includes(matchScene)) return 'votacion';
    if (['podium', 'tiebreak', 'postgame'].includes(matchScene)) return 'podio';
    return 'respondelo';
  }
  // En la Fiesta, mientras carga el minijuego, sigue el tema de la Fiesta.
  return inFiesta ? 'fiesta' : 'sala';
}
