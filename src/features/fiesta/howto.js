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
    { where: 'móvil', title: 'Lo mismo para los dos', text: 'Por parejas, los dos recibís la misma cosa que dibujar. Tenéis un minuto.' },
    { where: 'tele', title: 'Duelo de dibujos', text: 'Los dos dibujos se enfrentan uno contra uno. Los autores no votan.' },
    { where: 'móvil', title: 'Vota el mejor', text: 'Los demás votan el que más les gusta: cuantos más votos, más puntos. ¡La 2.ª ronda vale doble!' },
  ],
  mentiroso: [
    { where: 'móvil', title: 'Un dato con hueco', text: 'Te llega un dato curioso y verdadero al que le falta un trozo. Tú ves la respuesta.' },
    { where: 'móvil', title: 'Inventa una mentira', text: 'Escribe algo que parezca verdad para engañar a los demás.' },
    { where: 'tele', title: 'Encuentra la verdad', text: 'Votad en las preguntas de los otros. Acertar rápido da más puntos y cada uno que cae en tu mentira te da 500. ¡La 2.ª ronda vale doble!' },
  ],
};

// Lo que marca la cuenta atrás en cada momento, al compás del vídeo (7 s): presentación, 3, 2, 1 y «¡A jugar!».
export function countdownLabel(elapsedMs) {
  const t = Math.max(0, elapsedMs) / 1000;
  if (t < 0.9) return '…';
  // 4, 3, 2, 1 (uno por juego), cada número 0,75 s, como en el vídeo.
  return t < 3.9 ? String(4 - Math.floor((t - 0.9) / 0.75)) : '¡A jugar!';
}
