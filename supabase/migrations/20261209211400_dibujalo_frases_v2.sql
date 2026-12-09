-- Banco de frases v2 de Dibújalo: 200 frases curadas (≤ 60 caracteres) en sustitución del
-- banco combinatorio inicial, que tenía 68 frases de más de 60 caracteres y muchas repetidas.
-- No se borra nada: las frases anteriores quedan retiradas (active = false) y pueden reactivarse.
-- draw_create elige frases activas y prioriza las que no han salido en partidas previas de la sala.
alter table game_private.draw_prompts add column if not exists active boolean not null default true;
update game_private.draw_prompts set active = false where kind = 'phrase';
insert into game_private.draw_prompts(kind, body, active)
select 'phrase', body, true from unnest(array[
'Un pulpo haciendo la declaración de la renta',
'Una abuela haciendo surf en una paella',
'Un dinosaurio bailando en una boda',
'Un gato pilotando un avión de papel',
'Una patata levantando pesas en el gimnasio',
'Un robot regando un cactus',
'Un pingüino tomando el sol en la playa',
'Una vaca leyendo el periódico en el metro',
'Un caracol ganando una carrera de motos',
'Un tiburón con flotador en una piscina',
'Una jirafa atascada en un ascensor',
'Un oso polar vendiendo helados',
'Un pollo haciendo yoga en una nube',
'Un elefante escondido detrás de una farola',
'Una sandía con gafas de sol',
'Un fantasma tendiendo la ropa',
'Un vampiro en la playa con sombrilla',
'Un mapache robando una pizza',
'Una tostada que se ha quedado dormida',
'Un cohete aparcado en doble fila',
'Un perro paseando a su dueño',
'Una oveja contando personas para dormir',
'Un pez de colores en una pecera de vino',
'Un cocodrilo en el dentista',
'Una tortuga con turbo',
'Un búho trabajando en el turno de noche',
'Un plátano haciendo de teléfono',
'Un astronauta perdido en el supermercado',
'Una sirena en una bañera diminuta',
'Un rey jugando a la Play en su trono',
'Un pirata con miedo al agua',
'Una gallina cruzando un paso de cebra',
'Un camello en una pista de hielo',
'Un castillo de arena con piscina',
'Un cactus pidiendo un abrazo',
'Una nube lloviendo solo sobre un señor',
'Un erizo inflando un globo',
'Un mago que ha perdido su conejo',
'Un conejo sacando a un mago del sombrero',
'Una momia haciéndose la manicura',
'Un zombi en una clase de baile',
'Un pato con chubasquero',
'Una ballena en un tobogán acuático',
'Un hámster corriendo un maratón',
'Una abuela motorista con casco de flores',
'Un abuelo haciendo skate',
'Un bebé dirigiendo una orquesta',
'Un semáforo con sueño',
'Una lavadora centrifugando a un gato',
'Un calcetín buscando a su pareja',
'Un sofá huyendo de una mudanza',
'Una tetera tomando el té',
'Un huevo frito en una tumbona',
'Una hamburguesa con sombrero de copa',
'Un helado derritiéndose en el desierto',
'Un pulpo tocando cuatro guitarras a la vez',
'Un caballo en patinete',
'Una araña tejiendo una bufanda',
'Un ratón asustando a un elefante',
'Un león con rulos en la peluquería',
'Un mono haciendo una videollamada',
'Una foca haciendo malabares con peces',
'Un loro chivándose en clase',
'Un dragón encendiendo una barbacoa',
'Un unicornio atascado en un atasco',
'Una bruja barriendo con su escoba',
'Un caballero con armadura en la piscina',
'Un vikingo en una tienda de muebles',
'Un panda comiendo palillos chinos',
'Una lechuza con gafas de leer',
'Un tiranosaurio intentando aplaudir',
'Un murciélago colgado del revés en el bus',
'Una estrella de mar haciendo la estrella',
'Un cangrejo caminando hacia delante',
'Una langosta en una sauna',
'Un perezoso ganando una carrera',
'Un canguro con la mochila del cole',
'Un koala abrazado a una farola',
'Un flamenco haciendo equilibrio en un pie',
'Una medusa con paraguas',
'Un caracol con casa de dos plantas',
'Un gusano dentro de una manzana con tele',
'Una abeja atendiendo en una ventanilla',
'Una hormiga cargando una sandía',
'Un mosquito con pajita',
'Un escarabajo en una pasarela de moda',
'Un gallo que se ha dormido',
'Un pavo real presumiendo en el espejo',
'Un cerdito en un barro de lujo',
'Una vaca saltando por encima de la luna',
'Un burro con alas',
'Un toro en una tienda de porcelana',
'Una cabra en lo alto de una nevera',
'Un pez espada en un duelo de esgrima',
'Un pulpo abrazando a ocho personas',
'Una gamba con traje de baño',
'Una sardina bailando dentro de su lata',
'Un buzo encontrando un tesoro de calcetines',
'Un submarino en una bañera',
'Un faro con gafas',
'Un volcán estornudando',
'Una montaña con gorro de lana',
'Un árbol esperando el autobús',
'Una flor gigante comiéndose un jardinero',
'Un champiñón con paraguas',
'Una zanahoria haciendo footing',
'Un brócoli con peluca',
'Una cebolla haciendo llorar a un cocinero',
'Un tomate sonrojado',
'Un limón haciendo muecas',
'Una piña con corona de rey',
'Una fresa en una bañera de nata',
'Un donut usado como flotador',
'Un churro bañándose en chocolate',
'Una tortilla dando la vuelta sola',
'Un bocadillo de nubes',
'Una pizza con forma de cuadrado',
'Un plato de espaguetis con pelos',
'Una croqueta en un concurso de belleza',
'Un queso con agujeros por donde se ve la luna',
'Un yogur caducado con barba',
'Una magdalena volando con globos',
'Una tarta de cumpleaños con mil velas',
'Un café con leche haciendo spinning',
'Una cafetera echando humo de enfado',
'Un microondas bailando',
'Una nevera llena de pingüinos',
'Un tostador lanzando tostadas al techo',
'Una aspiradora comiéndose un calcetín',
'Una lámpara con miedo a la oscuridad',
'Un reloj llegando tarde',
'Un despertador lanzado por la ventana',
'Un paraguas del revés por el viento',
'Una bicicleta de tres pisos',
'Un coche con piernas',
'Un autobús lleno de ovejas',
'Un tren pasando por una montaña de nata',
'Un avión aterrizando en un tejado',
'Un barco dentro de una botella',
'Un globo aerostático con forma de vaca',
'Un tractor en una carrera de Fórmula 1',
'Un patinete con motor de cohete',
'Un ascensor que va hacia los lados',
'Una escalera que no lleva a ninguna parte',
'Una puerta abierta en mitad del campo',
'Una ventana mirando por otra ventana',
'Un cuadro de un señor que se escapa del marco',
'Una estatua rascándose la nariz',
'Un espantapájaros con miedo a los pájaros',
'Un muñeco de nieve en verano',
'Papá Noel en bañador',
'Un elfo de vacaciones en la playa',
'Un reno con luces de Navidad en las astas',
'Un fantasma con la sábana manchada de tomate',
'Una calabaza enfadada',
'Un esqueleto haciendo abdominales',
'Un robot enamorado de una tostadora',
'Un extraterrestre pidiendo direcciones',
'Un ovni abduciendo una vaca',
'Un marciano en un parque de bolas',
'Un planeta con un anillo de cebolla',
'La luna comiéndose un queso',
'El sol con crema solar',
'Una estrella fugaz con prisa',
'Un arcoíris saliendo de un grifo',
'Un pararrayos escondiéndose de un rayo',
'Un tornado de palomitas',
'Una lluvia de ranas',
'Un caracol en un atasco',
'Un pájaro haciendo un nido en un sombrero',
'Un nido con huevos de chocolate',
'Un huevo que no quiere salir del cascarón',
'Un pollito con casco de obra',
'Un topo con gafas de bucear',
'Una ardilla guardando bellotas en un banco',
'Un lobo disfrazado de oveja',
'Una oveja disfrazada de lobo',
'Caperucita repartiendo pizzas',
'Un príncipe besando a una rana con mascarilla',
'Una princesa rescatando a un dragón',
'Un gigante en un coche diminuto',
'Un enano en un coche gigante',
'Un detective buscando sus gafas',
'Un ladrón robando una nube',
'Un policía multando a un caracol',
'Un bombero apagando una tarta',
'Un médico curando a un osito de peluche',
'Un dentista con dientes de vampiro',
'Un peluquero cortando el pelo a un cactus',
'Un cartero perseguido por un buzón',
'Un jardinero regando a una persona',
'Un cocinero cocinando con un lanzallamas',
'Una profesora con alumnos que son patos',
'Un árbitro sacando tarjeta a una paloma',
'Un futbolista chutando una sandía',
'Un portero hinchable',
'Un tenista jugando contra una pared',
'Un nadador en una piscina de gelatina',
'Un esquiador en una montaña de azúcar',
'Un payaso serio en una reunión de trabajo'
]) body
on conflict (kind, body) do update set active = true;

