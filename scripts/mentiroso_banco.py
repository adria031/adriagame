"""Banco de Mentiroso: datos curiosos y verdaderos con un hueco (___).

Uso: python3 scripts/mentiroso_banco.py > supabase/migrations/<fecha>_mentiroso_banco.sql
Formato de cada línea:  frase con ___ | verdad | otras formas de decir la verdad (; ) | tres mentiras de la casa (; )
Las «otras formas» sirven para avisar a quien escribe la verdad sin querer («¡Eso es verdad! Inventa otra»).
Las mentiras de la casa solo salen si hay pocas mentiras de jugadores (para que siempre haya al menos 4 opciones).
"""
import sys

BANCO = """
Los flamencos son rosas por ___ que comen. | las gambas | gambas; camarones; crustáceos; los camarones | las fresas; el sol; los tomates
Los pulpos tienen ___ corazones. | tres | 3 | dos; cinco; ocho
El animal nacional de Escocia es el ___. | unicornio | el unicornio | ciervo; águila; lobo
En verano, por el calor, la Torre Eiffel puede crecer hasta ___ centímetros. | 15 | quince | 2; 50; 30
El corazón de una ballena azul es tan grande como ___. | un coche | coche; un coche pequeño | una nevera; una casa; un sofá
El estómago de una vaca tiene ___ compartimentos. | cuatro | 4 | dos; siete; diez
Un caracol puede dormir hasta ___ años seguidos. | tres | 3 | diez; siete; uno
La miel bien guardada nunca ___. | caduca | se estropea; se pudre; se pone mala; se echa a perder | se derrite; cambia de color; pierde el sabor
Las nutrias duermen ___ para que la corriente no las separe. | cogidas de la mano | de la mano; agarradas de la mano; cogidas de las manos | abrazadas a un árbol; una encima de otra; en fila
Los ojos de un avestruz son más grandes que su ___. | cerebro | el cerebro | pico; corazón; estómago
Los plátanos son ligeramente ___. | radiactivos | radioactivos | venenosos; magnéticos; alcohólicos
La fresa es la única fruta con las semillas ___. | por fuera | fuera; en el exterior; afuera; por el exterior | en el centro; de chocolate; en la hoja
Antes de llamarse Google, el buscador se llamaba ___. | BackRub | Back Rub | Googol; SearchMe; Larry
El monte Everest crece unos ___ milímetros cada año. | 4 | cuatro | 20; 1; 50
La jirafa tiene ___ vértebras en el cuello, las mismas que una persona. | siete | 7 | veinte; doce; catorce
La palabra «robot» viene del checo y significa ___. | trabajo forzado | trabajo; trabajos forzados; servidumbre; esclavo | máquina; hierro; juguete
Los delfines duermen con medio ___ despierto. | cerebro | el cerebro | cuerpo; corazón; pulmón
En Venus, un día dura más que un ___. | año | un año | mes; siglo; eclipse
Las abejas son capaces de reconocer ___ humanas. | caras | rostros; las caras | voces; huellas; sonrisas
Los tiburones ya existían antes que ___. | los árboles | árboles | las medusas; los corales; las bacterias
El único continente donde no hay hormigas es ___. | la Antártida | Antártida; la Antártica; Antártica | Oceanía; Europa; Asia
La Mona Lisa no tiene ___. | cejas | las cejas | manos; nariz; pelo
Un pingüino emperador puede aguantar bajo el agua más de ___ minutos. | 20 | veinte | 5; 60; 2
Los cocodrilos no pueden sacar ___. | la lengua | lengua | los dientes; las uñas; las patas
Las manzanas flotan porque una cuarta parte de ellas es ___. | aire | | azúcar; agua; piel
El hueso más pequeño del cuerpo humano está en ___. | el oído | oído; la oreja; oreja | el dedo meñique; la nariz; el ojo
Un rayo está unas ___ veces más caliente que la superficie del Sol. | cinco | 5 | dos; cien; diez
Según las encuestas, el color favorito del mundo es el ___. | azul | | rojo; verde; morado
Las huellas dactilares de los koalas son casi idénticas a las de ___. | los humanos | humanos; las personas; personas; la gente | los monos; los osos; los perros
Los cuervos pueden guardarle ___ a una persona durante años. | rencor | manía | monedas; comida; regalos
El animal que más personas mata cada año es el ___. | mosquito | el mosquito; mosquitos | tiburón; león; cocodrilo
En los caballitos de mar, quien se queda embarazado es el ___. | macho | padre; el padre; el macho; papá | abuelo; más grande; más joven
Las estrellas de mar no tienen ___. | cerebro | sangre; el cerebro | boca; ojos; estómago
Australia es más ancha que ___. | la Luna | Luna | Rusia; Marte; el Sol
Un perezoso puede aguantar la respiración más tiempo que ___. | un delfín | los delfines; delfines; delfín | una ballena; un cocodrilo; una tortuga
En escocés hay más de 400 palabras para decir ___. | nieve | la nieve | lluvia; whisky; niebla
La palabra «chocolate» viene del ___. | náhuatl | nahuatl; azteca; mexica | maya; quechua; latín
El primer animal en dar vueltas a la Tierra fue una perra llamada ___. | Laika | | Luna; Sputnik; Rocky
En Suiza es ilegal tener solo un ___, porque se sentiría solo. | cobaya | conejillo de indias; cuy; cobayo | gato; pez; loro
Los pulpos tienen la sangre de color ___. | azul | | verde; negro; transparente
Cleopatra vivió más cerca de la llegada del hombre a ___ que de la construcción de la Gran Pirámide. | la Luna | Luna | América; el Polo Norte; Marte
Todos los peces payaso nacen siendo ___. | machos | macho | ciegos; sin aletas; verdes
La lengua de una ballena azul pesa lo mismo que un ___. | elefante | un elefante | coche; caballo; piano
Los gatos no pueden notar el sabor ___. | dulce | lo dulce; del azúcar | salado; ácido; amargo
El nombre oficial completo de Bangkok tiene más de ___ letras. | 160 | ciento sesenta | 40; 90; 300
Los elefantes adultos no pueden ___. | saltar | dar saltos | nadar; tumbarse; estornudar
Las mariposas notan el sabor con ___. | las patas | patas; los pies; pies | las alas; los ojos; la cola
En el espacio, un astronauta puede crecer hasta ___ centímetros. | 5 | cinco | 20; 1; 50
Un nonágono tiene ___ lados. | nueve | 9 | once; noventa; doce
Bajo el pelo blanco, la piel de los osos polares es de color ___. | negro | negra | rosa; blanco; azul
En griego, «hipopótamo» significa ___. | caballo de río | caballo del río; caballo de rio; caballo fluvial | gordo del agua; toro gris; boca enorme
Las primeras zanahorias que se cultivaron eran de color ___. | morado | morada; púrpura; violeta; lila | azul; rojo; negro
El país más pequeño del mundo es ___. | el Vaticano | Vaticano; la Ciudad del Vaticano; Ciudad del Vaticano | Mónaco; Andorra; San Marino
El único pájaro que puede volar hacia atrás es el ___. | colibrí | el colibrí | búho; loro; gorrión
Las ratas se ríen cuando les hacen ___. | cosquillas | | caras; ruido; música
Venus gira en sentido ___ al de casi todos los planetas. | contrario | opuesto; inverso; al revés; contrario al | diagonal; vertical; igual
La Estatua de la Libertad fue un regalo de ___. | Francia | los franceses | Inglaterra; España; Italia
Las gallinas son descendientes de los ___. | dinosaurios | los dinosaurios | pavos; patos; pingüinos
El cuerpo de una persona adulta tiene ___ huesos. | 206 | doscientos seis | 150; 300; 412
Un caracol tiene miles de ___. | dientes | | ojos; patas; corazones
En Islandia no hay ___. | mosquitos | ni un mosquito | árboles; playas; perros
Técnicamente, la sandía es una ___. | baya | | verdura; legumbre; nuez
Las jirafas se limpian las orejas con ___. | la lengua | lengua; su lengua | las patas; la cola; ramas
El país con más islas del mundo es ___. | Suecia | | Grecia; Filipinas; Indonesia
Lo primero que se vendió en eBay fue un ___ roto. | puntero láser | puntero laser; láser; laser | reloj; ratón; móvil
Los caballos no pueden ___. | vomitar | | dormir de pie; nadar; sudar
El Big Ben no es la torre ni el reloj: es el nombre de ___. | la campana | campana; una campana | el arquitecto; la plaza; el río
Los cangrejos ermitaños viven dentro de ___ de otros animales. | conchas | caparazones; las conchas | cuevas; latas; nidos
Según los ladrones de supermercado, el queso más robado del mundo es el ___. | parmesano | parmigiano | manchego; brie; gouda
Albert Einstein rechazó ser presidente de ___. | Israel | | Suiza; Alemania; Estados Unidos
El nombre de las islas Canarias viene de los ___. | perros | canes; perros grandes | canarios; cañas; canoas
En el escudo de Madrid aparecen un oso y un ___. | madroño | árbol; madroños | roble; toro; olivo
En su origen, el sushi era una forma de conservar el ___. | pescado | pez | arroz; alga; sake
Los Juegos Olímpicos de la antigua Grecia se celebraban en ___. | Olimpia | | Atenas; Esparta; Corinto
Un huevo de avestruz equivale a unos ___ huevos de gallina. | 24 | veinticuatro; 20; veinte | 5; 50; 100
Una piña tarda unos ___ años en crecer. | dos | 2 | cinco; diez; siete
La fregona la inventó el español ___. | Manuel Jalón | Jalón | Isaac Peral; Juan de la Cierva; Narciso Monturiol
El Chupa Chups lo inventó ___. | Enric Bernat | Bernat; Enrique Bernat | Ferran Adrià; Antoni Gaudí; Joan Miró
El futbolín lo patentó el español ___. | Alejandro Finisterre | Finisterre | Ramón y Cajal; Severo Ochoa; Mariano Fortuny
El autogiro, abuelo del helicóptero, lo inventó ___. | Juan de la Cierva | De la Cierva; la Cierva | Isaac Peral; Leonardo Torres Quevedo; Manuel Jalón
Los gatos se pasan durmiendo unos ___ de su vida. | dos tercios | 2/3; el 70%; 70%; setenta por ciento | un cuarto; diez años; nueve décimos
La palabra «ojalá» viene del ___. | árabe | arabe | latín; griego; hebreo
El Coliseo de Roma se llenaba de ___ para hacer batallas navales. | agua | | arena; leones; vino
El primer país en dejar votar a las mujeres fue ___. | Nueva Zelanda | | Suecia; Estados Unidos; Francia
Venecia está construida sobre millones de ___ de madera. | pilotes | troncos; postes; palos; estacas | barcos; tablones de corcho; barriles
Un año en Mercurio dura ___ días de la Tierra. | 88 | ochenta y ocho | 365; 12; 200
En un festival de Japón, los luchadores de sumo intentan hacer llorar a ___. | bebés | un bebé; los bebés; niños | su rival; el árbitro; sus abuelos
El Guernica de Picasso está en el museo ___. | Reina Sofía | Reina Sofia; Museo Reina Sofía | del Prado; Thyssen; Guggenheim
La Sagrada Familia está en obras desde el año ___. | 1882 | | 1950; 1700; 1920
El cerebro gasta alrededor del ___ de la energía del cuerpo. | 20% | 20 por ciento; veinte por ciento; 20; un 20% | 5%; 50%; 80%
Que el agua caliente se congele antes que la fría se llama efecto ___. | Mpemba | | Tesla; Newton; Doppler
Para conquistar a su pareja, algunos pingüinos le regalan ___. | piedras | una piedra; piedrecitas; guijarros | peces; plumas; conchas
Los elefantes son capaces de reconocerse en un ___. | espejo | el espejo | charco de barro; arco iris; dibujo
La fruta del dragón también se llama ___. | pitaya | pitahaya | lichi; maracuyá; carambola
Las ostras pueden cambiar de ___ varias veces en su vida. | sexo | género | color; concha; forma
Los dálmatas nacen ___. | blancos | completamente blancos; sin manchas; todos blancos | negros; marrones; a rayas
Un tercio de los niños de la antigua Roma tenía como juguete un ___. | hueso | | patinete; yoyó; balón de cuero
El lápiz de grafito no lleva ___. | plomo | | madera; carbón; goma
Las tortugas pueden respirar por ___. | el culo | la cloaca; el trasero; el ano | las orejas; los ojos; las uñas
Los osos panda comen durante unas ___ horas al día. | 12 | doce; 14; catorce | 2; 4; 20
El kétchup se vendió al principio como ___. | medicina | un medicamento; medicamento; jarabe | perfume; pintura; pegamento
La Coca-Cola original era de color ___. | verde | | azul; transparente; rojo
Las vacas producen más leche cuando escuchan ___. | música tranquila | música lenta; música; música clásica | cencerros; aplausos; gritos
El récord de un pollo volando seguido es de ___ segundos. | 13 | trece | 2; 60; 90
"""


