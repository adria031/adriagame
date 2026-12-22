-- Catálogo ampliado y azar sin repetir entre partidas (22 dic 2026).
-- 1) Preguntas nuevas de Adivínalo y Mentiroso. 2) Las preguntas se eligen entre las menos usadas en TODAS las
--    salas (antes solo se miraba la sala actual, y cada tele nueva es una sala nueva). 3) En las preguntas de número
--    solo acierta quien queda dentro del margen (años ±2; el resto ±10 %), no el más cercano aunque esté lejos.
begin;
with nuevas(slug, category, type, difficulty, prompt, options, unit, solution) as (values
  ('cultura_general_x1', 'cultura_general', 'choice4', 1, '¿Cuántos colores tiene el arcoíris según la tradición?', array['Cinco','Seis','Siete','Ocho']::text[], null, '2'::jsonb),
  ('cultura_general_x2', 'cultura_general', 'choice4', 1, '¿Qué día se celebra la Nochevieja?', array['1 de enero','31 de diciembre','6 de enero','24 de diciembre']::text[], null, '1'::jsonb),
  ('cultura_general_x3', 'cultura_general', 'choice4', 1, '¿Qué traen los Reyes Magos según la tradición?', array['Oro, plata y bronce','Turrón, polvorones y vino','Oro, incienso y mirra','Pan, sal y aceite']::text[], null, '2'::jsonb),
  ('cultura_general_x4', 'cultura_general', 'choice4', 1, '¿Cuántas caras tiene un cubo?', array['Cuatro','Seis','Doce','Ocho']::text[], null, '1'::jsonb),
  ('cultura_general_x5', 'cultura_general', 'choice4', 1, '¿Qué animal es el símbolo de la paz?', array['El cisne','El búho','La paloma','El águila']::text[], null, '2'::jsonb),
  ('cultura_general_x6', 'cultura_general', 'choice4', 1, '¿Cuántas horas tiene un día?', array['48','20','12','24']::text[], null, '3'::jsonb),
  ('cultura_general_x7', 'cultura_general', 'choice4', 1, '¿Qué figura del ajedrez solo se mueve en forma de L?', array['La reina','El caballo','La torre','El alfil']::text[], null, '1'::jsonb),
  ('cultura_general_x8', 'cultura_general', 'choice4', 2, '¿Qué pieza del ajedrez puede enrocar junto al rey?', array['El alfil','El caballo','La reina','La torre']::text[], null, '3'::jsonb),
  ('cultura_general_x9', 'cultura_general', 'choice4', 1, '¿Qué color se obtiene al mezclar azul y amarillo?', array['Verde','Morado','Naranja','Marrón']::text[], null, '0'::jsonb),
  ('cultura_general_x10', 'cultura_general', 'choice4', 1, '¿Qué color se obtiene al mezclar rojo y amarillo?', array['Verde','Naranja','Morado','Rosa']::text[], null, '1'::jsonb),
  ('cultura_general_x11', 'cultura_general', 'choice4', 2, '¿Cómo se llama el miedo a las arañas?', array['Claustrofobia','Agorafobia','Acrofobia','Aracnofobia']::text[], null, '3'::jsonb),
  ('cultura_general_x12', 'cultura_general', 'choice4', 2, '¿Cómo se llama el miedo a las alturas?', array['Hidrofobia','Aracnofobia','Xenofobia','Acrofobia']::text[], null, '3'::jsonb),
  ('cultura_general_x13', 'cultura_general', 'choice4', 2, '¿Qué se celebra el 14 de febrero?', array['San Juan','Carnaval','Halloween','San Valentín']::text[], null, '3'::jsonb),
  ('cultura_general_x14', 'cultura_general', 'choice4', 2, '¿Qué aniversario de boda son las bodas de oro?', array['75 años','25 años','10 años','50 años']::text[], null, '3'::jsonb),
  ('cultura_general_x15', 'cultura_general', 'choice4', 2, '¿Qué aniversario de boda son las bodas de plata?', array['50 años','25 años','15 años','40 años']::text[], null, '1'::jsonb),
  ('cultura_general_x16', 'cultura_general', 'choice4', 2, '¿Qué número romano representa el 50?', array['D','C','L','X']::text[], null, '2'::jsonb),
  ('cultura_general_x17', 'cultura_general', 'choice4', 2, '¿Qué número romano representa el 100?', array['M','L','D','C']::text[], null, '3'::jsonb),
  ('cultura_general_x18', 'cultura_general', 'choice4', 3, '¿Qué número romano representa el 500?', array['L','C','D','M']::text[], null, '2'::jsonb),
  ('cultura_general_x19', 'cultura_general', 'choice4', 2, '¿Cuántos lados tiene un hexágono?', array['Siete','Cinco','Seis','Ocho']::text[], null, '2'::jsonb),
  ('cultura_general_x20', 'cultura_general', 'choice4', 3, '¿Cuántos lados tiene un decágono?', array['Doce','Ocho','Diez','Nueve']::text[], null, '2'::jsonb),
  ('cultura_general_x21', 'cultura_general', 'choice4', 2, '¿Qué se mide en quilates además del oro?', array['Distancias','Sonido','Temperatura','Diamantes']::text[], null, '3'::jsonb),
  ('cultura_general_x22', 'cultura_general', 'choice4', 3, '¿De qué idioma viene la palabra «tsunami»?', array['Hawaiano','Chino','Japonés','Indonesio']::text[], null, '2'::jsonb),
  ('cultura_general_x23', 'cultura_general', 'choice4', 3, '¿Qué significa «sushi» aproximadamente?', array['Alga seca','Arroz avinagrado','Pescado crudo','Comida rápida']::text[], null, '1'::jsonb),
  ('cultura_general_x24', 'cultura_general', 'choice4', 2, '¿Qué palo NO existe en la baraja española?', array['Bastos','Copas','Oros','Corazones']::text[], null, '3'::jsonb),
  ('cultura_general_x25', 'cultura_general', 'choice4', 3, '¿Cómo se llama el símbolo «&»?', array['Arroba','Almohadilla','Et','Asterisco']::text[], null, '2'::jsonb),
  ('cultura_general_x26', 'cultura_general', 'choice4', 2, '¿Qué fruta se usa para hacer el guacamole?', array['Lima','Kiwi','Mango','Aguacate']::text[], null, '3'::jsonb),
  ('cultura_general_x27', 'cultura_general', 'choice4', 1, '¿De qué animal se obtiene la lana más común?', array['Vaca','Oveja','Cerdo','Cabra']::text[], null, '1'::jsonb),
  ('cultura_general_x28', 'cultura_general', 'choice4', 2, '¿Qué queso es típico de la pizza margarita?', array['Roquefort','Cheddar','Manchego','Mozzarella']::text[], null, '3'::jsonb),
  ('cultura_general_x29', 'cultura_general', 'choice4', 3, '¿Qué especia da el color amarillo al curry?', array['Azafrán','Cúrcuma','Comino','Pimentón']::text[], null, '1'::jsonb),
  ('cine_y_series_x1', 'cine_y_series', 'choice4', 1, '¿Cómo se llama el vaquero de Toy Story?', array['Rex','Jessie','Woody','Buzz']::text[], null, '2'::jsonb),
  ('cine_y_series_x2', 'cine_y_series', 'choice4', 1, '¿Qué animal es Dumbo?', array['Un elefante','Un ciervo','Un oso','Un ratón']::text[], null, '0'::jsonb),
  ('cine_y_series_x3', 'cine_y_series', 'choice4', 1, '¿Qué animal es Simba en El rey león?', array['Un guepardo','Un tigre','Un jaguar','Un león']::text[], null, '3'::jsonb),
  ('cine_y_series_x4', 'cine_y_series', 'choice4', 1, '¿Cómo se llama el ratón más famoso de Disney?', array['Mickey','Stuart','Jerry','Speedy']::text[], null, '0'::jsonb),
  ('cine_y_series_x5', 'cine_y_series', 'choice4', 1, '¿Qué come Popeye para hacerse fuerte?', array['Lentejas','Zanahorias','Espinacas','Brócoli']::text[], null, '2'::jsonb),
  ('cine_y_series_x6', 'cine_y_series', 'choice4', 1, '¿De qué color es el sable láser de Darth Vader?', array['Azul','Rojo','Morado','Verde']::text[], null, '1'::jsonb),
  ('cine_y_series_x7', 'cine_y_series', 'choice4', 1, '¿Qué personaje dice «Hasta el infinito y más allá»?', array['Buzz Lightyear','Wall-E','Woody','Mike Wazowski']::text[], null, '0'::jsonb),
  ('cine_y_series_x8', 'cine_y_series', 'choice4', 2, '¿Cómo se llama la princesa de Frozen con poderes de hielo?', array['Rapunzel','Anna','Elsa','Moana']::text[], null, '2'::jsonb),
  ('cine_y_series_x9', 'cine_y_series', 'choice4', 2, '¿Qué pez acompaña a Nemo en su búsqueda?', array['Bruce','Dory','Gill','Marlin']::text[], null, '1'::jsonb),
  ('cine_y_series_x10', 'cine_y_series', 'choice4', 2, '¿Cómo se llama el burro amigo de Shrek?', array['Rucio','Burro','Platero','Asno']::text[], null, '3'::jsonb),
  ('cine_y_series_x11', 'cine_y_series', 'choice4', 2, '¿Qué animal es Bambi?', array['Una ardilla','Un zorro','Un conejo','Un ciervo']::text[], null, '3'::jsonb),
  ('cine_y_series_x12', 'cine_y_series', 'choice4', 2, '¿Cómo se llama el hada de Peter Pan?', array['Flora','Primavera','Fauna','Campanilla']::text[], null, '3'::jsonb),
  ('cine_y_series_x13', 'cine_y_series', 'choice4', 2, '¿En qué ciudad vive Spider-Man?', array['Nueva York','Gotham','Los Ángeles','Chicago']::text[], null, '0'::jsonb),
  ('cine_y_series_x14', 'cine_y_series', 'choice4', 2, '¿En qué ciudad vive Batman?', array['Smallville','Nueva York','Gotham','Metrópolis']::text[], null, '2'::jsonb),
  ('cine_y_series_x15', 'cine_y_series', 'choice4', 2, '¿Qué martillo usa Thor?', array['Excalibur','Mjolnir','Andúril','Gungnir']::text[], null, '1'::jsonb),
  ('cine_y_series_x16', 'cine_y_series', 'choice4', 2, '¿Cómo se llama el robot protagonista de una película de Pixar de 2008?', array['Wall-E','Eva','Baymax','R2-D2']::text[], null, '0'::jsonb),
  ('cine_y_series_x17', 'cine_y_series', 'choice4', 2, '¿Qué familia vive en Springfield?', array['Los Griffin','Los Simpson','Los Picapiedra','Los Increíbles']::text[], null, '1'::jsonb),
  ('cine_y_series_x18', 'cine_y_series', 'choice4', 2, '¿Cómo se llama el hijo de Homer Simpson?', array['Bart','Lisa','Ned','Milhouse']::text[], null, '0'::jsonb),
  ('cine_y_series_x19', 'cine_y_series', 'choice4', 2, '¿Qué personaje de Disney tiene un pez llamado Flounder como amigo?', array['Bella','Moana','Jasmine','Ariel']::text[], null, '3'::jsonb),
  ('cine_y_series_x20', 'cine_y_series', 'choice4', 2, '¿Qué escuela de magia aparece en Harry Potter?', array['Beauxbatons','Durmstrang','Hogwarts','Narnia']::text[], null, '2'::jsonb),
  ('cine_y_series_x21', 'cine_y_series', 'choice4', 3, '¿Qué casa de Hogwarts tiene una serpiente como símbolo?', array['Gryffindor','Slytherin','Hufflepuff','Ravenclaw']::text[], null, '1'::jsonb),
  ('cine_y_series_x22', 'cine_y_series', 'choice4', 3, '¿Cómo se llama la lechuza de Harry Potter?', array['Errol','Fawkes','Buckbeak','Hedwig']::text[], null, '3'::jsonb),
  ('cine_y_series_x23', 'cine_y_series', 'choice4', 3, '¿Qué director dirigió Tiburón y E.T.?', array['Tim Burton','Steven Spielberg','George Lucas','James Cameron']::text[], null, '1'::jsonb),
  ('cine_y_series_x24', 'cine_y_series', 'choice4', 3, '¿Qué película ganó el Óscar a mejor película en 1998?', array['Gladiator','Forrest Gump','Braveheart','Titanic']::text[], null, '3'::jsonb),
  ('cine_y_series_x25', 'cine_y_series', 'choice4', 3, '¿Qué actor interpreta a Jack en Titanic?', array['Matt Damon','Brad Pitt','Tom Cruise','Leonardo DiCaprio']::text[], null, '3'::jsonb),
  ('cine_y_series_x26', 'cine_y_series', 'choice4', 3, '¿Cómo se llama el villano de El rey león?', array['Scar','Jafar','Hades','Úrsula']::text[], null, '0'::jsonb),
  ('cine_y_series_x27', 'cine_y_series', 'choice4', 3, '¿Qué serie española trata de un atraco a la Fábrica de Moneda?', array['Élite','Vis a vis','Física o química','La casa de papel']::text[], null, '3'::jsonb),
  ('cine_y_series_x28', 'cine_y_series', 'choice4', 3, '¿En qué serie aparece el Upside Down?', array['Stranger Things','The OA','Dark','Lost']::text[], null, '0'::jsonb),
  ('cine_y_series_x29', 'cine_y_series', 'choice4', 3, '¿Qué serie tiene una partida mortal con «Luz verde, luz roja»?', array['El juego del calamar','Alice in Borderland','Black Mirror','Squid Hunt']::text[], null, '0'::jsonb),
  ('musica_x1', 'musica', 'choice4', 1, '¿Cuántas cuerdas tiene una guitarra española?', array['Doce','Cinco','Cuatro','Seis']::text[], null, '3'::jsonb),
  ('musica_x2', 'musica', 'choice4', 1, '¿Qué instrumento se toca con un arco?', array['La flauta','El tambor','El piano','El violín']::text[], null, '3'::jsonb),
  ('musica_x3', 'musica', 'choice4', 1, '¿Qué instrumento tiene pedales y teclas?', array['El piano','La trompeta','La guitarra','El violín']::text[], null, '0'::jsonb),
  ('musica_x4', 'musica', 'choice4', 2, '¿Qué cantante es conocida como la Reina del Pop?', array['Madonna','Beyoncé','Lady Gaga','Cher']::text[], null, '0'::jsonb),
  ('musica_x5', 'musica', 'choice4', 2, '¿De qué ciudad eran The Beatles?', array['Liverpool','Dublín','Mánchester','Londres']::text[], null, '0'::jsonb),
  ('musica_x6', 'musica', 'choice4', 2, '¿Qué cantante colombiano canta «La camisa negra»?', array['Juanes','J Balvin','Maluma','Carlos Vives']::text[], null, '0'::jsonb),
  ('musica_x7', 'musica', 'choice4', 2, '¿Qué grupo canta «La chica de ayer»?', array['Mecano','Nacha Pop','Héroes del Silencio','Hombres G']::text[], null, '1'::jsonb),
  ('musica_x8', 'musica', 'choice4', 2, '¿Qué grupo canta «Devuélveme a mi chica»?', array['Hombres G','Duncan Dhu','Mecano','Los Secretos']::text[], null, '0'::jsonb),
  ('musica_x9', 'musica', 'choice4', 2, '¿Qué grupo canta «Hijo de la luna»?', array['Mecano','Hombres G','Amaral','La Oreja de Van Gogh']::text[], null, '0'::jsonb),
  ('musica_x10', 'musica', 'choice4', 2, '¿Quién canta «Despacito» junto a Daddy Yankee?', array['Luis Fonsi','Ricky Martin','Enrique Iglesias','Bad Bunny']::text[], null, '0'::jsonb),
  ('musica_x11', 'musica', 'choice4', 2, '¿Qué cantante española canta «Malamente»?', array['Lola Índigo','Bebe','Rosalía','Aitana']::text[], null, '2'::jsonb),
  ('musica_x12', 'musica', 'choice4', 2, '¿Qué cantante canta «Shape of You»?', array['Ed Sheeran','Harry Styles','Justin Bieber','Shawn Mendes']::text[], null, '0'::jsonb),
  ('musica_x13', 'musica', 'choice4', 2, '¿Qué grupo de rock tiene un disco llamado «Back in Black»?', array['AC/DC','Metallica','Queen','Kiss']::text[], null, '0'::jsonb),
  ('musica_x14', 'musica', 'choice4', 3, '¿Qué compositor quedó sordo y siguió componiendo?', array['Beethoven','Mozart','Vivaldi','Bach']::text[], null, '0'::jsonb),
  ('musica_x15', 'musica', 'choice4', 3, '¿Qué compositor escribió «Las cuatro estaciones»?', array['Chopin','Vivaldi','Mozart','Beethoven']::text[], null, '1'::jsonb),
  ('musica_x16', 'musica', 'choice4', 3, '¿Qué cantante es conocido como «el Rey del Pop»?', array['Michael Jackson','Elvis Presley','Freddie Mercury','Prince']::text[], null, '0'::jsonb),
  ('musica_x17', 'musica', 'choice4', 3, '¿De qué país es el grupo U2?', array['Irlanda','Gales','Escocia','Inglaterra']::text[], null, '0'::jsonb),
  ('musica_x18', 'musica', 'choice4', 3, '¿Qué cantante popularizó «All I Want for Christmas Is You»?', array['Whitney Houston','Celine Dion','Mariah Carey','Britney Spears']::text[], null, '2'::jsonb),
  ('musica_x19', 'musica', 'choice4', 3, '¿Qué grupo cantaba «Last Christmas»?', array['Wham!','Duran Duran','Queen','ABBA']::text[], null, '0'::jsonb),
  ('deportes_x1', 'deportes', 'choice4', 1, '¿Cuántos jugadores tiene un equipo de baloncesto en pista?', array['Seis','Once','Siete','Cinco']::text[], null, '3'::jsonb),
  ('deportes_x2', 'deportes', 'choice4', 1, '¿En qué deporte se hace un home run?', array['Béisbol','Rugby','Tenis','Golf']::text[], null, '0'::jsonb),
  ('deportes_x3', 'deportes', 'choice4', 1, '¿Qué deporte practica Rafa Nadal?', array['Bádminton','Pádel','Tenis','Golf']::text[], null, '2'::jsonb),
  ('deportes_x4', 'deportes', 'choice4', 1, '¿Qué deporte practica Fernando Alonso?', array['Ciclismo','Rally','Fórmula 1','MotoGP']::text[], null, '2'::jsonb),
  ('deportes_x5', 'deportes', 'choice4', 2, '¿Cada cuántos años se celebra el Mundial de fútbol?', array['Cuatro','Dos','Cinco','Tres']::text[], null, '0'::jsonb),
  ('deportes_x6', 'deportes', 'choice4', 2, '¿Qué selección ganó el Mundial de fútbol de 2010?', array['Alemania','España','Brasil','Países Bajos']::text[], null, '1'::jsonb),
  ('deportes_x7', 'deportes', 'choice4', 2, '¿Qué selección ganó el Mundial de fútbol de 2022?', array['Francia','Croacia','Argentina','Brasil']::text[], null, '2'::jsonb),
  ('deportes_x8', 'deportes', 'choice4', 2, '¿En qué deporte destaca Pau Gasol?', array['Balonmano','Baloncesto','Waterpolo','Fútbol']::text[], null, '1'::jsonb),
  ('deportes_x9', 'deportes', 'choice4', 2, '¿Cuánto dura un partido de fútbol sin prórroga?', array['100 minutos','90 minutos','60 minutos','80 minutos']::text[], null, '1'::jsonb),
  ('deportes_x10', 'deportes', 'choice4', 2, '¿Cómo se llama el estadio del Real Madrid?', array['San Mamés','Metropolitano','Santiago Bernabéu','Mestalla']::text[], null, '2'::jsonb),
  ('deportes_x11', 'deportes', 'choice4', 2, '¿Cómo se llama el estadio del FC Barcelona?', array['La Cartuja','Anoeta','Mestalla','Spotify Camp Nou']::text[], null, '3'::jsonb),
  ('deportes_x12', 'deportes', 'choice4', 2, '¿En qué deporte se usa un «green»?', array['Golf','Críquet','Polo','Tenis']::text[], null, '0'::jsonb),
  ('deportes_x13', 'deportes', 'choice4', 3, '¿Qué piloto español ganó dos Mundiales de F1?', array['Carlos Sainz','Pedro de la Rosa','Fernando Alonso','Marc Gené']::text[], null, '2'::jsonb),
  ('deportes_x14', 'deportes', 'choice4', 3, '¿Qué ciclista español ganó cinco Tours de Francia seguidos?', array['Alberto Contador','Pedro Delgado','Miguel Induráin','Carlos Sastre']::text[], null, '2'::jsonb),
  ('deportes_x15', 'deportes', 'choice4', 3, '¿En qué ciudad se celebraron los Juegos Olímpicos de 2024?', array['Londres','París','Tokio','Los Ángeles']::text[], null, '1'::jsonb),
  ('deportes_x16', 'deportes', 'choice4', 3, '¿Qué deporte combina natación, ciclismo y carrera?', array['Biatlón','Pentatlón','Triatlón','Decatlón']::text[], null, '2'::jsonb),
  ('deportes_x17', 'deportes', 'choice4', 3, '¿Cuántos puntos vale un ensayo en rugby?', array['Dos','Cinco','Siete','Tres']::text[], null, '1'::jsonb),
  ('deportes_x18', 'deportes', 'choice4', 3, '¿Qué número de bolos hay en una partida de bolos americana?', array['Ocho','Doce','Nueve','Diez']::text[], null, '3'::jsonb),
  ('ciencia_x1', 'ciencia', 'choice4', 1, '¿Qué planeta es conocido como el planeta rojo?', array['Mercurio','Venus','Júpiter','Marte']::text[], null, '3'::jsonb),
  ('ciencia_x2', 'ciencia', 'choice4', 1, '¿Cuál es el planeta más grande del sistema solar?', array['Saturno','Neptuno','La Tierra','Júpiter']::text[], null, '3'::jsonb),
  ('ciencia_x3', 'ciencia', 'choice4', 1, '¿Qué órgano bombea la sangre?', array['El pulmón','El corazón','El hígado','El riñón']::text[], null, '1'::jsonb),
  ('ciencia_x4', 'ciencia', 'choice4', 1, '¿Qué gas respiramos para vivir?', array['Nitrógeno','Dióxido de carbono','Oxígeno','Helio']::text[], null, '2'::jsonb),
  ('ciencia_x5', 'ciencia', 'choice4', 1, '¿A qué temperatura hierve el agua al nivel del mar?', array['80 °C','100 °C','90 °C','120 °C']::text[], null, '1'::jsonb),
  ('ciencia_x6', 'ciencia', 'choice4', 2, '¿Cuál es la fórmula química del agua?', array['NaCl','H2O','O2','CO2']::text[], null, '1'::jsonb),
  ('ciencia_x7', 'ciencia', 'choice4', 2, '¿Qué planeta está más cerca del Sol?', array['Marte','La Tierra','Venus','Mercurio']::text[], null, '3'::jsonb),
  ('ciencia_x8', 'ciencia', 'choice4', 2, '¿Cuál es el hueso más largo del cuerpo humano?', array['El fémur','El radio','La tibia','El húmero']::text[], null, '0'::jsonb),
  ('ciencia_x9', 'ciencia', 'choice4', 2, '¿Cuál es el órgano más grande del cuerpo humano?', array['La piel','El cerebro','El hígado','El intestino']::text[], null, '0'::jsonb),
  ('ciencia_x10', 'ciencia', 'choice4', 2, '¿Cuál es el animal terrestre más rápido?', array['El león','El caballo','El guepardo','El antílope']::text[], null, '2'::jsonb),
  ('ciencia_x11', 'ciencia', 'choice4', 2, '¿Cuál es el animal más grande del planeta?', array['El tiburón ballena','La jirafa','La ballena azul','El elefante']::text[], null, '2'::jsonb),
  ('ciencia_x12', 'ciencia', 'choice4', 2, '¿Qué símbolo químico tiene el oro?', array['Ag','Or','Au','Go']::text[], null, '2'::jsonb),
  ('ciencia_x13', 'ciencia', 'choice4', 2, '¿Qué símbolo químico tiene el hierro?', array['Hi','Ir','F','Fe']::text[], null, '3'::jsonb),
  ('ciencia_x14', 'ciencia', 'choice4', 2, '¿Qué vitamina produce la piel con el sol?', array['Vitamina D','Vitamina A','Vitamina C','Vitamina B12']::text[], null, '0'::jsonb),
  ('ciencia_x15', 'ciencia', 'choice4', 2, '¿Qué científico formuló la teoría de la relatividad?', array['Galileo Galilei','Albert Einstein','Isaac Newton','Nikola Tesla']::text[], null, '1'::jsonb),
  ('ciencia_x16', 'ciencia', 'choice4', 3, '¿Qué científica ganó dos premios Nobel en ciencias distintas?', array['Lise Meitner','Rosalind Franklin','Marie Curie','Ada Lovelace']::text[], null, '2'::jsonb),
  ('ciencia_x17', 'ciencia', 'choice4', 3, '¿Qué parte de la célula contiene el ADN principal?', array['El núcleo','La pared','El citoplasma','La membrana']::text[], null, '0'::jsonb),
  ('ciencia_x18', 'ciencia', 'choice4', 3, '¿Qué tipo de animal es la ballena?', array['Mamífero','Reptil','Anfibio','Pez']::text[], null, '0'::jsonb),
  ('ciencia_x19', 'ciencia', 'choice4', 3, '¿Qué grupo de animales incluye a la rana?', array['Anfibios','Insectos','Reptiles','Peces']::text[], null, '0'::jsonb),
  ('ciencia_x20', 'ciencia', 'choice4', 3, '¿Qué planeta tiene la Gran Mancha Roja?', array['Marte','Neptuno','Júpiter','Saturno']::text[], null, '2'::jsonb),
  ('ciencia_x21', 'ciencia', 'choice4', 3, '¿Qué unidad mide la intensidad de la corriente eléctrica?', array['Vatio','Amperio','Ohmio','Voltio']::text[], null, '1'::jsonb),
  ('ciencia_x22', 'ciencia', 'choice4', 3, '¿Qué gas emiten las plantas en la fotosíntesis?', array['Nitrógeno','Hidrógeno','Metano','Oxígeno']::text[], null, '3'::jsonb),
  ('geografia_x1', 'geografia', 'choice4', 1, '¿Cuál es la capital de Francia?', array['Marsella','Niza','Lyon','París']::text[], null, '3'::jsonb),
  ('geografia_x2', 'geografia', 'choice4', 1, '¿Cuál es la capital de Italia?', array['Venecia','Milán','Nápoles','Roma']::text[], null, '3'::jsonb),
  ('geografia_x3', 'geografia', 'choice4', 1, '¿Cuál es la capital de Portugal?', array['Faro','Lisboa','Oporto','Coímbra']::text[], null, '1'::jsonb),
  ('geografia_x4', 'geografia', 'choice4', 1, '¿En qué continente está Egipto?', array['Oceanía','Asia','Europa','África']::text[], null, '3'::jsonb),
  ('geografia_x5', 'geografia', 'choice4', 2, '¿Cuál es el río más largo de la península ibérica?', array['El Duero','El Ebro','El Tajo','El Guadalquivir']::text[], null, '2'::jsonb),
  ('geografia_x6', 'geografia', 'choice4', 2, '¿Cuál es el océano más grande?', array['Ártico','Índico','Atlántico','Pacífico']::text[], null, '3'::jsonb),
  ('geografia_x7', 'geografia', 'choice4', 2, '¿Cuál es la montaña más alta del mundo?', array['Kilimanjaro','Aconcagua','K2','Everest']::text[], null, '3'::jsonb),
  ('geografia_x8', 'geografia', 'choice4', 2, '¿Cuál es la capital de Alemania?', array['Fráncfort','Múnich','Hamburgo','Berlín']::text[], null, '3'::jsonb),
  ('geografia_x9', 'geografia', 'choice4', 2, '¿Cuál es la capital de Japón?', array['Kioto','Osaka','Seúl','Tokio']::text[], null, '3'::jsonb),
  ('geografia_x10', 'geografia', 'choice4', 2, '¿Cuál es la capital de Canadá?', array['Toronto','Vancouver','Montreal','Ottawa']::text[], null, '3'::jsonb),
  ('geografia_x11', 'geografia', 'choice4', 2, '¿Cuál es el país más grande del mundo?', array['Rusia','Canadá','Estados Unidos','China']::text[], null, '0'::jsonb),
  ('geografia_x12', 'geografia', 'choice4', 2, '¿En qué país están las pirámides de Guiza?', array['México','Egipto','Sudán','Perú']::text[], null, '1'::jsonb),
  ('geografia_x13', 'geografia', 'choice4', 2, '¿En qué país está Machu Picchu?', array['México','Perú','Bolivia','Chile']::text[], null, '1'::jsonb),
  ('geografia_x14', 'geografia', 'choice4', 2, '¿Qué país tiene más habitantes de América del Sur?', array['Argentina','Colombia','Perú','Brasil']::text[], null, '3'::jsonb),
  ('geografia_x15', 'geografia', 'choice4', 3, '¿Cuál es la capital de Australia?', array['Sídney','Perth','Melbourne','Canberra']::text[], null, '3'::jsonb),
  ('geografia_x16', 'geografia', 'choice4', 3, '¿Cuál es la capital de Turquía?', array['Esmirna','Estambul','Antalya','Ankara']::text[], null, '3'::jsonb),
  ('geografia_x17', 'geografia', 'choice4', 3, '¿Cuál es la capital de Suiza?', array['Ginebra','Berna','Zúrich','Basilea']::text[], null, '1'::jsonb),
  ('geografia_x18', 'geografia', 'choice4', 3, '¿Qué río pasa por Londres?', array['Sena','Rin','Danubio','Támesis']::text[], null, '3'::jsonb),
  ('geografia_x19', 'geografia', 'choice4', 3, '¿Qué río pasa por París?', array['Sena','Támesis','Ródano','Loira']::text[], null, '0'::jsonb),
  ('geografia_x20', 'geografia', 'choice4', 3, '¿En qué país está el monte Fuji?', array['Japón','China','Filipinas','Corea del Sur']::text[], null, '0'::jsonb),
  ('geografia_x21', 'geografia', 'choice4', 3, '¿Qué país tiene más pirámides que Egipto?', array['Perú','Marruecos','Sudán','México']::text[], null, '2'::jsonb),
  ('geografia_x22', 'geografia', 'choice4', 3, '¿Qué mar baña Barcelona?', array['Mediterráneo','Cantábrico','Egeo','Adriático']::text[], null, '0'::jsonb),
  ('historia_x1', 'historia', 'choice4', 1, '¿Quién llegó a América en 1492?', array['Cristóbal Colón','Hernán Cortés','Magallanes','Américo Vespucio']::text[], null, '0'::jsonb),
  ('historia_x2', 'historia', 'choice4', 1, '¿En qué país se construyó la Gran Muralla?', array['India','Japón','China','Mongolia']::text[], null, '2'::jsonb),
  ('historia_x3', 'historia', 'choice4', 2, '¿Qué pintor hizo La Gioconda?', array['Botticelli','Rafael','Miguel Ángel','Leonardo da Vinci']::text[], null, '3'::jsonb),
  ('historia_x4', 'historia', 'choice4', 2, '¿Qué pintor español pintó el Guernica?', array['Dalí','Goya','Velázquez','Picasso']::text[], null, '3'::jsonb),
  ('historia_x5', 'historia', 'choice4', 2, '¿Qué pintor pintó Las Meninas?', array['Goya','Velázquez','El Greco','Murillo']::text[], null, '1'::jsonb),
  ('historia_x6', 'historia', 'choice4', 2, '¿Qué barco se hundió en 1912 tras chocar con un iceberg?', array['Britannic','Queen Mary','Lusitania','Titanic']::text[], null, '3'::jsonb),
  ('historia_x7', 'historia', 'choice4', 2, '¿Qué astronauta pisó primero la Luna?', array['Michael Collins','Neil Armstrong','Yuri Gagarin','Buzz Aldrin']::text[], null, '1'::jsonb),
  ('historia_x8', 'historia', 'choice4', 2, '¿Quién fue el primer ser humano en viajar al espacio?', array['John Glenn','Yuri Gagarin','Neil Armstrong','Valentina Tereshkova']::text[], null, '1'::jsonb),
  ('historia_x9', 'historia', 'choice4', 2, '¿Qué civilización construyó Machu Picchu?', array['Olmeca','Azteca','Inca','Maya']::text[], null, '2'::jsonb),
  ('historia_x10', 'historia', 'choice4', 2, '¿Qué expedición dio la primera vuelta al mundo?', array['Cook','Colón','Magallanes-Elcano','Vasco da Gama']::text[], null, '2'::jsonb),
  ('historia_x11', 'historia', 'choice4', 3, '¿En qué año comenzó la Revolución francesa?', array['1812','1848','1789','1776']::text[], null, '2'::jsonb),
  ('historia_x12', 'historia', 'choice4', 3, '¿Qué reina inglesa reinó más de 70 años?', array['Ana','Victoria','Isabel I','Isabel II']::text[], null, '3'::jsonb),
  ('historia_x13', 'historia', 'choice4', 3, '¿Qué imperio tenía su capital en Tenochtitlan?', array['Azteca','Inca','Maya','Olmeca']::text[], null, '0'::jsonb),
  ('historia_x14', 'historia', 'choice4', 3, '¿Quién inventó la bombilla incandescente comercial?', array['Alexander Bell','Thomas Edison','Nikola Tesla','James Watt']::text[], null, '1'::jsonb),
  ('historia_x15', 'historia', 'choice4', 3, '¿Quién inventó el teléfono según la patente de 1876?', array['Marconi','Morse','Thomas Edison','Alexander Graham Bell']::text[], null, '3'::jsonb),
  ('historia_x16', 'historia', 'choice4', 3, '¿Qué general cartaginés luchó contra Roma con elefantes?', array['Escipión','Aníbal','Atila','Viriato']::text[], null, '1'::jsonb),
  ('historia_x17', 'historia', 'choice4', 3, '¿Qué faraón tiene una tumba famosa descubierta en 1922?', array['Ramsés II','Keops','Tutankamón','Akenatón']::text[], null, '2'::jsonb),
  ('espana_x1', 'espana', 'choice4', 1, '¿Cuál es la capital de España?', array['Toledo','Barcelona','Madrid','Sevilla']::text[], null, '2'::jsonb),
  ('espana_x2', 'espana', 'choice4', 1, '¿En qué comunidad está Sevilla?', array['Castilla-La Mancha','Murcia','Andalucía','Extremadura']::text[], null, '2'::jsonb),
  ('espana_x3', 'espana', 'choice4', 1, '¿Qué plato típico valenciano lleva arroz?', array['El cocido','La fabada','El gazpacho','La paella']::text[], null, '3'::jsonb),
  ('espana_x4', 'espana', 'choice4', 1, '¿De qué está hecha la tortilla de patatas?', array['Patata y queso','Arroz y huevo','Harina y agua','Huevo y patata']::text[], null, '3'::jsonb),
  ('espana_x5', 'espana', 'choice4', 2, '¿Qué legumbre lleva la fabada asturiana?', array['Lentejas','Fabes','Garbanzos','Guisantes']::text[], null, '1'::jsonb),
  ('espana_x6', 'espana', 'choice4', 2, '¿En qué ciudad está la Puerta de Alcalá?', array['Toledo','Alcalá de Henares','Madrid','Segovia']::text[], null, '2'::jsonb),
  ('espana_x7', 'espana', 'choice4', 2, '¿En qué ciudad está el acueducto romano más famoso de España?', array['Toledo','Segovia','Mérida','Tarragona']::text[], null, '1'::jsonb),
  ('espana_x8', 'espana', 'choice4', 2, '¿En qué ciudad está el Museo Guggenheim de España?', array['San Sebastián','Madrid','Bilbao','Valencia']::text[], null, '2'::jsonb),
  ('espana_x9', 'espana', 'choice4', 2, '¿De qué islas es capital Palma?', array['Canarias','Baleares','Columbretes','Medas']::text[], null, '1'::jsonb),
  ('espana_x10', 'espana', 'choice4', 2, '¿Cuál es la montaña más alta de España?', array['El Teide','El Mulhacén','El Aneto','El Veleta']::text[], null, '0'::jsonb),
  ('espana_x11', 'espana', 'choice4', 2, '¿En qué ciudad está la Mezquita-Catedral?', array['Córdoba','Sevilla','Toledo','Granada']::text[], null, '0'::jsonb),
  ('espana_x12', 'espana', 'choice4', 2, '¿Qué ciudad tiene la famosa playa de La Concha?', array['San Sebastián','Gijón','Bilbao','Santander']::text[], null, '0'::jsonb),
  ('espana_x13', 'espana', 'choice4', 3, '¿Qué personaje vasco trae regalos en Navidad?', array['Olentzero','Esteru','Apalpador','Tió de Nadal']::text[], null, '0'::jsonb),
  ('espana_x14', 'espana', 'choice4', 3, '¿Qué tronco catalán «caga» regalos en Navidad?', array['Tió de Nadal','Olentzero','Apalpador','Caganer']::text[], null, '0'::jsonb),
  ('espana_x15', 'espana', 'choice4', 3, '¿Qué figura catalana del belén aparece haciendo sus necesidades?', array['El pastorcillo','El tió','La lavandera','El caganer']::text[], null, '3'::jsonb),
  ('espana_x16', 'espana', 'choice4', 3, '¿En qué año se aprobó la Constitución española actual?', array['1982','1986','1978','1975']::text[], null, '2'::jsonb),
  ('espana_x17', 'espana', 'choice4', 3, '¿Qué escritor español escribió La casa de Bernarda Alba?', array['Miguel Hernández','Antonio Machado','Federico García Lorca','Valle-Inclán']::text[], null, '2'::jsonb),
  ('espana_x18', 'espana', 'choice4', 3, '¿Qué río pasa por Sevilla?', array['Segura','Guadalquivir','Tajo','Guadiana']::text[], null, '1'::jsonb),
  ('espana_x19', 'espana', 'choice4', 3, '¿Qué río pasa por Zaragoza?', array['Ebro','Tajo','Júcar','Duero']::text[], null, '0'::jsonb),
  ('espana_x20', 'espana', 'choice4', 3, '¿En qué provincia está Benidorm?', array['Castellón','Valencia','Murcia','Alicante']::text[], null, '3'::jsonb),
  ('espana_x21', 'espana', 'choice4', 3, '¿Qué ciudad española tiene la Ciudad de las Artes y las Ciencias?', array['Zaragoza','Málaga','Barcelona','Valencia']::text[], null, '3'::jsonb),
  ('cultura_general_x30', 'cultura_general', 'truefalse', 1, 'Una semana tiene siete días.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cultura_general_x31', 'cultura_general', 'truefalse', 1, 'Un año bisiesto tiene 365 días.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('cultura_general_x32', 'cultura_general', 'truefalse', 2, 'El 29 de febrero solo existe en los años bisiestos.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cultura_general_x33', 'cultura_general', 'truefalse', 2, 'En el ajedrez, el alfil se mueve en diagonal.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cultura_general_x34', 'cultura_general', 'truefalse', 2, 'Un kilo son mil gramos.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cultura_general_x35', 'cultura_general', 'truefalse', 2, 'Un triángulo puede tener dos ángulos rectos.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('cultura_general_x36', 'cultura_general', 'truefalse', 3, 'La palabra «oso» se lee igual al derecho y al revés.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cultura_general_x37', 'cultura_general', 'truefalse', 3, 'El número cero es un número par.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cine_y_series_x30', 'cine_y_series', 'truefalse', 1, 'Mickey Mouse es un ratón.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cine_y_series_x31', 'cine_y_series', 'truefalse', 1, 'Shrek es un ogro de color azul.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('cine_y_series_x32', 'cine_y_series', 'truefalse', 2, 'En Buscando a Nemo, Nemo es un pez payaso.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cine_y_series_x33', 'cine_y_series', 'truefalse', 2, 'Bob Esponja vive en una piña bajo el mar.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cine_y_series_x34', 'cine_y_series', 'truefalse', 2, 'Woody es un astronauta de juguete.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('cine_y_series_x35', 'cine_y_series', 'truefalse', 2, 'A Pinocho le crece la nariz cuando miente.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cine_y_series_x36', 'cine_y_series', 'truefalse', 3, 'Harry Potter pertenece a la casa Slytherin.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('cine_y_series_x37', 'cine_y_series', 'truefalse', 3, 'La primera película de Star Wars se estrenó en los años 70.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cine_y_series_x38', 'cine_y_series', 'truefalse', 3, 'Titanic ganó el Óscar a mejor película.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('musica_x20', 'musica', 'truefalse', 1, 'Un violín se toca normalmente con un arco.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('musica_x21', 'musica', 'truefalse', 2, 'Shakira es colombiana.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('musica_x22', 'musica', 'truefalse', 2, 'Los Beatles eran de Estados Unidos.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('musica_x23', 'musica', 'truefalse', 2, 'Un piano estándar tiene teclas blancas y negras.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('musica_x24', 'musica', 'truefalse', 3, 'Rosalía es de Cataluña.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('deportes_x19', 'deportes', 'truefalse', 1, 'En el fútbol el portero puede coger el balón con la mano en su área.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('deportes_x20', 'deportes', 'truefalse', 2, 'España ganó el Mundial de fútbol de 2010.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('deportes_x21', 'deportes', 'truefalse', 2, 'Un partido de tenis puede terminar en empate.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('deportes_x22', 'deportes', 'truefalse', 2, 'Los Juegos Olímpicos de verano se celebran cada cuatro años.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('deportes_x23', 'deportes', 'truefalse', 3, 'El voleibol se juega con seis jugadores por equipo en pista.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('deportes_x24', 'deportes', 'truefalse', 3, 'En golf, gana quien hace más golpes.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('ciencia_x23', 'ciencia', 'truefalse', 1, 'El Sol es una estrella.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('ciencia_x24', 'ciencia', 'truefalse', 1, 'La Luna tiene luz propia.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('ciencia_x25', 'ciencia', 'truefalse', 2, 'Las arañas son insectos.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('ciencia_x26', 'ciencia', 'truefalse', 2, 'Los pingüinos son aves.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('ciencia_x27', 'ciencia', 'truefalse', 2, 'El agua se congela a 0 °C al nivel del mar.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('ciencia_x28', 'ciencia', 'truefalse', 2, 'Las ballenas respiran por branquias.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('ciencia_x29', 'ciencia', 'truefalse', 3, 'Venus es el planeta más caliente del sistema solar.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('ciencia_x30', 'ciencia', 'truefalse', 3, 'Los humanos tenemos más de 200 huesos de adultos.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('ciencia_x31', 'ciencia', 'truefalse', 3, 'El diamante está hecho de carbono.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('ciencia_x32', 'ciencia', 'truefalse', 3, 'Los tomates son botánicamente una fruta.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('geografia_x23', 'geografia', 'truefalse', 1, 'París es la capital de Francia.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('geografia_x24', 'geografia', 'truefalse', 2, 'El río Amazonas está en África.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('geografia_x25', 'geografia', 'truefalse', 2, 'Portugal tiene frontera con Francia.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('geografia_x26', 'geografia', 'truefalse', 2, 'Groenlandia es la isla más grande del mundo.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('geografia_x27', 'geografia', 'truefalse', 3, 'Canadá tiene más lagos que cualquier otro país.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('geografia_x28', 'geografia', 'truefalse', 3, 'La capital de Brasil es Río de Janeiro.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('geografia_x29', 'geografia', 'truefalse', 3, 'Rusia ocupa parte de Europa y de Asia.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('historia_x18', 'historia', 'truefalse', 1, 'Cristóbal Colón llegó a América en 1492.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('historia_x19', 'historia', 'truefalse', 2, 'Los romanos construyeron las pirámides de Egipto.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('historia_x20', 'historia', 'truefalse', 2, 'La Segunda Guerra Mundial terminó en 1945.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('historia_x21', 'historia', 'truefalse', 3, 'El Muro de Berlín cayó en 1989.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('historia_x22', 'historia', 'truefalse', 3, 'Napoleón Bonaparte era español.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('historia_x23', 'historia', 'truefalse', 3, 'Los vikingos llevaban cascos con cuernos en batalla.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('espana_x22', 'espana', 'truefalse', 1, 'La paella es un plato típico de Valencia.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('espana_x23', 'espana', 'truefalse', 2, 'Las islas Canarias están en el mar Mediterráneo.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('espana_x24', 'espana', 'truefalse', 2, 'En España se comen doce uvas en Nochevieja.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('espana_x25', 'espana', 'truefalse', 2, 'El Guadalquivir pasa por Sevilla.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('espana_x26', 'espana', 'truefalse', 3, 'Madrid es la ciudad más poblada de España.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('espana_x27', 'espana', 'truefalse', 3, 'El Mulhacén es más alto que el Teide.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('espana_x28', 'espana', 'truefalse', 3, 'Galicia tiene costa en el mar Mediterráneo.', array['Verdadero','Falso']::text[], null, 'false'::jsonb),
  ('espana_x29', 'espana', 'truefalse', 3, 'El turrón de Jijona es blando.', array['Verdadero','Falso']::text[], null, 'true'::jsonb),
  ('cultura_general_x38', 'cultura_general', 'number', 1, '¿Cuántos días tiene un año no bisiesto?', array[]::text[], 'días', '365'::jsonb),
  ('cultura_general_x39', 'cultura_general', 'number', 1, '¿Cuántos minutos tiene una hora?', array[]::text[], 'minutos', '60'::jsonb),
  ('cultura_general_x40', 'cultura_general', 'number', 1, '¿Cuántos meses tiene un año?', array[]::text[], 'meses', '12'::jsonb),
  ('cultura_general_x41', 'cultura_general', 'number', 2, '¿Cuántas horas tiene una semana?', array[]::text[], 'horas', '168'::jsonb),
  ('cultura_general_x42', 'cultura_general', 'number', 2, '¿Cuántas casillas tiene un tablero de ajedrez?', array[]::text[], 'casillas', '64'::jsonb),
  ('cultura_general_x43', 'cultura_general', 'number', 2, '¿Cuántas piezas tiene cada jugador al empezar una partida de ajedrez?', array[]::text[], 'piezas', '16'::jsonb),
  ('cultura_general_x44', 'cultura_general', 'number', 3, '¿Cuántos segundos tiene una hora?', array[]::text[], 'segundos', '3600'::jsonb),
  ('cultura_general_x45', 'cultura_general', 'number', 3, '¿Cuántas fichas tiene un dominó clásico doble seis?', array[]::text[], 'fichas', '28'::jsonb),
  ('cine_y_series_x39', 'cine_y_series', 'number', 1, '¿Cuántos dálmatas aparecen en el título del clásico de Disney?', array[]::text[], 'dálmatas', '101'::jsonb),
  ('cine_y_series_x40', 'cine_y_series', 'number', 2, '¿En qué año se estrenó la película Titanic?', array[]::text[], 'año', '1997'::jsonb),
  ('cine_y_series_x41', 'cine_y_series', 'number', 2, '¿Cuántas películas forman la saga principal de Harry Potter?', array[]::text[], 'películas', '8'::jsonb),
  ('cine_y_series_x42', 'cine_y_series', 'number', 3, '¿En qué año se estrenó la primera película de Star Wars?', array[]::text[], 'año', '1977'::jsonb),
  ('cine_y_series_x43', 'cine_y_series', 'number', 3, '¿En qué año se estrenó El rey león original de Disney?', array[]::text[], 'año', '1994'::jsonb),
  ('musica_x25', 'musica', 'number', 2, '¿Cuántos miembros tenían The Beatles?', array[]::text[], 'miembros', '4'::jsonb),
  ('musica_x26', 'musica', 'number', 3, '¿En qué año ganó ABBA Eurovisión con Waterloo?', array[]::text[], 'año', '1974'::jsonb),
  ('musica_x27', 'musica', 'number', 3, '¿En qué año ganó España Eurovisión con La, la, la?', array[]::text[], 'año', '1968'::jsonb),
  ('deportes_x25', 'deportes', 'number', 1, '¿Cuántos jugadores hay en pista en un equipo de voleibol?', array[]::text[], 'jugadores', '6'::jsonb),
  ('deportes_x26', 'deportes', 'number', 2, '¿Cuántos hoyos tiene un recorrido de golf completo?', array[]::text[], 'hoyos', '18'::jsonb),
  ('deportes_x27', 'deportes', 'number', 2, '¿En qué año ganó España su primer Mundial de fútbol?', array[]::text[], 'año', '2010'::jsonb),
  ('deportes_x28', 'deportes', 'number', 3, '¿Cuántos Tours de Francia ganó Miguel Induráin?', array[]::text[], 'Tours', '5'::jsonb),
  ('deportes_x29', 'deportes', 'number', 3, '¿Cuántos metros mide una piscina olímpica?', array[]::text[], 'metros', '50'::jsonb),
  ('ciencia_x33', 'ciencia', 'number', 1, '¿Cuántos planetas tiene el sistema solar?', array[]::text[], 'planetas', '8'::jsonb),
  ('ciencia_x34', 'ciencia', 'number', 1, '¿Cuántas patas tiene una araña?', array[]::text[], 'patas', '8'::jsonb),
  ('ciencia_x35', 'ciencia', 'number', 2, '¿Cuántas patas tiene un insecto?', array[]::text[], 'patas', '6'::jsonb),
  ('ciencia_x36', 'ciencia', 'number', 2, '¿A cuántos grados hierve el agua al nivel del mar?', array[]::text[], 'grados', '100'::jsonb),
  ('ciencia_x37', 'ciencia', 'number', 3, '¿Cuántos cromosomas tiene normalmente una célula humana?', array[]::text[], 'cromosomas', '46'::jsonb),
  ('ciencia_x38', 'ciencia', 'number', 3, '¿Cuántos corazones tiene un pulpo?', array[]::text[], 'corazones', '3'::jsonb),
  ('geografia_x30', 'geografia', 'number', 2, '¿Cuántos metros mide aproximadamente el Everest?', array[]::text[], 'metros', '8849'::jsonb),
  ('geografia_x31', 'geografia', 'number', 3, '¿Cuántos países forman la Unión Europea en 2026?', array[]::text[], 'países', '27'::jsonb),
  ('geografia_x32', 'geografia', 'number', 3, '¿Cuántos metros mide aproximadamente el Teide?', array[]::text[], 'metros', '3715'::jsonb),
  ('historia_x24', 'historia', 'number', 2, '¿En qué año llegó Colón a América?', array[]::text[], 'año', '1492'::jsonb),
  ('historia_x25', 'historia', 'number', 2, '¿En qué año terminó la Segunda Guerra Mundial?', array[]::text[], 'año', '1945'::jsonb),
  ('historia_x26', 'historia', 'number', 3, '¿En qué año se hundió el Titanic?', array[]::text[], 'año', '1912'::jsonb),
  ('historia_x27', 'historia', 'number', 3, '¿En qué año comenzó la Revolución francesa?', array[]::text[], 'año', '1789'::jsonb),
  ('espana_x30', 'espana', 'number', 1, '¿Cuántas uvas se comen en Nochevieja?', array[]::text[], 'uvas', '12'::jsonb),
  ('espana_x31', 'espana', 'number', 2, '¿Cuántas provincias tiene España?', array[]::text[], 'provincias', '50'::jsonb),
  ('espana_x32', 'espana', 'number', 2, '¿En qué año se aprobó la Constitución española?', array[]::text[], 'año', '1978'::jsonb),
  ('espana_x33', 'espana', 'number', 3, '¿En qué año entró España en la Comunidad Económica Europea?', array[]::text[], 'año', '1986'::jsonb),
  ('cultura_general_x46', 'cultura_general', 'order', 1, 'Ordena de menor a mayor.', array['Tonelada','Gramo','Quintal','Kilo']::text[], null, '[1, 3, 2, 0]'::jsonb),
  ('cultura_general_x47', 'cultura_general', 'order', 2, 'Ordena estos días de la semana del primero al último.', array['Viernes','Lunes','Domingo','Miércoles']::text[], null, '[1, 3, 0, 2]'::jsonb),
  ('cultura_general_x48', 'cultura_general', 'order', 2, 'Ordena estos meses según el calendario.', array['Febrero','Mayo','Noviembre','Agosto']::text[], null, '[0, 1, 3, 2]'::jsonb),
  ('cultura_general_x49', 'cultura_general', 'order', 3, 'Ordena de menos a más lados.', array['Triángulo','Hexágono','Octógono','Pentágono']::text[], null, '[0, 3, 1, 2]'::jsonb),
  ('cine_y_series_x44', 'cine_y_series', 'order', 2, 'Ordena estas películas de Pixar por estreno.', array['Up','Buscando a Nemo','Coco','Toy Story']::text[], null, '[3, 1, 0, 2]'::jsonb),
  ('cine_y_series_x45', 'cine_y_series', 'order', 3, 'Ordena estas películas de Disney por estreno.', array['La sirenita','Blancanieves','Frozen','El rey león']::text[], null, '[1, 0, 3, 2]'::jsonb),
  ('musica_x28', 'musica', 'order', 2, 'Ordena de más grave a más agudo.', array['Viola','Violín','Violonchelo','Contrabajo']::text[], null, '[3, 2, 0, 1]'::jsonb),
  ('musica_x29', 'musica', 'order', 3, 'Ordena a estos compositores por nacimiento.', array['Beethoven','Chopin','Mozart','Bach']::text[], null, '[3, 2, 0, 1]'::jsonb),
  ('deportes_x30', 'deportes', 'order', 2, 'Ordena de menor a mayor número de jugadores en el campo por equipo.', array['Baloncesto','Fútbol','Tenis individual','Voleibol']::text[], null, '[2, 0, 3, 1]'::jsonb),
  ('deportes_x31', 'deportes', 'order', 3, 'Ordena estos Mundiales de fútbol del más antiguo al más reciente.', array['Catar 2022','España 1982','Sudáfrica 2010','Francia 1998']::text[], null, '[1, 3, 2, 0]'::jsonb),
  ('ciencia_x39', 'ciencia', 'order', 1, 'Ordena estos animales de menor a mayor tamaño.', array['Elefante','Hormiga','Perro','Ratón']::text[], null, '[1, 3, 2, 0]'::jsonb),
  ('ciencia_x40', 'ciencia', 'order', 2, 'Ordena estos planetas de menor a mayor tamaño.', array['Mercurio','Marte','Júpiter','La Tierra']::text[], null, '[0, 1, 3, 2]'::jsonb),
  ('ciencia_x41', 'ciencia', 'order', 3, 'Ordena de menor a mayor punto de ebullición.', array['Hierro','Nitrógeno','Alcohol etílico','Agua']::text[], null, '[1, 2, 3, 0]'::jsonb),
  ('geografia_x33', 'geografia', 'order', 2, 'Ordena estos continentes de menor a mayor superficie.', array['Oceanía','África','Asia','Europa']::text[], null, '[0, 3, 1, 2]'::jsonb),
  ('geografia_x34', 'geografia', 'order', 2, 'Ordena estas ciudades de oeste a este.', array['Atenas','Lisboa','Roma','Madrid']::text[], null, '[1, 3, 2, 0]'::jsonb),
  ('geografia_x35', 'geografia', 'order', 3, 'Ordena estos ríos de más corto a más largo.', array['Ebro','Nilo','Támesis','Danubio']::text[], null, '[2, 0, 3, 1]'::jsonb),
  ('historia_x28', 'historia', 'order', 2, 'Ordena estos inventos del más antiguo al más reciente.', array['Imprenta','Internet','Teléfono','Televisión']::text[], null, '[0, 2, 3, 1]'::jsonb),
  ('historia_x29', 'historia', 'order', 3, 'Ordena estos acontecimientos del más antiguo al más reciente.', array['Caída de Roma','Revolución francesa','Llegada a América','Llegada a la Luna']::text[], null, '[0, 2, 1, 3]'::jsonb),
  ('espana_x34', 'espana', 'order', 2, 'Ordena estas ciudades de este a oeste.', array['Badajoz','Barcelona','Madrid','Zaragoza']::text[], null, '[1, 3, 2, 0]'::jsonb),
  ('espana_x35', 'espana', 'order', 3, 'Ordena estas montañas españolas de menor a mayor altura.', array['Aneto','Teide','Mulhacén','Moncayo']::text[], null, '[3, 0, 2, 1]'::jsonb)
), ins as (
  insert into public.quiz_questions(slug, category, type, difficulty, prompt, options, unit, published)
  select slug, category, type, difficulty, prompt, options, unit, true from nuevas
  where not exists(select 1 from public.quiz_questions x where x.slug = nuevas.slug or x.prompt = nuevas.prompt)
  returning id, slug)
insert into game_private.quiz_answers(question_id, solution) select ins.id, nuevas.solution from ins join nuevas using (slug);

insert into game_private.lie_questions(prompt, answer, accepted, house_lies) values
  ('Un pulpo tiene ___ brazos.', 'ocho', array['8']::text[], array['seis','diez','doce']::text[]),
  ('Los koalas duermen hasta ___ horas al día.', '20', array['veinte']::text[], array['8','12','15']::text[]),
  ('Las vacas tienen mejores amigas y se ___ si las separan.', 'estresan', array['agobian','ponen nerviosas']::text[], array['enfadan','duermen','ponen a cantar']::text[]),
  ('Los ornitorrincos no tienen ___.', 'estómago', array['estomago']::text[], array['dientes','orejas','lengua']::text[]),
  ('Los flamencos duermen sobre ___.', 'una pata', array['una sola pata','una pierna']::text[], array['el agua','un árbol','la espalda']::text[]),
  ('Las nutrias marinas tienen un bolsillo bajo el brazo para guardar ___.', 'piedras', array['una piedra','su piedra favorita']::text[], array['peces','conchas','algas']::text[]),
  ('El corazón de una gamba está en su ___.', 'cabeza', array['la cabeza']::text[], array['cola','pata','espalda']::text[]),
  ('Una cucaracha puede vivir varios días sin ___.', 'cabeza', array['la cabeza']::text[], array['patas','aire','corazón']::text[]),
  ('Las jirafas tienen la lengua de color ___.', 'morado', array['azul oscuro','negro','morada','azul']::text[], array['rosa','amarillo','verde']::text[]),
  ('Los camellos guardan en la joroba ___.', 'grasa', array['la grasa']::text[], array['agua','leche','aire']::text[]),
  ('Las abejas tienen ___ ojos.', 'cinco', array['5']::text[], array['dos','cuatro','ocho']::text[]),
  ('Las serpientes huelen con ___.', 'la lengua', array['lengua']::text[], array['la cola','los ojos','la piel']::text[]),
  ('Una hormiga puede levantar unas ___ veces su propio peso.', '50', array['cincuenta']::text[], array['5','500','1000']::text[]),
  ('Las ardillas plantan miles de ___ al año sin querer.', 'árboles', array['arboles']::text[], array['setas','flores','cactus']::text[]),
  ('El ojo de un calamar gigante es tan grande como ___.', 'un balón', array['una pelota','un balón de fútbol','un plato']::text[], array['una canica','una naranja','una nevera']::text[]),
  ('Los tiburones no tienen ___.', 'huesos', array['esqueleto de hueso']::text[], array['dientes','ojos','aletas']::text[]),
  ('Un búho no puede mover ___.', 'los ojos', array['ojos']::text[], array['las alas','el cuello','las patas']::text[]),
  ('Los mosquitos que pican son siempre las ___.', 'hembras', array['hembra']::text[], array['crías','más viejas','reinas']::text[]),
  ('Las langostas pueden vivir más de ___ años.', '100', array['cien']::text[], array['10','30','500']::text[]),
  ('Los dientes de los castores son de color ___.', 'naranja', array['anaranjado','naranjas']::text[], array['azul','verde','negro']::text[]),
  ('Los gatos tienen ___ músculos en cada oreja.', '32', array['treinta y dos']::text[], array['2','10','100']::text[]),
  ('Los delfines se llaman entre ellos por su ___.', 'nombre', array['silbido','propio silbido']::text[], array['color','tamaño','olor']::text[]),
  ('Una medusa no tiene ___.', 'cerebro', array['corazón','cerebro ni corazón']::text[], array['boca','agua','forma']::text[]),
  ('Los osos polares tienen el pelo ___.', 'transparente', array['incoloro','hueco']::text[], array['rosa','azul','gris']::text[]),
  ('Los pandas rojos usan la cola como ___.', 'manta', array['bufanda','abrigo']::text[], array['almohada','escoba','látigo']::text[]),
  ('El sonido más fuerte de un animal lo hace el ___.', 'cachalote', array['el cachalote']::text[], array['león','elefante','gorila']::text[]),
  ('Los cuervos son capaces de usar ___.', 'herramientas', array['palos','herramienta']::text[], array['dinero','el móvil','zapatos']::text[]),
  ('Hawái se acerca cada año unos centímetros a ___.', 'Japón', array['japon']::text[], array['América','Australia','la Luna']::text[]),
  ('La Luna se aleja de la Tierra unos ___ centímetros al año.', '4', array['cuatro','3,8']::text[], array['40','1','100']::text[]),
  ('Un día en Júpiter dura unas ___ horas.', '10', array['diez']::text[], array['24','100','2']::text[]),
  ('La Torre Eiffel se pinta cada ___ años.', 'siete', array['7']::text[], array['dos','veinte','cincuenta']::text[]),
  ('La Torre Eiffel iba a ser ___ tras 20 años.', 'desmontada', array['derribada','desmantelada','demolida']::text[], array['vendida','pintada de rojo','trasladada']::text[]),
  ('Los primeros despertadores solo sonaban a ___.', 'las cuatro', array['las 4','las cuatro de la mañana']::text[], array['las doce','las seis','mediodía']::text[]),
  ('El primer videojuego comercial de éxito fue ___.', 'Pong', array['el Pong']::text[], array['Tetris','Pac-Man','Mario']::text[]),
  ('Tetris se creó en ___.', 'la Unión Soviética', array['Rusia','URSS','la URSS']::text[], array['Japón','Estados Unidos','Alemania']::text[]),
  ('La Nintendo empezó vendiendo ___.', 'cartas', array['naipes','cartas de juego']::text[], array['juguetes','televisores','relojes']::text[]),
  ('El Monopoly se inventó para enseñar los peligros de ___.', 'los monopolios', array['el monopolio','los terratenientes']::text[], array['las apuestas','el banco','la cárcel']::text[]),
  ('LEGO viene del danés «leg godt», que significa ___.', 'juega bien', array['jugar bien']::text[], array['bloque','construir','pieza feliz']::text[]),
  ('El cubo de Rubik se inventó en ___.', 'Hungría', array['hungria']::text[], array['Japón','Rusia','Suiza']::text[]),
  ('Los cuernos de las jirafas se llaman ___.', 'osiconos', array['osicones']::text[], array['cuernitos','astas','antenas']::text[]),
  ('La palabra «almohada» viene del ___.', 'árabe', array['arabe']::text[], array['latín','griego','francés']::text[]),
  ('La palabra «guitarra» viene del ___.', 'griego', array['árabe','kithara']::text[], array['italiano','inglés','japonés']::text[]),
  ('Las zanahorias naranjas se popularizaron en ___.', 'los Países Bajos', array['Holanda','Países Bajos']::text[], array['Francia','Egipto','China']::text[]),
  ('El cacahuete no es un fruto seco: es una ___.', 'legumbre', array['leguminosa']::text[], array['semilla de árbol','raíz','fruta']::text[]),
  ('Las fresas no son bayas, pero los ___ sí.', 'plátanos', array['platanos','aguacates']::text[], array['limones','melones','cocos']::text[]),
  ('Los anacardos crecen colgando de una ___.', 'fruta', array['manzana','manzana de anacardo']::text[], array['flor','rama seca','piña']::text[]),
  ('El pimentón de La Vera se hace en ___.', 'Extremadura', array['Cáceres']::text[], array['Murcia','La Rioja','Galicia']::text[]),
  ('El turrón de Jijona se elabora en la provincia de ___.', 'Alicante', array['alicante']::text[], array['Valencia','Murcia','Toledo']::text[]),
  ('El roscón de Reyes esconde una figurita y un ___.', 'haba', array['una haba','judía']::text[], array['anillo','garbanzo','caramelo']::text[]),
  ('A quien le toca el haba del roscón tiene que ___.', 'pagar el roscón', array['pagarlo','pagar']::text[], array['cantar','fregar','bailar']::text[]),
  ('El primer árbol de Navidad decorado se atribuye a ___.', 'Alemania', array['los alemanes','Letonia','Estonia']::text[], array['Noruega','Estados Unidos','Inglaterra']::text[]),
  ('Los renos de Papá Noel, si tienen cuernos en Navidad, son ___.', 'hembras', array['renas','chicas']::text[], array['machos','crías','abuelos']::text[]),
  ('En Noruega, en Navidad, se esconden ___ para que no las roben las brujas.', 'las escobas', array['escobas']::text[], array['las llaves','los zapatos','las velas']::text[]),
  ('En Cataluña el Tió de Nadal es un ___.', 'tronco', array['tronco de madera','leño']::text[], array['burro','gigante','pastel']::text[]),
  ('La Lotería de Navidad española empezó en el año ___.', '1812', array['mil ochocientos doce']::text[], array['1900','1950','1789']::text[]),
  ('El premio gordo de la Lotería de Navidad lo cantan niños del colegio de ___.', 'San Ildefonso', array['san ildefonso']::text[], array['San Isidro','El Pilar','Santa Cecilia']::text[]),
  ('Las uvas de Nochevieja se popularizaron por un excedente de ___.', 'uva', array['uvas','cosecha de uva']::text[], array['cava','turrón','campanas']::text[]),
  ('El reloj de las campanadas está en la Puerta del ___.', 'Sol', array['sol']::text[], array['Ángel','Carmen','Toledo']::text[]),
  ('La Sirenita de Andersen está en ___.', 'Copenhague', array['Dinamarca']::text[], array['Oslo','Ámsterdam','Estocolmo']::text[]),
  ('Blancanieves se llamaba en alemán ___.', 'Schneewittchen', array['schneewittchen']::text[], array['Weissnacht','Kaltprinzessin','Schneeblume']::text[]),
  ('Mickey Mouse iba a llamarse ___.', 'Mortimer', array['Mortimer Mouse']::text[], array['Michael','Max','Marty']::text[]),
  ('Pato Donald no lleva ___.', 'pantalones', array['pantalón']::text[], array['gorro','camisa','pajarita']::text[]),
  ('El nombre completo de Bob Esponja incluye el apellido ___.', 'Pantalones Cuadrados', array['SquarePants','pantalones cuadrados']::text[], array['Amarillo','Esponjoso','Marino']::text[]),
  ('Los Simpson son amarillos para que ___.', 'llamaran la atención', array['destacaran','se vieran al hacer zapping']::text[], array['fueran baratos','parecieran plátanos','no se mancharan']::text[]),
  ('Homer Simpson trabaja en una central ___.', 'nuclear', array['nuclear de Springfield']::text[], array['eléctrica de carbón','de autobuses','lechera']::text[]),
  ('El sonido de los velocirraptores de Jurassic Park se hizo con ___.', 'tortugas', array['tortugas apareándose']::text[], array['gatos','cerdos','gaviotas']::text[]),
  ('El sable láser suena gracias a un viejo ___.', 'proyector', array['proyector de cine','televisor']::text[], array['avión','secador','microondas']::text[]),
  ('La voz de R2-D2 la hizo en parte el ___.', 'técnico de sonido', array['Ben Burtt','diseñador de sonido']::text[], array['director','actor de C-3PO','perro del director']::text[]),
  ('Chewbacca está inspirado en el ___ de George Lucas.', 'perro', array['perro Indiana','perro de Lucas']::text[], array['gato','peluche','abuelo']::text[]),
  ('Indiana Jones se llama así por el ___ de George Lucas.', 'perro', array['perro de Lucas']::text[], array['padre','pueblo','profesor']::text[]),
  ('Freddie Mercury nació en ___.', 'Zanzíbar', array['Tanzania','Zanzibar']::text[], array['Londres','India','Irán']::text[]),
  ('Antes de ser cantante, Julio Iglesias era ___.', 'portero de fútbol', array['portero','futbolista']::text[], array['taxista','cocinero','marinero']::text[]),
  ('El himno de España no tiene ___.', 'letra', array['letra oficial']::text[], array['música','autor','final']::text[]),
  ('Mozart compuso su primera obra con unos ___ años.', 'cinco', array['5']::text[], array['diez','quince','dos']::text[]),
  ('Beethoven componía aunque estaba ___.', 'sordo', array['sordo del todo']::text[], array['ciego','dormido','enfermo']::text[]),
  ('La Macarena de Los del Río se cantó en la ___ de EE. UU.', 'Convención Demócrata', array['convención demócrata','Casa Blanca']::text[], array['Super Bowl','NASA','boda de Clinton']::text[]),
  ('El balón de fútbol clásico tiene ___ pentágonos negros.', '12', array['doce']::text[], array['6','20','32']::text[]),
  ('En las primeras canastas de baloncesto se usaban ___.', 'cestas de melocotones', array['cestos','cestas']::text[], array['cubos','sombreros','redes de pesca']::text[]),
  ('Las pelotas de golf tienen hoyuelos para ___.', 'volar más lejos', array['ir más lejos','volar mejor']::text[], array['flotar','pesar menos','brillar']::text[]),
  ('El tenis se jugaba al principio con ___.', 'la mano', array['las manos','la palma de la mano']::text[], array['palos','los pies','sartenes']::text[]),
  ('El pádel se inventó en ___.', 'México', array['Mexico','Acapulco']::text[], array['España','Argentina','Italia']::text[]),
  ('Un partido de tenis récord duró unas ___ horas.', '11', array['once','11 horas']::text[], array['5','24','3']::text[]),
  ('En los primeros Juegos Olímpicos modernos, al ganador le daban una medalla de ___.', 'plata', array['plata y una rama de olivo']::text[], array['oro','bronce','chocolate']::text[]),
  ('El Teide es el pico más alto de ___.', 'España', array['todo el territorio español']::text[], array['Europa','África','el Atlántico']::text[]),
  ('Madrid es la capital más ___ de Europa occidental después de Andorra.', 'alta', array['elevada']::text[], array['soleada','fría','antigua']::text[]),
  ('Las islas Cíes están en ___.', 'Galicia', array['Pontevedra','Vigo']::text[], array['Asturias','Baleares','Canarias']::text[]),
  ('La Alhambra significa «la ___».', 'roja', array['Roja']::text[], array['bella','grande','dorada']::text[]),
  ('Don Quijote llamaba a su caballo ___.', 'Rocinante', array['rocinante']::text[], array['Babieca','Rucio','Clavileño']::text[]),
  ('El caballo del Cid se llamaba ___.', 'Babieca', array['babieca']::text[], array['Rocinante','Tizona','Bucéfalo']::text[]),
  ('Las espadas del Cid eran la Colada y la ___.', 'Tizona', array['tizona']::text[], array['Babieca','Toledana','Excalibur']::text[]),
  ('El gazpacho tradicional se hacía sin ___.', 'tomate', array['tomates']::text[], array['pan','agua','ajo']::text[]),
  ('El chupachups se diseñó para que los niños no se mancharan ___.', 'las manos', array['manos']::text[], array['la cara','la ropa','los dientes']::text[]),
  ('El primer mensaje de texto, en 1992, decía ___.', 'Feliz Navidad', array['Merry Christmas']::text[], array['Hola mamá','Te quiero','Llego tarde']::text[]),
  ('La primera webcam vigilaba una ___.', 'cafetera', array['máquina de café','cafetera de Cambridge']::text[], array['pecera','puerta','nevera']::text[]),
  ('El emoji más usado del mundo durante años fue el de ___.', 'llorar de risa', array['risa con lágrimas','carcajada']::text[], array['corazón rojo','pulgar arriba','caca']::text[]),
  ('Los bolígrafos BIC tienen un agujero en el capuchón para ___.', 'no ahogarse', array['que no te ahogues','respirar si te lo tragas']::text[], array['secarse','colgarlos','ahorrar plástico']::text[]),
  ('Las cremalleras al principio se usaban en ___.', 'botas', array['las botas','botas de goma']::text[], array['pantalones','mochilas','tiendas de campaña']::text[]),
  ('El microondas se inventó por un ___ derretido.', 'chocolate', array['chocolatina','caramelo']::text[], array['helado','queso','turrón']::text[]),
  ('Los Post-it nacieron de un ___ que pegaba poco.', 'pegamento', array['adhesivo','pegamento fallido']::text[], array['papel','chicle','celo']::text[])
on conflict (prompt) do nothing;

CREATE OR REPLACE FUNCTION game_private.quiz_build_schedule(p_match_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare m game_private.quiz_matches%rowtype; pos integer; rnd integer; wanted text; chosen uuid; special text;
begin
 select * into strict m from game_private.quiz_matches where id=p_match_id for update;
 if exists(select 1 from game_private.quiz_schedule where match_id=m.id) then raise exception 'SCHEDULE_EXISTS'; end if;
 for pos in 1..18 loop
 rnd := (pos-1)/6+1;
 wanted := case pos when 2 then 'truefalse' when 4 then 'number' when 8 then 'truefalse' when 10 then 'truefalse' when 14 then 'order' when 16 then 'number' else 'choice4' end;
 select q.id,q.type into chosen,special from public.quiz_questions q join game_private.quiz_answers a on a.question_id=q.id
 where q.published and q.difficulty between (case when rnd=1 then 1 else 2 end) and (case when rnd=1 then 2 else 3 end)
 and q.type=wanted
 and not exists(select 1 from game_private.quiz_schedule s where s.match_id=m.id and s.question_id=q.id)
 order by coalesce((select max(old.created_at) from game_private.quiz_schedule s join game_private.quiz_matches old on old.id=s.match_id where s.question_id=q.id and old.id<>m.id), '-infinity'::timestamptz), random() limit 1;
 if chosen is null then raise exception 'INSUFFICIENT_QUESTIONS'; end if;
 insert into game_private.quiz_schedule(match_id,position,question_id) values(m.id,pos,chosen);
 end loop;
end; $function$;

CREATE OR REPLACE FUNCTION game_private.lie_launch(p_room uuid, p_roster uuid[], p_stage uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare new_match uuid; roster integer := cardinality(p_roster); timings jsonb := game_private.lie_default_timings();
  groups integer; rounds constant integer := 2; total integer;
begin
  if roster < 3 or (select count(distinct id) from unnest(p_roster) id) <> roster
    or (select count(*) from public.players where room_id = p_room and id = any(p_roster) and status = 'active') <> roster then
    raise exception 'LIE_INVALID_CONFIGURATION';
  end if;
  groups := game_private.lie_group_count(roster);
  total := groups * rounds;
  timings := game_private.scale_timings(timings, array['write','vote'], game_private.room_time_factor(p_room));
  insert into game_private.lie_matches(room_id, phase, deadline, timings, fiesta_stage, question_count, round_count)
  values (p_room, 'intro', clock_timestamp() + make_interval(secs => (timings->>'intro')::float8), timings, p_stage, total, rounds)
  returning id into new_match;
  insert into game_private.lie_players(match_id, player_id, seat, display_name, character_id, accessory_id)
  select new_match, p.id, r.position - 1, p.display_name, p.character_id, p.accessory_id
  from unnest(p_roster) with ordinality r(id, position) join public.players p using (id);
  insert into game_private.lie_rounds(match_id, number, round, authors, question_id, prompt, answer, accepted, house_lies)
  select new_match, chosen.n::smallint, ((chosen.n - 1) / groups + 1)::smallint,
    -- Cada ronda se baraja de nuevo: los grupos cambian de una ronda a otra.
    (select array_agg(g.id order by g.k) from (
      select x.id, row_number() over (order by md5(x.id::text || new_match::text || ((chosen.n - 1) / groups)::text)) as k
      from unnest(p_roster) x(id)) g where (g.k - 1) % groups = (chosen.n - 1) % groups),
    chosen.id, chosen.prompt, chosen.answer, chosen.accepted, chosen.house_lies
  from (
    select q.*, row_number() over (order by used, r) as n from (
      select q.*, random() as r, coalesce((select max(lm.created_at) from game_private.lie_rounds lr join game_private.lie_matches lm on lm.id = lr.match_id
        where lr.question_id = q.id), '-infinity'::timestamptz) as used
      from game_private.lie_questions q where q.active
    ) q order by used, r limit total
  ) chosen;
  if (select count(*) from game_private.lie_rounds where match_id = new_match) < total then
    raise exception 'LIE_NOT_ENOUGH_QUESTIONS';
  end if;
  update public.rooms set active_mode = 'mentiroso', status = 'playing', updated_at = clock_timestamp() where id = p_room;
  return new_match;
end $function$;

CREATE OR REPLACE FUNCTION game_private.sketch_launch(p_room uuid, p_roster uuid[], p_stage uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare new_match uuid; n integer := cardinality(p_roster); timings jsonb := game_private.sketch_default_timings();
  per_round integer; rounds constant integer := 2;
begin
  if n < 3 or (select count(distinct id) from unnest(p_roster) id) <> n
    or (select count(*) from public.players where room_id = p_room and id = any(p_roster) and status = 'active') <> n then
    raise exception 'SKETCH_INVALID_CONFIGURATION';
  end if;
  per_round := (n + 1) / 2;
  timings := game_private.scale_timings(timings, array['draw','draw_double','vote'], game_private.room_time_factor(p_room));
  insert into game_private.sketch_matches(room_id, phase, deadline, timings, fiesta_stage, duel_count, round_count)
  values (p_room, 'intro', clock_timestamp() + make_interval(secs => (timings->>'intro')::float8), timings, p_stage,
    per_round * rounds, rounds)
  returning id into new_match;
  insert into game_private.sketch_players(match_id, player_id, seat, display_name, character_id, accessory_id)
  select new_match, p.id, r.position - 1, p.display_name, p.character_id, p.accessory_id
  from unnest(p_roster) with ordinality r(id, position) join public.players p using (id);

  with shuffled as (
    select r.round, x.id, row_number() over (partition by r.round order by md5(x.id::text || new_match::text || r.round::text)) as k
    from generate_series(1, rounds) r(round) cross join unnest(p_roster) x(id)
  ), pairs as (
    select a.round, (a.k + 1) / 2 as pair, a.id as player_a,
      coalesce(b.id, (select f.id from shuffled f where f.round = a.round and f.k = 1)) as player_b
    from shuffled a left join shuffled b on b.round = a.round and b.k = a.k + 1
    where a.k % 2 = 1
  ), words as (
    select i.*, row_number() over (order by used, rnd) as w from (
      select i.*, random() as rnd, coalesce((select max(m.created_at) from game_private.sketch_duels d join game_private.sketch_matches m on m.id = d.match_id
        where d.item_id = i.id), '-infinity'::timestamptz) as used
      from game_private.draw_items i where i.active
    ) i
  )
  insert into game_private.sketch_duels(match_id, number, round, item_id, word, category, player_a, player_b)
  select new_match, ((p.round - 1) * per_round + p.pair)::integer, p.round, w.id, w.answer, w.category, p.player_a, p.player_b
  from pairs p join words w on w.w = (p.round - 1) * per_round + p.pair;

  if (select count(*) from game_private.sketch_duels where match_id = new_match) < per_round * rounds then
    raise exception 'SKETCH_NOT_ENOUGH_WORDS';
  end if;
  insert into game_private.sketch_drawings(match_id, number, side, player_id)
  select match_id, number, 'A', player_a from game_private.sketch_duels where match_id = new_match
  union all select match_id, number, 'B', player_b from game_private.sketch_duels where match_id = new_match;
  update public.rooms set active_mode = 'dibujalo', status = 'playing', updated_at = clock_timestamp() where id = p_room;
  return new_match;
end $function$;

CREATE OR REPLACE FUNCTION game_private.contest_schedule(p_game_id uuid, p_now timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  n integer;
  ordinary_needed integer;
  final_needed integer;
  house_ordinary integer;
  house_final integer;
begin
  select count(*) into n from public.game_players where game_id=p_game_id;
  if n=0 then return false; end if;
  ordinary_needed := case when n=1 then 4 else 2*n end;
  final_needed := (n+1)/2;
  house_ordinary := case when n=1 then 4 else 0 end;
  house_final := n%2;
  if (select count(*) from public.questions where published and answer_type='free_text')<ordinary_needed
    or (select count(*) from public.questions where published and answer_type='free_text' and house_answer is not null)<house_ordinary
    or (select count(*) from public.questions where published and answer_type='final_triple')<final_needed
    or (select count(*) from public.questions where published and answer_type='final_triple' and house_answer is not null
      and house_lines is not null)<house_final
  then return false; end if;

  with ring as (
    select r as round_no,
      case when n=1 then i when n%2=1 and i=n then 3 else 1+(i-1)%2 end as turn_no,
      i as pair_no,
      case when n=1 then 1 else 1+(i+r-2)%n end as a,
      case when n=1 then null else 1+(i+r-1)%n end as b
      from generate_series(1,2) r cross join generate_series(1,case when n=1 then 2 else n end) i
    union all
    select 3,1,i,null::integer,null::integer
      from generate_series(0,(n-1)/2) i
  ), final_pairs as (
    -- In the final, successive pairs use a single rotation, with one house
    -- opponent if the number of humans is odd.
    select round_no,turn_no,pair_no,
      case when round_no=3 then 1+(2*pair_no+2)%n else a end as a,
      case when round_no=3 then
        case when 2*pair_no+2<=n then 1+(2*pair_no+3)%n end
      else b end as b
    from ring
  ), numbered as (
    select *,row_number() over(partition by round_no order by turn_no,pair_no) as round_slot,
      row_number() over(partition by round_no=3,b is null order by round_no,turn_no,pair_no) as category_slot
    from final_pairs
  ), reserve as materialized (
    (select q.*,row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot from public.questions q
      where published and answer_type='free_text' and house_answer is not null order by nslot limit house_ordinary)
    union all
    (select q.*,row_number() over(order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot from public.questions q
      where published and answer_type='final_triple' and house_answer is not null and house_lines is not null order by nslot limit house_final)
  ), normal as (
    select q.*,row_number() over(partition by answer_type order by coalesce((select max(g.started_at) from public.duels d join public.games g on g.id=d.game_id where d.question_id=q.id and g.id<>p_game_id), '-infinity'::timestamptz), random()) as nslot
    from public.questions q where published and not exists(select 1 from reserve h where h.id=q.id)
  ), catalog as (
    select id,prompt,house_answer,house_lines,answer_type,nslot,true as house from reserve
    union all select id,prompt,house_answer,house_lines,answer_type,nslot,false from normal
  ), roster as (
    select player_id,row_number() over(order by seat_number) as pos from public.game_players where game_id=p_game_id
  )
  insert into public.duels(game_id,question_id,round_number,answer_turn,duel_order,batch_order,
    player_a_id,player_b_id,prompt_snapshot,house_answer_snapshot,house_lines_snapshot,status,phase_started_at,phase_deadline)
  select p_game_id,q.id,s.round_no,s.turn_no,s.pair_no+1,(s.round_slot-1)/3+1,
    a.player_id,b.player_id,q.prompt,case when q.house then q.house_answer end,
    case when q.house then q.house_lines end,'answering',p_now,p_now+interval '90 seconds' * game_private.room_time_factor((select g.room_id from public.games g where g.id=p_game_id))
  from numbered s join catalog q on q.answer_type=case when s.round_no=3 then 'final_triple' else 'free_text' end and q.house=(s.b is null) and q.nslot=s.category_slot
  join roster a on a.pos=s.a left join roster b on b.pos=s.b;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION game_private.quiz_resolve(p_match_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare m game_private.quiz_matches%rowtype; s game_private.quiz_schedule%rowtype; q public.quiz_questions%rowtype; sol jsonb; duration integer; best numeric;
begin
 select * into m from game_private.quiz_matches where id=p_match_id for update;
 if not found or m.phase <> 'answering' then raise exception 'QUESTION_NOT_OPEN'; end if;
 select * into s from game_private.quiz_schedule where match_id=m.id and position=m.question_number for update;
 if s.revealed_at is not null or s.deadline is null then raise exception 'INVALID_RESOLUTION'; end if;
 if clock_timestamp()<s.deadline and (select count(*) from game_private.quiz_responses where match_id=m.id and position=s.position)<(select count(*) from game_private.quiz_participants where match_id=m.id) then raise exception 'QUESTION_STILL_OPEN'; end if;
 select * into q from public.quiz_questions where id=s.question_id;
 select solution into sol from game_private.quiz_answers where question_id=q.id;
 if sol is null then raise exception 'MISSING_SOLUTION'; end if;
 duration := round(extract(epoch from (s.deadline-s.opened_at))*1000)::integer;
 if q.type='number' then
 select min(abs(response::text::numeric-sol::text::numeric)) into best from game_private.quiz_responses where match_id=m.id and position=s.position;
 end if;
 update game_private.quiz_responses set correct=case when q.type='number' then abs(response::text::numeric-sol::text::numeric)<=case when q.unit='año' then 2 else floor(abs(sol::text::numeric)*0.1) end else response=sol end where match_id=m.id and position=s.position;
 update game_private.quiz_participants p set streak=game_private.quiz_streak(p.streak,coalesce((select r.correct from game_private.quiz_responses r where r.match_id=m.id and r.position=s.position and r.player_id=p.player_id),false)) where p.match_id=m.id;
 with ranked as (
 select r.player_id,r.correct,r.elapsed_ms,r.response,row_number() over(order by r.correct desc,r.received_at,r.player_id)::integer as rank
 from game_private.quiz_responses r where r.match_id=m.id and r.position=s.position
 )
 update game_private.quiz_responses r set awarded_points=game_private.quiz_base_points((s.position-1)/6+1,k.correct,k.elapsed_ms,duration,k.rank)+game_private.quiz_bonus(p.streak,k.correct,q.type='number' and k.response=sol)
 from ranked k join game_private.quiz_participants p on p.match_id=m.id and p.player_id=k.player_id
 where r.match_id=m.id and r.position=s.position and r.player_id=k.player_id;
 update game_private.quiz_participants p set points=p.points+r.awarded_points from game_private.quiz_responses r where p.match_id=m.id and r.match_id=m.id and r.position=s.position and r.player_id=p.player_id;
 update game_private.quiz_schedule set revealed_at=clock_timestamp() where match_id=m.id and position=s.position;
 update game_private.quiz_matches set phase='reveal',phase_started_at=clock_timestamp(),phase_deadline=clock_timestamp()+interval '5 seconds' where id=m.id;
end;
$function$;

commit;