create or replace function game_private.draw_create(p_room uuid, p_players uuid[], p_length integer, p_chains integer, p_timings jsonb)
returns uuid language plpgsql set search_path='' as $$
declare
  new_match uuid;
  roster integer := cardinality(p_players);
begin
  if roster not between 4 and 8 or p_length not in (4,6) or p_length > roster
    or p_chains not between 1 and roster
    or (select count(distinct id) from unnest(p_players) id)<>roster
    or (select count(*) from public.players where room_id=p_room and id=any(p_players) and status='active')<>roster
    or exists (
      select from unnest(array['phrase','drawing','description','titles','preview','vote','reveal','scores']) phase
      where coalesce((p_timings->>phase)::numeric,0) not between 1 and 300
    ) then
    raise exception 'INVALID_DRAW_CONFIGURATION';
  end if;
  insert into game_private.draw_matches(room_id, phase, chain_length, chain_count, timings, deadline)
  values(p_room,'phrase',p_length,p_chains,p_timings,clock_timestamp()+make_interval(secs=>(p_timings->>'phrase')::float8))
  returning id into new_match;

  insert into game_private.draw_players(match_id,player_id,seat,display_name,character_id,accessory_id)
  select new_match,p.id,roster_row.position-1,p.display_name,p.character_id,p.accessory_id
  from unnest(p_players) with ordinality roster_row(id,position) join public.players p using(id);

  insert into game_private.draw_turns(match_id,chain,step,player_id)
  select new_match,chain,step,p_players[1+(chain-1+step)%roster]
  from generate_series(1,p_chains) chain cross join generate_series(0,p_length-1) step;

  with cues as (
    select body,row_number() over () as chain from (
      select body from game_private.draw_prompts p where kind='phrase' and active
      order by exists(select from game_private.draw_turns t join game_private.draw_matches dm on dm.id=t.match_id
        where dm.room_id=p_room and t.step=0 and t.cue=p.body), random() limit p_chains
    ) chosen
  )
  update game_private.draw_turns t set cue=cues.body from cues
  where t.match_id=new_match and t.step=0 and t.chain=cues.chain;

  insert into game_private.draw_titles(match_id,chain,player_id)
  select new_match,chain,p_players[1+(chain-1+offset_in_chain)%roster]
  from generate_series(1,p_chains) chain cross join (values (1),(2)) offsets(offset_in_chain);
  return new_match;
end $$;
revoke all on function game_private.draw_create(uuid,uuid[],integer,integer,jsonb) from public,anon,authenticated;
