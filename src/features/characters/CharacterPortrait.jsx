import { useId } from 'react';
import { creatureFor } from './creatures.js';
import './characters.css';

const outlines = {
  blob:'M25 42Q22 21 45 18Q71 5 88 25Q103 36 96 62Q97 92 70 98Q43 107 24 83Q11 61 25 42Z',
  square:'M23 27Q25 16 38 18L86 16Q99 18 98 32L101 81Q99 94 84 96L31 95Q18 92 18 80Z',
  teardrop:'M65 11Q70 31 88 47Q105 67 91 86Q80 102 58 99Q25 95 25 70Q25 47 65 11Z',
  pebble:'M33 24L76 15Q91 19 98 40L93 78Q80 101 46 99L22 78L19 45Z',
  star:'M61 9L75 36L101 34L88 58L101 82L73 81L59 105L47 79L19 86L31 59L20 35L48 39Z',
  wedge:'M30 22L89 17L103 64Q93 100 59 101L19 75Z',
  hex:'M41 15L80 18L104 49L90 91L52 104L19 77L18 40Z',
  cloud:'M19 48Q9 30 31 26Q39 8 56 24Q72 5 89 26Q111 31 99 54Q106 76 86 83Q79 105 53 94Q29 102 22 80Q8 72 19 48Z',
  leaf:'M22 84Q14 39 61 13Q106 31 100 69Q82 108 43 100Z',
  bean:'M43 13Q67 7 70 26Q78 45 95 49Q114 72 91 91Q61 112 31 91Q6 68 23 43Q28 35 43 13Z',
  diamond:'M59 9L102 52L63 103L16 57Z',
  moon:'M43 11Q14 26 19 63Q23 95 58 100Q84 102 101 70Q60 89 47 64Q34 39 43 11Z',
  triangle:'M62 12Q70 13 77 30L101 77Q106 96 87 99L32 99Q16 97 23 76L47 27Q54 13 62 12Z',
};

function CreatureEyes({count,mood}) {
  const pupils = mood==='sleepy' ? 3 : 1;
  const eyes = count===3 ? [39,59,79] : [46,76];
  return <g className="creature-eyes">
    {eyes.map((x,index)=><g key={index}>
      <ellipse cx={x} cy={54+(count===3&&index===1?-3:0)} rx={count===3?8:11} ry={count===3?10:13} fill="#fffdf7"/>
      <ellipse cx={x+2} cy={55+pupils+(count===3&&index===1?-3:0)} rx="4.3" ry="5.6" fill="#362343"/>
    </g>)}
  </g>;
}

function CreatureMouth({mood,pose}) {
  if(pose==='surprise'||mood==='surprise') return <ellipse cx="62" cy="78" rx="7" ry="10" fill="#493049"/>;
  if(pose==='defeat'||mood==='sleepy') return <path d="M47 85Q60 72 76 85" fill="none" stroke="#493049" strokeWidth="4.3" strokeLinecap="round"/>;
  if(pose==='victory'||mood==='grin') return <g>
    <path d="M43 72Q60 97 80 70Q61 83 43 72Z" fill="#493049"/>
    <path d="M48 75Q62 82 75 74" fill="none" stroke="#fffdf7" strokeWidth="4.5"/>
  </g>;
  return <path d={mood==='smirk'?'M49 78Q64 87 78 71':'M46 76Q62 92 78 75'}
    fill="none" stroke="#493049" strokeWidth="4.5" strokeLinecap="round"/>;
}

/** Simple whole-face cartoon cutout; no human bodies, arms or shoulders. */
export function CharacterPortrait({profile,pose='idle'}) {
  const id = profile?.character_id ?? profile?.avatar_id ?? 'unknown';
  const character = creatureFor(id);
  const grad=useId();
  const outline=outlines[character.form];
  const accessory=profile?.accessory_id ?? 'none';
  return <svg className="character-art creature-art" viewBox="0 0 120 124"
    data-pose={pose} data-creature={character.form} data-accessory={accessory} aria-hidden="true">
    <defs>
      <linearGradient id={grad} x1="0" x2=".28" y1="0" y2="1">
        <stop stopColor={character.color}/>
        <stop offset="1" stopColor={character.color}/>
      </linearGradient>
    </defs>
    <g className="creature-shape" transform={`rotate(${character.tilt} 60 59)`}>
      <path d={outline} transform="translate(0 7)" fill="#49345d" opacity=".66"/>
      <path d={outline} transform="translate(0 3)" fill="#866b93" stroke="#866b93" strokeWidth="4" strokeLinejoin="round"/>
      <path d={outline} fill={`url(#${grad})`} stroke="#503762" strokeWidth="3.3" strokeLinejoin="round"/>
      <CreatureEyes count={character.eyes} mood={character.mood}/>
      <CreatureMouth mood={character.mood} pose={pose}/>
      {accessory==='glasses' && <g fill="none" stroke="#513a62" strokeWidth="3"><circle cx="46" cy="54" r="13"/><circle cx="76" cy="54" r="13"/><path d="M59 53H63"/></g>}
      {accessory==='hat' && <g fill="#685181" stroke="#4c335c" strokeWidth="3">
        <path d="M39 31L40 8L83 9L84 31Z"/><path d="M29 31Q62 25 94 32L93 37H28Z"/>
      </g>}
      {accessory==='crown' && <path d="M36 29L31 10L47 17L60 5L74 17L91 9L85 30Z"
        fill="#f3d9a1" stroke="#8a6673" strokeWidth="3" strokeLinejoin="round"/>}
      {accessory==='bow' && <g fill="#eea5ca" stroke="#6b3b64" strokeWidth="2.5">
        <path d="M60 92L42 82V101L60 94L79 101L79 82Z"/><circle cx="60" cy="91" r="5"/>
      </g>}
    </g>
  </svg>;
}