def items():
    seen = set()
    for n, line in enumerate(l for l in BANCO.strip().splitlines() if l.strip()):
        parts = [p.strip() for p in line.split('|')]
        assert len(parts) == 4, line
        prompt, answer, accepted, lies = parts
        accepted = [a.strip() for a in accepted.split(';') if a.strip()]
        lies = [l.strip() for l in lies.split(';') if l.strip()]
        assert prompt.count('___') == 1, line
        assert len(lies) == 3, line
        truths = {x.lower() for x in [answer, *accepted]}
        assert not truths & {l.lower() for l in lies}, line
        assert prompt.lower() not in seen, 'repetida: ' + prompt
        assert len(prompt) <= 160 and all(len(x) <= 40 for x in [answer, *accepted, *lies]), line
        seen.add(prompt.lower())
        yield prompt, answer, accepted, lies


def q(value):
    return "'" + value.replace("'", "''") + "'"


def arr(values):
    return 'array[' + ', '.join(q(v) for v in values) + ']::text[]'


# Hechos que no cuadran del todo o se discuten: fuera del banco.
DUDOSOS = {
    'Un tercio de los niños de la antigua Roma tenía como juguete un ___.',
    'El récord de un pollo volando seguido es de ___ segundos.',
    'La Coca-Cola original era de color ___.',
    'Las vacas producen más leche cuando escuchan ___.',
    'Según los ladrones de supermercado, el queso más robado del mundo es el ___.',
}

if __name__ == '__main__':
    rows = [r for r in items() if r[0] not in DUDOSOS]
    values = ',\n'.join(f"  ({q(p)}, {q(a)}, {arr(acc)}, {arr(lies)})" for p, a, acc, lies in rows)
    sys.stdout.write(f"""-- Banco de Mentiroso ({len(rows)} datos curiosos y verdaderos), generado con scripts/mentiroso_banco.py.
create table if not exists game_private.lie_questions (
  id bigint generated always as identity primary key,
  prompt text not null unique check (char_length(prompt) between 10 and 160 and prompt like '%\\_\\_\\_%'),
  answer text not null check (char_length(answer) between 1 and 40),
  accepted text[] not null default '{{}}',
  house_lies text[] not null check (cardinality(house_lies) = 3),
  active boolean not null default true
);
alter table game_private.lie_questions enable row level security;
revoke all on game_private.lie_questions from public, anon, authenticated;

insert into game_private.lie_questions(prompt, answer, accepted, house_lies) values
{values}
on conflict (prompt) do update set answer = excluded.answer, accepted = excluded.accepted,
  house_lies = excluded.house_lies, active = true;
""")
