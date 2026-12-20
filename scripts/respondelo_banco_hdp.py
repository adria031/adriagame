"""Banco de Respóndelo «para adultos», al estilo de los juegos de cartas tipo HDP (frases para completar con
humor negro, sexo, alcohol y miserias cotidianas). Preguntas originales, escritas para Adria Game.

Uso: python3 scripts/respondelo_banco_hdp.py > supabase/migrations/20261220110000_respondelo_banco_hdp.sql

Las preguntas antiguas no se borran: se despublican (published = false), así las partidas viejas siguen
enlazando a su pregunta y se pueden volver a publicar si hace falta.
"""

# Rondas normales: (categoría, frase). Frases abiertas que piden un remate, nada de «el nombre de una app».
NORMALES = [
    # Sexo y ligoteo
    ('sexo', 'Lo que de verdad significa «vamos a tomar la última» a las cuatro de la mañana.'),
    ('sexo', 'Mi ex me dejó una nota en la nevera que decía: «Te dejo por ___».'),
    ('sexo', 'Lo peor que puedes gritar en pleno clímax.'),
    ('sexo', 'En mi perfil de citas pone «busco algo serio», pero en realidad busco ___.'),
    ('sexo', 'El juguete erótico más vendido en el Mercadona sería…'),
    ('sexo', 'Lo que encontró mi madre en mi mesilla y por lo que no me habla desde Navidad.'),
    ('sexo', 'La excusa más triste para no quitarse los calcetines en la cama.'),
    ('sexo', 'Mi primera vez fue tan mala que acabé ___.'),
    ('sexo', 'El fetiche más raro de mi vecino del quinto, según las paredes de papel.'),
    ('sexo', 'Una postura del Kamasutra que inventaría un funcionario.'),
    ('sexo', 'Lo que le susurré al oído y le hizo llamar a un taxi.'),
    ('sexo', 'Mi cita me dijo «sorpréndeme» y yo saqué ___.'),
    ('sexo', 'La peor frase para ligar en un tanatorio.'),
    ('sexo', 'Nadie lo dice en voz alta, pero lo que más pone en una boda es ___.'),
    ('sexo', 'El mensaje que mandé borracho a las 3:47 y ahora vivo con miedo.'),
    ('sexo', 'Lo primero que hago después de un polvo malo.'),
    ('sexo', 'Mi pareja y yo tenemos una palabra de seguridad: «___».'),
    ('sexo', 'Lo que se esconde de verdad detrás del «es que me duele la cabeza».'),
    ('sexo', 'El regalo de San Valentín que acabó en denuncia.'),
    ('sexo', 'Le pedí que me hablara sucio y me dijo…'),
    ('sexo', 'La razón por la que ya no me dejan entrar en el Ikea.'),
    ('sexo', 'Una cosa que no deberías decir mientras te desnudas por primera vez delante de alguien.'),
    ('sexo', 'La canción que suena en mi cabeza durante el sexo.'),
    ('sexo', 'Mi suegra nos pilló en plena faena y solo dijo: «___».'),
    ('sexo', 'Lo que significa realmente «tengo una pareja abierta».'),
    # Alcohol y fiesta
    ('alcohol', 'Lo que hice anoche y que solo sé por las historias de Instagram de otros.'),
    ('alcohol', 'El chupito de la casa en un bar de mala muerte lleva ___.'),
    ('alcohol', 'Lo que me encontré en el bolsillo después de la despedida de soltero.'),
    ('alcohol', 'Desperté en una bañera, sin cejas y abrazado a ___.'),
    ('alcohol', 'El peor sitio para vomitar en una boda.'),
    ('alcohol', 'La frase que dice todo borracho justo antes de liarla.'),
    ('alcohol', 'Mi resaca tiene nombre y apellidos: ___.'),
    ('alcohol', 'Lo que dicen las normas no escritas de un botellón de jubilados.'),
    ('alcohol', 'El cóctel más asqueroso de la noche: ginebra, Fanta y ___.'),
    ('alcohol', 'Llamé a mi jefe a las cinco de la mañana para decirle…'),
    ('alcohol', 'Lo que pasa en Benidorm se queda en Benidorm, salvo ___.'),
    ('alcohol', 'La peor decisión que se puede tomar con un kebab en la mano.'),
    ('alcohol', 'La excusa que le di al portero para que me dejara entrar.'),
    ('alcohol', 'Lo que gritan las abuelas en la verbena después del tercer anís.'),
    ('alcohol', 'Lo último que recuerdo de la cena de empresa.'),
    ('alcohol', 'Mi grupo de amigos tiene un juego de beber: cada vez que alguien ___, chupito.'),
    ('alcohol', 'La foto que me hicieron en Nochevieja y que mi madre tiene de fondo de pantalla.'),
    # Humor negro y muerte
    ('negro', 'Lo que pone en la letra pequeña de mi testamento.'),
    ('negro', 'La peor canción para el funeral de tu jefe.'),
    ('negro', 'Mi abuela, en su lecho de muerte, solo pudo decir: «___».'),
    ('negro', 'El servicio extra más caro de la funeraria.'),
    ('negro', 'Lo que haría el día que me diagnostiquen que me quedan 24 horas.'),
    ('negro', 'La forma más ridícula de acabar en el telediario.'),
    ('negro', 'El primer mensaje que mandaría desde el más allá.'),
    ('negro', 'Lo que la familia encontró en el disco duro del abuelo.'),
    ('negro', 'El epitafio que me merezco.'),
    ('negro', 'La herencia que nadie quiere recibir.'),
    ('negro', 'Lo que el cura no se atrevió a decir en el funeral.'),
    ('negro', 'Mi plan de jubilación consiste básicamente en ___.'),
    ('negro', 'Lo que pondría en mi lápida si fuese honesto.'),
    ('negro', 'El detalle que convirtió el velatorio en una fiesta.'),
    ('negro', 'La peor noticia que te pueden dar en la sala de espera del dentista.'),
    ('negro', 'El cáterin de mi funeral será a base de ___.'),
    ('negro', 'Lo que de verdad hay en la urna de las cenizas del tío Paco.'),
    ('negro', 'Ahora en Netflix: un documental de seis capítulos sobre ___.'),
    # Familia
    ('familia', 'Lo que se dice en el grupo de WhatsApp de la familia cuando yo no estoy.'),
    ('familia', 'El tema prohibido en la cena de Nochebuena desde el año pasado.'),
    ('familia', 'Mi madre lo llama «un detallito», yo lo llamo ___.'),
    ('familia', 'Lo que me contestó mi padre cuando le dije que me había enamorado.'),
    ('familia', 'El secreto de familia que salió a la luz con un test de ADN.'),
    ('familia', 'La verdadera razón por la que mi tía lleva veinte años sin venir a Navidad.'),
    ('familia', 'El cuñado de turno siempre acaba la cena hablando de ___.'),
    ('familia', 'Lo que la abuela esconde en el bolso desde 1987.'),
    ('familia', 'Mi suegro me recibió en su casa con un apretón de manos y ___.'),
    ('familia', 'El peor regalo que puedes hacerle a tu suegra.'),
    ('familia', 'La frase de mi madre que me persigue hasta en sueños.'),
    ('familia', 'Lo que descubrí al mirar el historial del ordenador de mis padres.'),
    ('familia', 'La comida familiar de los domingos terminó en urgencias por culpa de ___.'),
    ('familia', 'Me dijeron que era adoptado, y lo peor es que me adoptaron ___.'),
    # Trabajo
    ('trabajo', 'Lo que de verdad hago en las reuniones de Teams con la cámara apagada.'),
    ('trabajo', 'El motivo de mi despido según la carta oficial.'),
    ('trabajo', 'Lo que no se puede decir en una entrevista de trabajo, pero yo dije.'),
    ('trabajo', 'El correo que mandé a «responder a todos» sin querer.'),
    ('trabajo', 'Mi mayor logro profesional es ___.'),
    ('trabajo', 'La nueva norma de la oficina después de lo del amigo invisible.'),
    ('trabajo', 'Recursos Humanos me ha llamado otra vez por ___.'),
    ('trabajo', 'Lo que hay de verdad en la taza del jefe que pone «el mejor jefe del mundo».'),
    ('trabajo', 'La excusa para faltar al trabajo que nadie se ha atrevido a cuestionar.'),
    ('trabajo', 'El teambuilding de este año consiste en ___.'),
    ('trabajo', 'Lo que hago cuando el jefe dice «tenemos que hablar».'),
    ('trabajo', 'El trabajo peor pagado del mundo: catador de ___.'),
    # Cuerpo y miserias
    ('cuerpo', 'El olor que define mi piso de estudiantes.'),
    ('cuerpo', 'Lo que encontró el médico durante la revisión y que no esperaba.'),
    ('cuerpo', 'Mi superpoder es ___, pero solo funciona cuando estoy desnudo.'),
    ('cuerpo', 'La depilación salió mal y ahora tengo ___.'),
    ('cuerpo', 'El ruido que hizo mi cuerpo en clase de yoga.'),
    ('cuerpo', 'Lo que le pregunté a Google a las tres de la mañana.'),
    ('cuerpo', 'Mi tatuaje más vergonzoso es un ___ en el culo.'),
    ('cuerpo', 'La razón por la que ya no me dejan entrar en el spa.'),
    ('cuerpo', 'Lo que hago en el baño de casa ajena para que no se oiga.'),
    ('cuerpo', 'El remedio de la abuela para la resaca, el desamor y ___.'),
    ('cuerpo', 'Lo que el dermatólogo me dijo que dejara de frotarme.'),
    ('cuerpo', 'Mi dieta milagro consiste en comer solo ___.'),
    # Sociedad, vecinos y vida adulta
    ('vida', 'Lo que tiene el vecino de arriba que hace ese ruido todas las noches.'),
    ('vida', 'La reunión de la comunidad se suspendió por culpa de ___.'),
    ('vida', 'Lo que hice con el dinero de la Comunión.'),
    ('vida', 'Mi terapeuta ha dejado de cobrarme porque dice que ___.'),
    ('vida', 'El crimen perfecto empieza con un táper de croquetas y ___.'),
    ('vida', 'La razón por la que me han echado del grupo de padres del colegio.'),
    ('vida', 'Lo que gritaría si me cayera en directo en Masterchef.'),
    ('vida', 'Lo que se escucha en un coche de autoescuela a punto de suspender.'),
    ('vida', 'La reseña de una estrella que dejé en el sex shop del polígono.'),
    ('vida', 'Lo que pone en mi historial de multas.'),
    ('vida', 'Mi pareja me pilló el historial y había buscado ___.'),
    ('vida', 'Lo que dice un aviso de la DGT que nadie se atreve a poner.'),
    ('vida', 'El secreto del éxito de la peluquería del barrio: ___.'),
    ('vida', 'Lo peor que te puedes encontrar debajo del colchón de un hotel.'),
    ('vida', 'El nuevo reality de Telecinco: diez solteros, una isla y ___.'),
    ('vida', 'Lo que un okupa dejaría escrito en la pared de tu casa.'),
    ('vida', 'La pregunta que no se le hace a una vidente después de dos vinos.'),
    ('vida', 'Lo que me contestó el de Hacienda cuando le pregunté qué era desgravable.'),
    ('vida', 'Lo primero que haría si me tocara el Gordo de Navidad, y de lo que me arrepentiría.'),
    ('vida', 'La peor señal de que tu compañero de piso es un psicópata.'),
    ('vida', 'El verdadero motivo por el que cancelaron la procesión de este año.'),
    ('vida', 'Lo que hay escrito en la pared del baño de la discoteca.'),
    ('vida', 'Mi horóscopo de hoy dice: «Cuidado con ___».'),
    ('vida', 'La forma más cutre de pedir matrimonio.'),
    ('vida', 'Lo que le pedí a los Reyes Magos con 35 años.'),
    ('vida', 'Mi madre cree que trabajo en un banco, pero en realidad me dedico a ___.'),
    ('vida', 'El nuevo sabor de Doritos que nadie pidió.'),
    ('vida', 'Lo que se compra la gente a las 2 de la mañana en una gasolinera.'),
    ('vida', 'La mejor forma de animar un velatorio aburrido.'),
    ('vida', 'Lo que hice en el último cumpleaños infantil y por lo que ya no me invitan.'),
    ('vida', 'La pregunta que me hizo la policía y que no supe responder.'),
    ('vida', 'Lo que solo se puede decir en un audio de WhatsApp de siete minutos.'),
    ('vida', 'Lo que me hizo bajar del autobús en marcha.'),
    ('vida', 'El motivo por el que el karaoke terminó con la Guardia Civil.'),
    ('vida', 'La peor cosa que puedes oler en un ascensor a las ocho de la mañana.'),
    ('vida', 'La nueva atracción de Port Aventura para mayores de 18.'),
    ('vida', 'Mi gato me mira raro desde que ___.'),
    ('vida', 'Lo que llevo años diciendo que haré «el lunes».'),
    ('vida', 'La señal definitiva de que la fiesta se ha descontrolado.'),
    ('vida', 'El mejor sitio para esconder un cadáver, según mi tía.'),
    ('vida', 'Lo que puse en el amigo invisible y por lo que ahora hay un juicio.'),
    ('vida', 'El tuit que me costó la carrera política.'),
    ('vida', 'Lo que hay de verdad en la caja fuerte del hotel.'),
    ('vida', 'La razón por la que me echaron de la academia de baile.'),
    ('vida', 'Mi plan para conquistar el mundo empieza por ___.'),
    ('vida', 'El nombre que le pondría a mi grupo de música si me divorciara mañana.'),
    ('vida', 'Lo que contesta Siri cuando le preguntas por el sentido de la vida a las cuatro de la mañana.'),
    ('vida', 'La peor manera de anunciar un embarazo en una cena familiar.'),
    ('vida', 'Lo que traje de recuerdo de mi viaje a Ámsterdam.'),
    ('vida', 'El último deseo de un condenado que pide algo muy raro.'),
]

