// Guion del presentador de La Gran Fiesta. Solo decide qué locución suena y cuándo; si un audio falta,
// la pantalla sigue con su duración mínima. Las locuciones están en public/media/voice/fiesta/.
import { portraitId } from '../../ui/adapters/characters.js';

export const PARADE_SECONDS = 7.5;
export const PARADE_INTRO = 4;
export const AWARD_SECONDS = 7.5;
export const AWARD_INTRO = 6;
export const PODIUM_CUES = {third:4.7,second:8,first:12.5};

// «01_tosti» → «tosti», para nombre_<personaje> y presenta_<personaje>.
export function voiceSlug(characterId) {
  const id = portraitId(characterId);
  return id ? id.replace(/^\d+_/, '') : null;
}

const named = (player, at) => {
  const slug = voiceSlug(player?.character_id);
  return slug ? [{ at, line: 'nombre_' + slug }] : [];
};

// Elige el comentario de la clasificación intermedia.
export function standingsComment(view) {
  const players = view.players ?? [];
  if (!players.length) return null;
  if (view.stage_no === 2) return 'clasif_mitad';
  const leaders = players.filter(player => player.rank === 1);
  if (leaders.length > 1) return 'clasif_empate';
  if (players.some(player => player.previous_rank - player.rank >= 3)) return 'clasif_remontada';
  const second = players.filter(player => player.rank > 1).reduce((best, player) => Math.max(best, player.stars), 0);
  if (leaders[0].stars - second >= 4) return 'clasif_lider';
  return null;
}

// Cada entrada: segundo de la fase en que empieza y archivo. Se reproduce en orden, sin solaparse.
export function fiestaScript(view) {
  if (!view) return [];
  const players = view.players ?? [];
  const bySeat = [...players].sort((a, b) => a.seat - b.seat);
  const hash = [...String(view.id)].reduce((sum, char) => sum + char.charCodeAt(0), 0);
  switch (view.phase) {
    // Suena con el golpe del logo y el «¡A jugar!» del vídeo de la cuenta atrás (segundo 3,9 de 7).
    // Va mezclada dentro del vídeo de la cuenta atrás (la tele no la reproduce aparte).
    case 'countdown': return [{ at: 3.9, line: 'cuenta_atras' }];
    case 'welcome':
      if (view.opening_kind === 'rematch') return [{ at: 0.6, line: 'revancha' }];
      return view.series_no > 1 ? [{ at: 0.6, line: 'campeonato' }]
        : [{ at: 0.6, line: hash % 2 ? 'bienvenida_2' : 'bienvenida_1' }];
    case 'parade':
      return [{ at: 0, line: 'concursantes' },
        ...bySeat.flatMap((player, index) => {
          const slug = voiceSlug(player.character_id);
          return slug ? [{ at: PARADE_INTRO + index * PARADE_SECONDS + .2, line: 'presenta_' + slug }] : [];
        })];
    case 'rules': return [{ at: 0.4, line: 'reglas' }];
    case 'ball':
      if (view.stage_no === 1) return [{ at: 0.2, line: 'bola_presenta' }, { at: 5.3, line: 'bola_primera' }];
      if (view.stage_no === 3) return [{ at: 0.2, line: 'bola_ultima' }];
      return [{ at: 0.2, line: 'bola_ultimo_suelta' }];
    case 'drop': return [{ at: 0.3, line: 'bola_cae' }];
    case 'surprise':
      return [{ at: 0.3, line: view.ball?.target === 'doble' ? 'sorpresa_doble' : 'sorpresa_rebote' }];
    case 'announce':
      return [{ at: 0.2, line: 'bola_' + view.stage?.mode },
        ...(view.stage?.doubled ? [{ at: 5.6, line: 'doble_recordatorio' }] : [])];
    // «Cómo se juega» del minijuego que ha elegido La Bola (fase de 18,5 s).
    case 'howto': return view.stage?.mode ? [{ at: 0.8, line: 'howto_' + view.stage.mode }] : [];
    case 'standings': {
      const comment = standingsComment(view);
      const last = [...players].sort((a, b) => b.rank - a.rank || b.seat - a.seat)[0];
      return [{ at: 0.4, line: 'clasif_reparto' }, ...(comment ? [{ at: 7.3, line: comment }] : []),
        { at: 12.3, line: 'clasif_farolillo' }, ...named(last, 12.4)];
    }
    case 'final_intro':
      return [{ at: 0.4, line: 'final_intro' },
        ...(view.final?.categories?.includes('patinazo') ? [] : [{ at: 11.9, line: 'final_sin_patinazos' }])];
    case 'final_show':
      return [{ at: 0.3, line: { respuesta: 'final_respuesta', dibujo: 'final_dibujo', mentira: 'final_mentira', patinazo: 'final_patinazo' }[view.final?.category] }];
    case 'final_vote': return [{ at: 0.2, line: 'final_votad' }];
    case 'final_reveal': {
      const winner = (view.final?.candidates ?? []).filter(candidate => candidate.votes > 0)
        .sort((a, b) => b.votes - a.votes)[0];
      const author = players.find(player => player.player_id === winner?.author_id);
      return [{ at: 0.3, line: 'final_ganador' }, ...named(author, 0.4)];
    }
    case 'podium': {
      const at = rank => players.find(player => player.rank === rank);
      return [{ at: 0.3, line: 'podio_intro' },
        ...(at(3) ? [{ at: PODIUM_CUES.third, line: 'podio_tercero' }, ...named(at(3), PODIUM_CUES.third + .1)] : []),
        ...(at(2) ? [{ at: PODIUM_CUES.second, line: 'podio_segundo' }, ...named(at(2), PODIUM_CUES.second + .1)] : []),
        { at: PODIUM_CUES.first, line: 'podio_campeon' }, ...named(at(1), PODIUM_CUES.first + .1), { at: 17.4, line: 'podio_felicita' }];
    }
    case 'awards':
      return [{ at: 0, line: 'premios_intro' },
        ...(view.awards ?? []).flatMap((award, index) => [
          { at: AWARD_INTRO + index * AWARD_SECONDS, line: 'premio_' + award.award },
          ...named(players.find(player => player.player_id === award.players[0]), AWARD_INTRO + index * AWARD_SECONDS + .1),
        ])];
    case 'finished': return [{ at: 0.5, line: 'despedida' }];
    default: return [];
  }
}

// Momento de cada fase para el reparto de música y efectos del plató.
export function fiestaScene(phase) {
  return {
    countdown: 'intro', welcome: 'intro', parade: 'intro', howto: 'intro', rules: 'intro', ball: 'duel', drop: 'duel', surprise: 'duel',
    announce: 'intro', playing: 'writing', standings: 'scores', final_intro: 'intro', final_show: 'duel',
    final_vote: 'voting', final_reveal: 'reveal', podium: 'podium', awards: 'podium', finished: 'podium',
  }[phase] ?? 'lobby';
}
