"""Genera la migración del catálogo ampliado y del azar global.
Uso: python3 scripts/catalogo/generar_migracion.py <carpeta con las definiciones actuales> <salida.sql>
Las definiciones actuales se sacan con pg_get_functiondef (deben coincidir con producción)."""
import json, random, sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from adivinalo_extra import CHOICE, TF, NUM, ORDER
from mentiroso_extra import LIE

defs, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
rng = random.Random(20261222)
q = lambda s: "'" + s.replace("'", "''") + "'"
arr = lambda xs: 'array[' + ','.join(q(x) for x in xs) + ']::text[]'

rows = []
counters = {}
def slug(cat):
    counters[cat] = counters.get(cat, 0) + 1
    return f'{cat}_x{counters[cat]}'
for cat, diff, prompt, opts in CHOICE:
    order = opts[:]; rng.shuffle(order)
    rows.append((slug(cat), cat, 'choice4', diff, prompt, order, None, order.index(opts[0])))
for cat, diff, prompt, val in TF:
    rows.append((slug(cat), cat, 'truefalse', diff, prompt, ['Verdadero', 'Falso'], None, val))
for cat, diff, prompt, val, unit in NUM:
    rows.append((slug(cat), cat, 'number', diff, prompt, [], unit, val))
for cat, diff, prompt, opts in ORDER:
    order = opts[:]
    while order == opts: rng.shuffle(order)
    rows.append((slug(cat), cat, 'order', diff, prompt, order, None, [order.index(o) for o in opts]))

sql = ['-- Catálogo ampliado y azar sin repetir entre partidas (22 dic 2026).',
       '-- 1) Preguntas nuevas de Adivínalo y Mentiroso. 2) Las preguntas se eligen entre las menos usadas en TODAS las',
       '--    salas (antes solo se miraba la sala actual, y cada tele nueva es una sala nueva). 3) En las preguntas de número',
       '--    solo acierta quien queda dentro del margen (años ±2; el resto ±10 %), no el más cercano aunque esté lejos.',
       'begin;']
sql.append('with nuevas(slug, category, type, difficulty, prompt, options, unit, solution) as (values')
sql.append(',\n'.join(f"  ({q(s)}, {q(c)}, {q(t)}, {d}, {q(p)}, {arr(o)}, {q(u) if u else 'null'}, {q(json.dumps(sol, ensure_ascii=False))}::jsonb)"
                      for s, c, t, d, p, o, u, sol in rows) + '\n), ins as (')
sql.append('  insert into public.quiz_questions(slug, category, type, difficulty, prompt, options, unit, published)')
sql.append('  select slug, category, type, difficulty, prompt, options, unit, true from nuevas')
sql.append('  where not exists(select 1 from public.quiz_questions x where x.slug = nuevas.slug or x.prompt = nuevas.prompt)')
sql.append('  returning id, slug)')
sql.append('insert into game_private.quiz_answers(question_id, solution) select ins.id, nuevas.solution from ins join nuevas using (slug);')
sql.append('')
sql.append('insert into game_private.lie_questions(prompt, answer, accepted, house_lies) values')
sql.append(',\n'.join(f'  ({q(p)}, {q(a)}, {arr(acc)}, {arr(h)})' for p, a, acc, h in LIE))
sql.append('on conflict (prompt) do nothing;')
sql.append('')

def patch(name, pairs):
    text = (defs / f'{name}.sql').read_text().strip()
    for old, new in pairs:
        assert text.count(old) >= 1, (name, old[:60])
        text = text.replace(old, new)
    sql.append(text + ';')
    sql.append('')

patch('quiz_build_schedule', [(
 "order by exists(select 1 from game_private.quiz_schedule s join game_private.quiz_matches old on old.id=s.match_id where old.room_id=m.room_id and s.question_id=q.id), random() limit 1;",
 "order by coalesce((select max(old.created_at) from game_private.quiz_schedule s join game_private.quiz_matches old on old.id=s.match_id where s.question_id=q.id and old.id<>m.id), '-infinity'::timestamptz), random() limit 1;")])
patch('lie_launch', [(
 "exists(select from game_private.lie_rounds lr join game_private.lie_matches lm on lm.id = lr.match_id\n        where lm.room_id = p_room and lr.question_id = q.id) as used",
 "coalesce((select max(lm.created_at) from game_private.lie_rounds lr join game_private.lie_matches lm on lm.id = lr.match_id\n        where lr.question_id = q.id), '-infinity'::timestamptz) as used")])
patch('sketch_launch', [(
 "exists(select from game_private.sketch_duels d join game_private.sketch_matches m on m.id = d.match_id\n        where m.room_id = p_room and d.item_id = i.id) as used",
 "coalesce((select max(m.created_at) from game_private.sketch_duels d join game_private.sketch_matches m on m.id = d.match_id\n        where d.item_id = i.id), '-infinity'::timestamptz) as used")])
patch('contest_schedule', [(
 " and g.room_id=(select room_id from public.games where id=p_game_id) and g.id<>p_game_id), '-infinity'::timestamptz)",
 " and g.id<>p_game_id), '-infinity'::timestamptz)")])
patch('quiz_resolve', [(
 "correct=case when q.type='number' then abs(response::text::numeric-sol::text::numeric)=best else response=sol end",
 "correct=case when q.type='number' then abs(response::text::numeric-sol::text::numeric)<=case when q.unit='año' then 2 else floor(abs(sol::text::numeric)*0.1) end else response=sol end")])
sql.append('commit;')
out.write_text('\n'.join(sql) + '\n')
print(len(rows), 'preguntas de Adivínalo,', len(LIE), 'de Mentiroso ->', out)