# Algunas con respuesta de la casa (para partidas de prueba con una sola persona).
CASA = {
    'Lo que hice anoche y que solo sé por las historias de Instagram de otros.': 'Un tutorial de twerking encima de la barra del Burger.',
    'Lo que pone en la letra pequeña de mi testamento.': 'El que llore menos se queda con la Thermomix.',
    'El motivo de mi despido según la carta oficial.': 'Uso indebido de la impresora para fines artísticos.',
    'Lo que se dice en el grupo de WhatsApp de la familia cuando yo no estoy.': 'Que ya no estoy para tener hijos y que el perro está más gordo.',
    'Mi primera vez fue tan mala que acabé ___.': 'pidiendo perdón al Señor y a la vecina.',
    'El peor sitio para vomitar en una boda.': 'Dentro del sobre del regalo.',
    'Lo que encontró mi madre en mi mesilla y por lo que no me habla desde Navidad.': 'Su propio vibrador.',
    'El epitafio que me merezco.': 'Aquí yace alguien que dijo «solo una cerveza».',
    'Lo que de verdad hago en las reuniones de Teams con la cámara apagada.': 'Depilarme las piernas con cera caliente.',
    'El olor que define mi piso de estudiantes.': 'Lentejas de hace tres semanas y desesperación.',
    'Lo que tiene el vecino de arriba que hace ese ruido todas las noches.': 'Una cabra, un tambor y muchas ganas de vivir.',
    'La peor frase para ligar en un tanatorio.': '¿Vienes mucho por aquí?',
    'Lo último que recuerdo de la cena de empresa.': 'Al de contabilidad haciendo la croqueta por el pasillo.',
    'El servicio extra más caro de la funeraria.': 'Que el muerto salude al salir.',
    'La forma más cutre de pedir matrimonio.': 'Con el anillo dentro de un Kinder Sorpresa caducado.',
    'Lo que me hizo bajar del autobús en marcha.': 'Un señor recitando mi perfil de Tinder.',
}

