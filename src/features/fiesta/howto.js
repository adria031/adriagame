// «Cómo se juega» de cada minijuego en La Gran Fiesta: tres pasos cortos, los mismos en la tele y en el móvil.
export const HOWTO = {
  respondelo: [
    { where: 'móvil', title: 'Te llega una pregunta', text: 'Escribe la respuesta más graciosa que se te ocurra.' },
    { where: 'tele', title: 'Duelo de respuestas', text: 'Dos respuestas cara a cara, sin saber de quién es cada una.' },
    { where: 'móvil', title: 'Votad la mejor', text: 'Cada voto da puntos a su autor. ¡Gana la más votada!' },
  ],
  adivinalo: [
    { where: 'tele', title: 'Mira la pregunta', text: 'La pregunta y las respuestas salen en la tele.' },
    { where: 'móvil', title: 'Pulsa tu respuesta', text: 'Toca la figura de la respuesta correcta en tu móvil.' },
    { where: 'móvil', title: '¡Rápido!', text: 'Cuanto antes aciertes, más puntos. Si fallas, no sumas.' },
  ],
  dibujalo: [
    { where: 'móvil', title: 'Escribe una frase', text: 'Algo divertido que se pueda dibujar.' },
    { where: 'móvil', title: 'Otro la dibuja', text: 'Tu frase le llega a otro, que tiene que dibujarla. Si sois 6 o más, pasa por más manos.' },
    { where: 'móvil', title: '¿Qué pone?', text: 'Los demás escriben qué creen que era la frase y votan la original. ¡Acertar y engañar da puntos!' },
  ],
};

// Lo que marca la cuenta atrás en cada momento, al compás del vídeo (7 s): presentación, 3, 2, 1 y «¡A jugar!».
export function countdownLabel(elapsedMs) {
  const t = Math.max(0, elapsedMs) / 1000;
  if (t < 0.9) return '…';
  return t < 3.9 ? String(3 - Math.floor(t - 0.9)) : '¡A jugar!';
}
