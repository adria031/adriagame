import { useId } from 'react';
import { AVATARS, Avatar } from '../lobby/avatars.jsx';
import { CHARACTER_BY_ID } from './catalog.js';
import './characters.css';

const hairShapes = {
  visor: 'M22 51Q16 9 61 10Q100 10 101 47L84 41Q49 50 22 51Z',
  tuft: 'M25 51Q13 31 38 24L28 9L55 18L67 6L74 21Q105 28 96 53L82 39Q50 48 25 51Z',
  bob: 'M23 70Q10 10 57 13Q106 9 102 73L91 79L86 43Q61 45 45 36L29 69Z',
  curl: 'M22 49Q8 31 23 25Q23 10 40 14Q51 2 62 12Q76 1 88 16Q107 13 106 34L98 50L83 38L38 44Z',
  bun: 'M24 50Q17 24 48 19Q40 7 53 5Q73 3 71 20Q100 24 97 51L85 42L38 41Z',
  sweep: 'M22 56Q9 23 45 15Q57 15 91 5Q101 22 86 31Q102 38 96 57L85 43L67 34L35 46Z',
  puffs: 'M25 51Q9 48 10 31Q10 17 26 19Q36 11 45 22Q59 7 75 20Q96 8 105 27Q112 42 98 52L80 41L42 41Z',
  bald: 'M23 51Q19 37 29 28L35 31L31 50ZM92 31Q106 37 97 53L90 46Z',
  long: 'M24 87Q8 52 24 28Q37 3 65 15Q91 9 100 37L103 87L88 81L83 43L50 34L35 86Z',
};

const faceShapes = {
  square: 'M29 40Q30 27 61 27Q86 26 93 43L89 68Q87 83 61 85Q33 84 30 67Z',
  round: 'M26 50Q26 26 60 26Q93 26 95 54Q94 84 61 86Q28 85 26 50Z',
  tall: 'M35 42Q37 25 61 25Q85 25 88 45L85 65Q83 86 61 90Q39 87 36 65Z',
};

const smiles = {
  grin: 'M45 65Q60 76 77 63Q71 77 60 77Q50 77 45 65Z',
  smirk: 'M48 69Q58 75 74 64Q68 77 57 76Q50 74 48 69Z',
  laugh: 'M45 64Q60 70 76 64Q73 82 60 81Q49 78 45 64Z',
  gasp: 'M54 68Q60 60 67 68Q71 78 61 79Q53 78 54 68Z',
};

export function CharacterPortrait({ profile, pose = 'idle' }) {
  const gradient = useId();
  const character = CHARACTER_BY_ID.get(profile?.character_id);
  if (!character) return <Avatar avatar={AVATARS.find(avatar => avatar.id === profile?.avatar_id) ?? AVATARS[0]} />;
  const { hair, skin, hairColor, outfit, face, expression } = character;
  const accessory = profile.accessory_id;

  return <svg className="character-art" data-pose={pose} data-character={character.id} data-accessory={accessory ?? 'none'} viewBox="0 0 120 124" aria-hidden="true">
    <defs>
      <linearGradient id={gradient} x2=".95" y2="1">
        <stop stopColor={skin} /><stop offset=".72" stopColor={skin} /><stop offset="1" stopColor="#5c2a43" />
      </linearGradient>
    </defs>
    <ellipse cx="60" cy="118" rx="38" ry="5" fill="#402453" opacity=".18" />
    <g className="character-body">
      <path d="M37 114L41 95Q43 86 59 84Q77 85 82 95L87 114Z" fill={outfit} stroke="#563f69" strokeWidth="2" />
      <path d="M48 104L51 116H40L39 108ZM74 104L82 108L80 116H69Z" fill="#543c66" />
      <path className="character-arm" d="M39 96L28 107M82 96L92 106" stroke={skin} strokeWidth="8" strokeLinecap="round" />
      <path d="M48 88L60 99L72 88" fill="none" stroke="#fff4e8" strokeWidth="2.5" />
      <g className="character-head">
        <path d={hairShapes[hair]} fill={hairColor} stroke="#3b273e" strokeWidth="2" />
        <path d={faceShapes[face]} fill={`url(#${gradient})`} stroke="#573149" strokeWidth="1.5" />
        <path d="M39 48Q45 44 51 47M69 46Q75 43 81 47" fill="none" stroke={hairColor} strokeWidth="3" strokeLinecap="round" />
        <ellipse className="character-eye" cx="47" cy="55" rx="3" ry="4.3" fill="#38253d" />
        <ellipse className="character-eye" cx="73" cy="55" rx="3" ry="4.3" fill="#38253d" />
        <ellipse cx="38" cy="62" rx="4" ry="2.6" fill="#ec7c92" opacity=".65" />
        <ellipse cx="82" cy="62" rx="4" ry="2.6" fill="#ec7c92" opacity=".65" />
        <path d="M59 53L56 61L63 62" fill="none" stroke="#653643" opacity=".65" strokeWidth="1.5" />
        <path className="character-mouth" d={smiles[expression]} fill="#612039" />
        {expression === 'grin' && <path d="M49 68Q62 72 73 66L70 70Q61 74 52 71Z" fill="#fff3e8" />}
        {accessory === 'glasses' && <path d="M59 55H61M57 55a10 10 0 1 1-20 0a10 10 0 1 1 20 0m26 0a10 10 0 1 1-20 0a10 10 0 1 1 20 0" fill="#fff5c768" stroke="#48335a" strokeWidth="2.5" />}
        {accessory === 'crown' && <path d="M36 24L31 8L48 16L60 3L73 15L88 7L83 25Z" fill="#ffd47a" stroke="#875730" strokeWidth="2" />}
        {accessory === 'hat' && <path d="M31 25L45 22L42 8Q62 1 79 8L77 22L93 24L91 29L30 30Z" fill="#685181" stroke="#483358" strokeWidth="2" />}
      </g>
      {accessory === 'bow' && <path d="M60 99L41 92L42 108L60 102L78 108V92Z" fill="#ec8faa" stroke="#6b3b56" strokeWidth="1.8" />}
    </g>
  </svg>;
}