# Final: tres remates por persona. Con número impar de jugadores, una pareja juega contra la casa.
FINALES = [
    ('sexo', 'Tres cosas que nunca deberías decir en la cama.', ['¿Ya?', 'Te pareces a mi madre.', 'Espera, que grabo un audio.']),
    ('sexo', 'Tres nombres para un sex shop de pueblo.', ['La Cabra Alegre', 'Ferretería Placer', 'Todo a un Gemido']),
    ('sexo', 'Tres frases de una peli porno ambientada en una oficina de Correos.', ['Este paquete viene sin franquear.', '¿Certificado o urgente?', 'Vuelva usted mañana.']),
    ('sexo', 'Tres excusas para no quedar con tu cita de Tinder cuando la ves de lejos.', ['Me ha atropellado un patinete.', 'Mi gato ha entrado en coma.', 'Me he hecho monje hace diez minutos.']),
    ('sexo', 'Tres reseñas en Google de un motel de carretera.', ['Las paredes oyen. Y opinan.', 'El desayuno, lo más decente.', 'Volveré, pero con otra.']),
    ('sexo', 'Tres frases que solo se dicen en una despedida de soltera.', ['Esa no es la novia, es la madrina.', '¡Que salga el policía otra vez!', 'Lo que pasa en el autobús se queda en el autobús.']),
    ('sexo', 'Tres cosas que encontrarías en la habitación de un swinger jubilado.', ['Dentadura de repuesto', 'Viagra a granel', 'Un pin del Imserso']),
    ('sexo', 'Tres mensajes que no quieres recibir después de una primera cita.', ['Mi marido dice que eres majo.', '¿Te puedo presentar a mi madre mañana?', 'Te he hecho un álbum.']),
    ('alcohol', 'Tres reglas del botellón de la residencia de ancianos.', ['Nadie se duerme antes de las nueve.', 'El que pierde la dentadura, bebe.', 'Prohibido morirse antes del brindis.']),
    ('alcohol', 'Tres cosas que dice tu cuerpo a la mañana siguiente de una boda.', ['Nunca más.', '¿Por qué me duele un pie que no es mío?', 'Busca tus pantalones.']),
    ('alcohol', 'Tres nombres de chupitos de un bar de Magaluf.', ['El Lavado de Estómago', 'Adiós Mamá', 'Mañana No Hay']),
    ('alcohol', 'Tres frases de un borracho en un taxi a las seis de la mañana.', ['Usted me cae bien.', 'Pare, que vomito poesía.', 'Lléveme a mi casa de cuando era pequeño.']),
    ('alcohol', 'Tres cosas que no deberías hacer después de la quinta copa.', ['Llamar a tu ex.', 'Tatuarte su nombre.', 'Comprar un pato por internet.']),
    ('alcohol', 'Tres titulares de la cena de empresa en el periódico del lunes.', ['Contabilidad ya no habla con Marketing.', 'El becario, ascendido a leyenda.', 'Se busca chaqueta de cuero del director.']),
    ('negro', 'Tres servicios de una funeraria low cost.', ['Ataúd de cartón con IKEA de regalo', 'Lloronas en prácticas', 'Entierro con anuncios']),
    ('negro', 'Tres frases que no querrías oír al despertar de una operación.', ['¡Ups!', '¿Alguien ha visto mi reloj?', 'Bueno, por lo menos el riñón izquierdo está bien.']),
    ('negro', 'Tres cosas que harías si fueras invisible un día entero.', ['Leer el WhatsApp del jefe', 'Entrar gratis al cine', 'Robarle el turrón a la suegra']),
    ('negro', 'Tres frases que dirías en tu propio funeral si pudieras hablar.', ['Que alguien apague la música de Pablo Alborán.', 'Tú no llores, que me debías 50 euros.', 'Lo de la caja fuerte era broma.']),
    ('negro', 'Tres últimas palabras famosas de un idiota.', ['Sujétame el cubata.', 'Tranquilo, que sé lo que hago.', 'Esto no muerde.']),
    ('negro', 'Tres cosas que pondrías en tu kit de supervivencia para el apocalipsis zombi.', ['Un cuñado como cebo', 'Papel higiénico de doble capa', 'La tarjeta del Mercadona']),
    ('familia', 'Tres cosas que dice tu madre cuando te ve después de seis meses.', ['Estás más gordo.', 'Estás más delgado.', '¿Y novia, para cuándo?']),
    ('familia', 'Tres temas prohibidos en la cena de Navidad.', ['La herencia del abuelo', 'Lo de la prima en Ibiza', 'Política, fútbol y Bizum pendientes']),
    ('familia', 'Tres excusas para no ir a la comunión del sobrino.', ['Tengo una boda… mía.', 'Me ha mordido una paloma.', 'Estoy en un retiro espiritual en Marina d\'Or.']),
    ('familia', 'Tres cosas que tu suegra hace cuando no estás.', ['Revisarte los cajones', 'Mover tus muebles', 'Enseñar fotos de tu ex']),
    ('familia', 'Tres frases de un cuñado en una barbacoa.', ['Esto con más leña va mejor.', 'Yo eso lo arreglo en dos minutos.', 'Los de ahora no aguantáis nada.']),
    ('trabajo', 'Tres frases que de verdad significan «estás despedido».', ['Queremos que crezcas… fuera de aquí.', 'Te hemos preparado una sorpresa con Recursos Humanos.', 'Llévate la grapadora, que es tuya.']),
    ('trabajo', 'Tres excusas para llegar tarde que nunca fallan.', ['Había un cura atrapado en el ascensor.', 'Mi gato se ha tragado las llaves.', 'He tenido una revelación divina en la M-30.']),
    ('trabajo', 'Tres actividades del teambuilding más incómodo del mundo.', ['Abrazos de dos minutos', 'Confesiones a micrófono abierto', 'Paintball contra Dirección']),
    ('trabajo', 'Tres cosas que harías el último día en un trabajo que odias.', ['Cambiar la contraseña del wifi', 'Dejar un pescado en el falso techo', 'Responder a todos con un meme']),
    ('cuerpo', 'Tres cosas que no quieres oír en la consulta del urólogo.', ['¿Seguro que esto es suyo?', 'Relájese, que tengo las manos frías.', 'Voy a llamar a un compañero para que lo vea.']),
    ('cuerpo', 'Tres anuncios de teletienda a las cuatro de la mañana.', ['Faja quemagrasas con wifi', 'Crema para el alma', 'Calzoncillos antirresaca']),
    ('cuerpo', 'Tres efectos secundarios del prospecto más honesto del mundo.', ['Ganas de llamar a tu ex', 'Diarrea emocional', 'Creerse cantante']),
    ('vida', 'Tres normas de un piso de estudiantes.', ['El que vomita, friega.', 'Lo de la nevera es de quien lo encuentra.', 'Las visitas, a partir de las doce.']),
    ('vida', 'Tres cosas que encuentras en el bolso de una abuela.', ['Caramelos de 1994', 'Un rosario y un mechero', 'El DNI del abuelo, que murió en 2003']),
    ('vida', 'Tres respuestas de una vidente de madrugada en la tele.', ['Veo un hombre… o una mujer.', 'Le van a pasar cosas.', 'Llame otra vez, que se ha cortado el más allá.']),
    ('vida', 'Tres frases de un audio de WhatsApp de siete minutos.', ['Bueno, que te cuento.', 'No, espera, que me lío.', 'Total, que nada.']),
    ('vida', 'Tres señales de que tu vecino es un asesino en serie.', ['Compra lejía por palés', 'Saluda demasiado', 'Su perro no ladra nunca']),
    ('vida', 'Tres preguntas que harías a Dios si tuvieras cinco minutos.', ['¿Lo del mosquito era necesario?', '¿Quién se comió mi último Donut?', '¿Me guardas sitio cerca del bar?']),
    ('vida', 'Tres cosas que no quieres encontrar en tu cama de hotel.', ['Un pelo que no es tuyo', 'Una dentadura', 'Al recepcionista']),
    ('vida', 'Tres eslóganes para un motel de carretera con estrella Michelin.', ['Aquí el que paga, cena.', 'Sabores de toda la vida.', 'Pregunte por el menú degustación.']),
]


