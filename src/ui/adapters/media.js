const root = import.meta.env.BASE_URL + 'media/';
export const asset = (folder, filename) => root + folder + '/' + filename;

export const SCENE_BACKGROUNDS = {
  lobby: 'sala_espera_loop_v2',
  intro: 'fondo_sunburst_loop',
  writing: 'fondo_garabatos_loop',
  duel: 'fondo_cuadros_loop',
  voting: 'fondo_lunares_loop',
  scores: 'fondo_ondas_loop',
  podium: 'fondo_sunburst_loop',
  fiesta: 'fondo_fiesta_loop',
};

export const TRANSITIONS = {
  intro: 'transicion_iris',
  duel: 'transicion_franjas',
  scores: 'transicion_burbujas',
  podium: 'transicion_cortina',
  fiesta: 'transicion_fiesta',
};

export const CARD_SAFE_AREA = {
  nube: { left: 19, top: 23, right: 81, bottom: 68 },
  bocadillo: { left: 19, top: 23, right: 81, bottom: 68 },
};
