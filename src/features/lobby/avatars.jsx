export const AVATARS = [
  { id: 'chispa', name: 'Chispa', shape: 'star', fill: '#FFBD71', shade: '#E7894E', bg: '#F8DFC2' },
  { id: 'moco', name: 'Moco', shape: 'frog', fill: '#A9DFCE', shade: '#63AF93', bg: '#DDF3E8' },
  { id: 'nube', name: 'Nube', shape: 'bunny', fill: '#C4B0F1', shade: '#9876DA', bg: '#EDE4FA' },
  { id: 'pipo', name: 'Pipo', shape: 'bird', fill: '#F4CB71', shade: '#E2A143', bg: '#FAEFCE' },
  { id: 'boba', name: 'Boba', shape: 'boba', fill: '#F4A69A', shade: '#CF766D', bg: '#FBE5E1' },
  { id: 'burbujas', name: 'Burbujas', shape: 'alien', fill: '#ADCEF0', shade: '#739BCD', bg: '#E4F0FB' },
  { id: 'champi', name: 'Champi', shape: 'mushroom', fill: '#EF9CB9', shade: '#CB6B90', bg: '#FAE4EC' },
  { id: 'miga', name: 'Miga', shape: 'toast', fill: '#F5C693', shade: '#D69159', bg: '#F8DFC2' },
];

export function Avatar({ avatar }) {
  const { shape, fill, shade } = avatar;
  return (
    <svg viewBox="0 0 100 100" aria-hidden="true" className="avatar-art">
      <ellipse cx="50" cy="85" rx="33" ry="7" fill="#48305d" opacity=".14" />
      <ellipse cx="37" cy="80" rx="12" ry="7" fill={shade} />
      <ellipse cx="65" cy="80" rx="12" ry="7" fill={shade} />
      {shape === 'star' && <path d="M43 14Q50 2 57 16L64 32 84 35Q95 37 86 48L73 59 76 77Q78 88 67 83L50 74 33 83Q22 88 24 76L27 59 14 48Q5 37 17 35L36 31Z" fill={fill} stroke={shade} strokeWidth="4" />}
      {shape === 'frog' && <path d="M22 42C12 15 38 14 43 33H57C63 14 88 15 78 42C105 76 66 86 50 86S-4 76 22 42Z" fill={fill} stroke={shade} strokeWidth="4" />}
      {shape === 'bunny' && <><path d="M35 44C8 3 35 -2 43 31M57 31C65 -2 92 3 65 44" fill={fill} stroke={shade} strokeWidth="5" /><ellipse cx="50" cy="58" rx="32" ry="27" fill={fill} stroke={shade} strokeWidth="4" /></>}
      {shape === 'bird' && <><ellipse cx="50" cy="56" rx="31" ry="29" fill={fill} stroke={shade} strokeWidth="4" /><path d="M44 28Q33 10 54 18L60 27" fill={shade} /></>}
      {shape === 'boba' && <><path d="M58 31L65 9 77 10" fill="none" stroke={shade} strokeWidth="7" strokeLinecap="round" /><path d="M21 33H79L72 72Q69 85 50 85T28 72Z" fill={fill} stroke={shade} strokeWidth="4" /><path d="M21 33H79" stroke="#fff4e9" strokeWidth="7" strokeLinecap="round" /></>}
      {shape === 'alien' && <><path d="M50 33V16" stroke={shade} strokeWidth="5" /><circle cx="50" cy="12" r="7" fill={shade} /><rect x="14" y="33" width="72" height="51" rx="24" fill={fill} stroke={shade} strokeWidth="4" /></>}
      {shape === 'mushroom' && <><rect x="27" y="40" width="46" height="45" rx="19" fill="#FFF1DA" stroke={shade} strokeWidth="4" /><path d="M13 44Q14 15 50 14Q85 15 87 44Q50 53 13 44Z" fill={fill} stroke={shade} strokeWidth="4" /><ellipse cx="57" cy="27" rx="9" ry="6" fill="#FFF1DA" /></>}
      {shape === 'toast' && <path d="M23 45C4 33 22 15 50 17C78 15 96 33 77 45V72Q78 84 65 84H35Q22 84 23 72Z" fill={fill} stroke={shade} strokeWidth="5" />}
      <ellipse cx="40" cy="54" rx="3.5" ry="5.6" fill="#352540" />
      <ellipse cx="60" cy="54" rx="3.5" ry="5.6" fill="#352540" />
      <path d="M44 64Q50 70 56 64" stroke="#352540" strokeWidth="3" strokeLinecap="round" fill="none" />
      <ellipse cx="30" cy="63" rx="5" ry="3" fill="#F78892" opacity=".8" />
      <ellipse cx="70" cy="63" rx="5" ry="3" fill="#F78892" opacity=".8" />
      <path d="M29 40Q33 35 38 36" stroke="white" opacity=".6" strokeWidth="3" strokeLinecap="round" fill="none" />
    </svg>
  );
}

const names = ['Lola', 'Dani', 'Nora', 'Álex', 'Marta', 'Teo', 'Luci', 'Pau', 'Mar', 'Leo', 'Sofía', 'Cris', 'Max', 'Noa', 'Gabi', 'Nico'];
export const DEMO_PLAYERS = names.map((name, index) => ({ name, avatar: AVATARS[index % AVATARS.length] }));