def q(text):
    return "'" + text.replace("'", "''") + "'"


def main():
    rows = []
    for n, (category, prompt) in enumerate(NORMALES, 1):
        house = CASA.get(prompt)
        rows.append(f"  ({q(f'hdp-{n:03d}')}, {q(prompt)}, {q(category)}, 3, 'free_text', true, "
                    f"{q(house) if house else 'null'}, null)")
    for n, (category, prompt, lines) in enumerate(FINALES, 1):
        assert len(lines) == 3
        rows.append(f"  ({q(f'hdp-final-{n:03d}')}, {q(prompt)}, {q(category)}, 3, 'final_triple', true, "
                    f"{q(' / '.join(lines))}, array[{', '.join(q(x) for x in lines)}]::text[])")
    assert len(set(p for _, p in NORMALES)) == len(NORMALES), 'frases repetidas'
    assert all(p in dict((b, a) for a, b in NORMALES) for p in CASA), 'respuesta de la casa sin pregunta'
    print(f"""-- Respóndelo «para adultos», al estilo HDP: {len(NORMALES)} frases para las rondas normales y {len(FINALES)} para la final
-- (con remates de la casa). Generado con scripts/respondelo_banco_hdp.py. Las preguntas anteriores se despublican.
update public.questions set published = false where slug not like 'hdp-%';
insert into public.questions(slug, prompt, category, intensity, answer_type, published, house_answer, house_lines) values
{(','+chr(10)).join(rows)}
on conflict (slug) do update set prompt = excluded.prompt, category = excluded.category, intensity = excluded.intensity,
  answer_type = excluded.answer_type, published = true, house_answer = excluded.house_answer, house_lines = excluded.house_lines;""")


if __name__ == '__main__':
    main()
