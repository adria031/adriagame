Te voy a preparar un documento de referencia completo, pensado para que puedas copiarlo a tu otra cuenta y utilizarlo como **documento maestro de desarrollo de Adria Game con Codex**.

No será simplemente una descripción de la idea. Incluirá el funcionamiento del juego, las reglas, las pantallas, la experiencia de los jugadores, el diseño visual, la arquitectura técnica, las funcionalidades y el orden de implementación.

También separaré las decisiones que ya hemos tomado de las cuestiones que todavía están pendientes, para que Codex no se invente comportamientos.

# **Documento maestro de Adria Game**

> Los límites históricos de participantes de este documento quedan sustituidos por la [decisión de aforo libre](CAMBIO_AFORO_LIBRE.md).

Especificación funcional

Versión 1.0 · 6 diciembre 2026

# **ADRIA GAME**

**El juego de fiesta donde las respuestas más absurdas ganan.**

[Heartopia เกม Open World สุดละมุน เตรียมเปิดให้เล่น 7 ม.ค.](https://images.openai.com/static-rsc-4/Xwcv407pzfWEjlFqvpGqC3OEx4VY18KA8DRH4257uEwZyjglyPMXucHiugq66eJaqDHs6wjnzThVYlAFRoH9hmJSRjh64XIrFc70yXb5apW743YOfQTL97ualapyTQxg59dwER_sPQE5sA7C_cyGcCguY3cUvbeq8DQUNgHl8LU?purpose=inline)

[gamemonday.com](https://www.gamemonday.com/heartopia-4/?utm_source=chatgpt.com)

Documento de producto, diseño y desarrollo para utilizar como contexto en Codex.

## **1. Visión general del proyecto**

**Adria Game** es un videojuego web multijugador de fiesta, pensado para jugar con amigos, familiares y grupos de personas.

La experiencia está diseñada para que los participantes utilicen sus propios teléfonos móviles para escribir respuestas y votar, mientras una televisión o pantalla compartida muestra el desarrollo de la partida.

El objetivo no es responder correctamente a preguntas de cultura general. El objetivo es conseguir la respuesta más divertida, original, absurda o atrevida.

La experiencia debe combinar:

- Humor y creatividad.
- Competición entre amigos.
- Votaciones en tiempo real.
- Clasificaciones y puntuaciones.
- Animaciones y efectos visuales.
- Presentadores virtuales.
- Una experiencia compartida entre televisión y móviles.

La inspiración funcional son los juegos de fiesta de preguntas y respuestas creativas, pero Adria Game debe tener una identidad, interfaz, textos, código, personajes y recursos gráficos propios.

### **Características principales**

| Característica                | Definición           |
| ----------------------------- | -------------------- |
| Jugadores                     | Entre 8 y 16         |
| Plataforma                    | Aplicación web       |
| Dispositivos                  | Televisión y móviles |
| Idioma inicial                | Español              |
| Duración estimada             | 20-30 minutos        |
| Rondas                        | 3                    |
| Preguntas por jugador y ronda | 3                    |
| Tiempo de respuesta           | 45 segundos          |
| Votación                      | Desde los móviles    |
| Clasificación                 | Parrilla de carreras |
| Presentadores                 | Bruno y Vega         |

## **2. Identidad visual**

La estética debe ser muy reconocible, alegre y desenfadada.

No queremos una interfaz oscura, tecnológica o llena de neones. Buscamos una experiencia visual clara, colorida, moderna y con personalidad.

[Paperpillar | Dribbble](https://images.openai.com/static-rsc-4/z1Q1ZHp8gSBMumGhb05k_cAjdAoZDg8ndxzXxabouOEqojfWqKpLa8hKNUA522bai_nva1JARvoxRBEbFvLne6PIqzpsfA-a1k1B_Bv5If4taEFu8ElYFvl5j8Dmu8na548uxLbkV3kfNwzpeBW1oP-NDl88tdDx3b2JguguvXs?purpose=inline)

[怪味小孩_LD梁白开-站酷ZCOOL](https://images.openai.com/static-rsc-4/hqHy7DxyeMRYz5hXHhgXVjm4bvIdNlFT22A1G5UzyCUtU7ymbLXIydt-xm1awszt5wgmJ4OhRMigWjQ2zBDGQ_fH-zQ6uJmPaNBx0P4N2IHCAnAXDq6sgK6ajCNejCp_eVTePNSjwE8qBbSi_FdYDOVGBy8TESEYoUHEJ2XwKe0?purpose=inline)

[Alias game app design by Rima  on Dribbble](https://images.openai.com/static-rsc-4/nLP73eEnblz62GOl2dUeS6ij0PV6SL3drNpr3KAFWXc1lVKepLPvfgTVqJW3Hk3sFTekHC1IPX7pFrLRcTJ3OqLzJ1kpC4Xfm6BRjzgE2kI94zcEZuv-432YTXCNUGALuCEA8EsT2db7U5GASrYKcEsVygtANB8qGaQLexAiq44?purpose=inline)

14

### **Paleta de colores**

| Color           | Código    | Uso                       |
| --------------- | --------- | ------------------------- |
| Lavanda         | `#B9A9EA` | Color principal           |
| Lavanda intenso | `#A894E8` | Botones y acciones        |
| Rosa suave      | `#F4A69A` | Elementos secundarios     |
| Melocotón       | `#F8DFC2` | Fondos y tarjetas         |
| Verde menta     | `#A9DFCE` | Estados positivos         |
| Azul cielo      | `#C6DFF2` | Elementos complementarios |
| Crema           | `#FFFCF8` | Fondo principal           |
| Blanco          | `#FFFFFF` | Tarjetas y superficies    |

### **Tipografía y componentes**

- Tipografía redondeada y fácil de leer.
- Botones grandes y reconocibles.
- Tarjetas blancas con sombras suaves.
- Esquinas redondeadas.
- Animaciones fluidas.
- Ilustraciones 3D cartoon.
- Iconografía sencilla y consistente.

La aplicación debe mantener la misma identidad visual en televisión y móviles, adaptando la distribución a cada dispositivo.

## **3. Estructura de la aplicación**

La aplicación tendrá tres zonas principales.

### **3.1. Página de inicio**

Ruta: `/`

Debe incluir:

- Logotipo de Adria Game.
- Presentación del juego.
- Botón «Crear partida».
- Botón «Unirse a una partida».
- Información básica sobre cómo jugar.
- Diseño visual atractivo.
- Acceso a las opciones de configuración.

### **3.2. Pantalla del anfitrión**

Ruta: `/host/:code`

Es la pantalla que se mostrará en la televisión o monitor principal.

Será el centro visual de la partida.

Debe mostrar:

- Código de la sala.
- Código QR.
- Jugadores conectados.
- Avatares y nombres.
- Estado de la partida.
- Preguntas y respuestas.
- Duelos.
- Resultados.
- Clasificación.
- Presentadores.
- Efectos visuales y animaciones.

### **3.3. Pantalla del jugador**

Ruta: `/play/:code`

Cada participante accederá desde su móvil.

Debe permitir:

- Introducir su nombre.
- Seleccionar avatar.
- Entrar en una sala.
- Responder preguntas.
- Votar enfrentamientos.
- Consultar su puntuación.
- Ver su posición en la clasificación.

La interfaz móvil debe ser sencilla, rápida y muy cómoda de utilizar.

## **4. Creación de partidas y sala de espera**

### **4.1. Crear una partida**

El anfitrión pulsa «Crear partida».

El sistema debe:

1. Crear una sala.
2. Generar un código único.
3. Generar una URL de acceso.
4. Generar un código QR.
5. Mostrar la pantalla de espera.
6. Permitir que los jugadores entren.

Cada sala tendrá un identificador y un código de acceso.

### **4.2. Acceso mediante QR**

El anfitrión mostrará el QR en la televisión.

Los jugadores lo escanearán con sus teléfonos.

El proceso será:

1. Escanear el QR.
2. Acceder a la página de entrada.
3. Introducir un nombre.
4. Elegir un avatar.
5. Pulsar «¡Entrar en la fiesta!».
6. Aparecer en la sala de espera.

También se permitirá introducir manualmente el código de sala.

### **4.3. Límite de participantes**

- Mínimo: 8 jugadores.
- Máximo: 16 jugadores.
- Si la sala está completa, no se permitirá entrar.
- El anfitrión podrá expulsar participantes.

### **4.4. Diseño de la sala de espera**

[Assimilate! (A Party Game) on Steam](https://images.openai.com/static-rsc-4/y9ZNZAkw100_mJolDVyV5GNdViFU-Z_GvnFVfgxmmQsAT4tFaVU5Sh6aS5_D_YAuoaEdbam3y81jtrTg6Ny-xZKbfDKknHLkzjE2T4XNqsuCBRcFtOxuqYYtzvE7P6GmEvNY86yNHabS-8nRGaDXdEoqWhf6C95S7AdeHcY1fEI?purpose=inline)

[store.steampowered.com](https://store.steampowered.com/app/1423140/Assimilate_A_Party_Game/?utm_source=chatgpt.com)

La sala debe incluir:

- QR grande.
- Código de sala destacado.
- Jugadores conectados.
- Avatares animados.
- Música de fiesta.
- Chistes aleatorios.
- Botón para empezar.
- Indicador de jugadores conectados.

Cuando entra un nuevo jugador, su avatar aparecerá animado y se lanzará una pequeña animación de confeti.

### **4.5. Música y chistes**

La sala tendrá música de fiesta, alegre y movida.

Controles:

- Activar o desactivar música.
- Regular volumen.
- Reproducir en bucle.

Importante: los navegadores pueden bloquear la reproducción automática de audio. Por eso, el anfitrión deberá activar la música mediante una interacción.

También aparecerán chistes aleatorios cada 15-25 segundos.

El humor combinará:

- Chistes malos.
- Humor absurdo.
- Humor adulto y picante.
- Situaciones cotidianas.
- Bromas inesperadas.

## **5. Avatares de los jugadores**

Los jugadores podrán elegir un avatar antes de entrar.

La colección inicial propuesta será de 30 personajes originales.

Categorías:

1. Animales.
2. Personajes humanos.
3. Personajes absurdos y comida.

[3D Funny 3D Cartoon Characters - Chubby Animated Model - TurboSquid 2380694](https://images.openai.com/static-rsc-4/qSqK75J3gXvZA2YsE3Sc3S0Zmagx8EMTMGFqFe0TUKNDPOzAiR4c0sWban7B2EoZ2IjAYTBNIdM6wj4WsTuEu72jCO6CrbRda8hpGVMgpwQaRPB1sRB1Lsh_7PEQKa764imoHgxqpoXvmoF8UvYTRTXdaqFr_o0bqrWKWir08cQ?purpose=inline)

[Toy Faces Library — Diverse 3D Avatars :: Behance](https://images.openai.com/static-rsc-4/0LAQq-X2JniaSNMqerG8avt4I2msTJgw7jvEy3Du24tQSJpifmfjHnPubDbwOuPgMLtNCj0FvWl6_SOZG6yZ66LBrG6qghczNACM9T_bk-XrnFb2mCcJlxUXPxGLvQgW1chpHG9lb9M8KHGS6UWSIizaahaP6VvqeggK1y10_Ls?purpose=inline)

[3D model Food Character full pack 3D models VR / AR / low-poly | CGTrader](https://images.openai.com/static-rsc-4/qDW3JiNEVuoLBiQksIYWBwtGD5GHV8QRu_N87bgOlEqjrknbScLOiIO5ji-OHFa19qZQ_OOpDFrJVIKUtFfr_G7TIYCR5iBondnMSb5JULpLY25dtBjbFcPMt9GOOQY-BHISxZsCanWFoQ2B7NVSRodEcdEANeRgZIAbQ2PZNqE?purpose=inline)

11

Características:

- Estética 3D cartoon.
- Personajes expresivos.
- Diferentes colores y personalidades.
- Diseño reconocible en tamaños pequeños.
- Consistencia gráfica entre todos los personajes.

El avatar seleccionado permanecerá asociado al jugador durante toda la partida.

## **6. Catálogo de preguntas**

Esta es una de las partes más importantes del juego.

Las preguntas no tienen respuesta correcta.

Su finalidad es provocar respuestas creativas y divertidas.

### **6.1. Formato**

El formato principal será completar frases.

Ejemplos:

- «La peor cosa que puedes encontrar en la habitación de tus suegros es…»
- «La frase que nunca deberías decir durante una noche de pasión es…»
- «Si mi móvil pudiera contar todos mis secretos, lo primero que diría sería…»
- «La peor excusa para llegar tarde al trabajo es…»
- «Si tuviera que explicar mi vida amorosa con un objeto sería…»

### **6.2. Categorías**

Queremos crear un catálogo inicial de 500 preguntas originales.

| Categoría            | Contenido                                              |
| -------------------- | ------------------------------------------------------ |
| Situaciones absurdas | Escenarios imposibles y disparatados                   |
| Vida cotidiana       | Trabajo, familia, pareja, amigos, compras y vacaciones |
| Humor absurdo        | Respuestas surrealistas                                |
| Humor adulto         | Situaciones picantes y atrevidas                       |
| Fama y redes         | Internet, famosos y cultura popular                    |

### **6.3. Características de las preguntas**

Cada pregunta debe tener:

- Identificador único.
- Texto.
- Categoría.
- Nivel de humor.
- Tipo de respuesta.
- Estado de publicación.
- Número de veces utilizada.
- Fecha de creación.

El sistema debe evitar repetir preguntas dentro de una misma partida.

### **6.4. Asignación de preguntas**

Cada pregunta se asignará a dos jugadores.

**Una misma pregunta aparecerá solamente en los móviles de esos dos participantes.**

Los otros jugadores no recibirán esa pregunta.

Esto es fundamental para crear enfrentamientos equilibrados.

## **7. Sistema de rondas**

La partida tendrá tres rondas.

| Parámetro                       | Configuración |
| ------------------------------- | ------------- |
| Número de rondas                | 3             |
| Preguntas por jugador y ronda   | 3             |
| Tiempo por pregunta             | 45 segundos   |
| Participantes                   | 8-16          |
| Total de respuestas por jugador | 9             |

Cada participante tendrá que responder tres preguntas en cada ronda.

Las preguntas se asignarán mediante emparejamientos de dos jugadores.

### **Ejemplo con 16 jugadores**

- 16 jugadores.
- 3 preguntas por jugador.
- 48 respuestas por ronda.
- 24 enfrentamientos por ronda.

Cada enfrentamiento tendrá dos respuestas a una misma pregunta.

### **Organización de los enfrentamientos**

Para evitar que la televisión tenga demasiados elementos simultáneamente, se mostrarán hasta tres duelos a la vez.

Los duelos restantes irán apareciendo por tandas.

Con 16 jugadores habrá 24 enfrentamientos por ronda, distribuidos en 8 tandas de 3 duelos.

El sistema debe garantizar que:

- Cada jugador tenga tres participaciones como autor por ronda.
- Cada enfrentamiento tenga dos respuestas.
- Ambas respuestas procedan de la misma pregunta.
- No se enfrente una respuesta contra otra que corresponda a una pregunta diferente.

## **8. Pantalla de respuestas y votaciones**

Esta pantalla debe ser uno de los momentos más importantes y visualmente atractivos del juego.

La referencia de funcionamiento es una pantalla de concurso en la que aparecen dos respuestas enfrentadas y los participantes votan desde sus dispositivos.

No queremos reproducir exactamente el diseño de otros juegos. Debemos crear nuestra propia presentación.

### **8.1. Pantalla de televisión**

[The Jackbox Party Starter - Test de The Jackbox Party Starter - Trois pour le prix d'un - Jeux vidéo](https://images.openai.com/static-rsc-4/7YrwZ84XjoJcQisvuaMa8BGr7C6G2ZYOBiqoY_pmoM7fiPtqNBnZU2qc8dos0tW9mf7zXWFwROdXgEnJ7NQiWRTP5Ay8QGTKYHDop1UcrANa8ELI3Yc4DEk0G0cttf0E4U9bO_ZCkqNz5AMvEeZmJvsGjTSlKGE9fTfiWet0I7g?purpose=inline)

[jv.jeuxonline.info](https://jv.jeuxonline.info/actualite/61491/test-the-jackbox-party-starter-trois-prix?utm_source=chatgpt.com)

La televisión mostrará:

1. Pregunta en la parte superior.
2. Respuesta A.
3. Respuesta B.
4. Indicador de votación.
5. Temporizador.
6. Mensaje para votar desde el móvil.

Las dos respuestas aparecerán en tarjetas grandes.

Los autores permanecerán anónimos durante la votación.

### **8.2. Pantalla del móvil**

[Couple à distance : 10 jeux pour maintenir la flamme\<!-- --> - \<!-- -->Conseils sexe\<!-- --> | LeBisou](https://images.openai.com/static-rsc-4/ZzVTAJ3fmeCG_Ihz0sTXVUu8R7fV1m_9C8JFOYy-uS303shFdoffSqmHJtrmoPXKpsfXqcy2_nLa2L5IZfb2wesfu8VWnAcX2KAE-Bta4TL9_J42wRtHXA9I2YLxzT3pkX1jTDPG7YIDsuzpW5omYHy-nP9DMivy56tSqjn6yQM?purpose=inline)

[fr.lebisou.com](https://fr.lebisou.com/blog/4-conseils-sexe/1404-couple-a-distance-10-jeux-pour-maintenir-la-flamme?utm_source=chatgpt.com)

El móvil mostrará:

- La pregunta.
- Las dos respuestas.
- Dos botones grandes.
- Indicador de selección.
- Confirmación del voto.

El jugador seleccionará la respuesta que considere más divertida.

Una vez votado, no podrá cambiar su elección.

### **8.3. Reglas de votación**

Reglas fundamentales:

- Los dos autores no pueden votar en su propio duelo.
- Los demás jugadores sí pueden votar.
- Cada jugador puede votar una sola vez por enfrentamiento.
- Los votos son anónimos.
- No se revelan los autores hasta terminar la votación.
- El resultado aparece en televisión.

La modalidad de votación acordada es que puedan votar todos los participantes excepto los dos autores del enfrentamiento correspondiente.

### **8.4. Resultado**

Cuando termina la votación:

1. Se cierra la votación.
2. Se cuentan los votos.
3. Se muestran los porcentajes.
4. Se revela la respuesta ganadora.
5. Se descubren los autores.
6. Se actualizan las puntuaciones.

## **9. Sistema de puntuación**

La puntuación acordada inicialmente será:

| Resultado         | Puntos                     |
| ----------------- | -------------------------- |
| Ganador del duelo | 1.000                      |
| Empate            | 500 por respuesta ganadora |
| Ronda final       | Multiplicador x2           |

El ganador de cada enfrentamiento obtendrá 1.000 puntos.

En caso de empate, cada autor obtendrá 500 puntos.

En la tercera ronda se aplicará un multiplicador x2.

La clasificación se actualizará al finalizar cada ronda.

## **10. Clasificación: parrilla de carreras**

Este será uno de los elementos más distintivos de Adria Game.

La clasificación no se presentará como una tabla convencional.

**Queremos que parezca una auténtica parrilla de salida de un circuito de carreras.**

[Aerial view start and finish line grid start, Start and finish line of track, Asphalt road race track checkered line start and finish.](https://images.openai.com/static-rsc-4/CNd7iO4zdcYe6H5chorRlq2TyDVZ8hrSjuiT5Uaq4JzlR5rTPvkrzxgqPaZjvEkFuD6s0Q6wGCIBmgRlTuZ14LR3Ly18RSdZl9dfZ-GjuhLml7hbJuxtrFw_qTyTR2jUZuAhVaTBNgLGz9cm2--gv0gwX0MEPRtdns3GB5KXI5PBkBi5R4zsgTcWqAqM6j54?purpose=inline)

### **10.1. Diseño**

La pantalla mostrará un circuito visto desde arriba.

Sobre el asfalto estarán dibujadas las casillas de salida.

Cada jugador ocupará una posición.

Cada casilla incluirá:

- Número de posición.
- Avatar.
- Nombre.
- Puntos acumulados.

La parrilla tendrá 16 posiciones, organizadas en filas alternas de dos participantes.

### **10.2. Elementos visuales**

- Línea de salida.
- Línea de meta.
- Casillas blancas de salida.
- Primera posición destacada como Pole Position.
- Bandera a cuadros.
- Elementos gráficos de competición.
- Colores pastel de Adria Game.

La estética debe recordar a una competición de carreras sin copiar logotipos ni elementos protegidos de Fórmula 1.

### **10.3. Animaciones**

Después de cada ronda:

- Los jugadores cambian de posición.
- Se muestran adelantamientos.
- Se indica quién ha subido posiciones.
- Se indica quién ha perdido posiciones.
- Se actualizan los puntos.
- Se destaca la posición del jugador.

La clasificación completa estará disponible tanto en televisión como en móviles.

En el móvil se destacará especialmente la posición del usuario.

### **10.4. Salida de cada ronda**

Antes de empezar cada ronda se realizará una secuencia de salida:

1. Bruno anuncia la siguiente ronda.
2. Aparece la parrilla.
3. Se encienden progresivamente cinco luces rojas.
4. Se apagan las luces.
5. Comienza la ronda.

## **11. Presentadores virtuales: Bruno y Vega**

Adria Game tendrá dos presentadores originales.

[AI Event Host Images - Royalty-Free AI Visuals & Art | IconScout](https://images.openai.com/static-rsc-4/HHQW98cEe1f0zu10DoIbGNchO-gqeySZ5hRjINuMwHmwbs7TEUNJOsE7EGxzXwh8JlVLRrTr7p496VfMvlbMgAILa6LPAiyK7c__TFNhxcP6wAlwdEMSMYUCXbRsr1K1h91njlPBauar2J7fiQTCV--uIZOiMEAMt8D6Bd51ilg?purpose=inline)

**Bruno**

Presentador masculino.

Energético, bromista, espontáneo, teatral y cálido.

[Val :: Behance](https://images.openai.com/static-rsc-4/q-FQ6X9l5AcbLKDcx0ELgvpmwwVZI10Q_s6sQa1g7b7xda9aifMsQGUBN2Q7ScvmrMq14kA5RCp_ckfVUFXAIrTUVHJunx2xhhCSL300kLyyIZV-iwCoCWtbUh8vMLTCnHDijVus8GLFheHBZwQRzNwGuC9NcNfknOSscsRsVkI?purpose=inline)

**Vega**

Presentadora femenina.

Inteligente, irónica, atrevida, segura y con respuestas rápidas.

### **11.1. Personalidad**

Bruno será el presentador más dinámico y entusiasta.

Vega tendrá un carácter más irónico y sarcástico.

Ambos deben interactuar de forma natural.

### **11.2. Apariciones**

No permanecerán constantemente en una esquina de la pantalla.

Aparecerán puntualmente:

- Bienvenida.
- Inicio de partida.
- Inicio de rondas.
- Situaciones inesperadas.
- Resultados de enfrentamientos.
- Cambios de clasificación.
- Ceremonia final.

Entrarán desde un lateral, hablarán y se retirarán.

No deben tapar preguntas, respuestas ni temporizadores.

### **11.3. Sistema técnico propuesto**

La implementación podrá utilizar:

- Biblioteca de poses.
- Expresiones faciales.
- Animaciones.
- Archivos de audio previamente generados.
- Frases seleccionadas según el contexto.
- Sincronización de audio y animaciones.
- Subtítulos opcionales.
- Volumen independiente de presentadores y música.

Las intervenciones no deben bloquear el funcionamiento de la partida.

Las voces serán diferentes:

- Bruno: voz masculina adulta, dinámica, cálida y teatral.
- Vega: voz femenina adulta, expresiva, segura y sarcástica.

## **12. Gestión de partida y controles del anfitrión**

El anfitrión tendrá control sobre el desarrollo del juego.

La modalidad elegida es mixta: el juego avanzará automáticamente cuando termine cada fase, pero el anfitrión podrá intervenir.

### **Controles**

| Acción    | Función                          |
| --------- | -------------------------------- |
| Pausar    | Detener temporalmente la partida |
| Reanudar  | Continuar                        |
| Saltar    | Pasar a la siguiente fase        |
| Expulsar  | Eliminar un jugador              |
| Reiniciar | Volver a empezar                 |
| Terminar  | Finalizar la partida             |

### **Estados de los jugadores**

Cada jugador podrá tener uno de estos estados:

- Conectado.
- Respondiendo.
- Votando.
- Desconectado.

El sistema debe detectar desconexiones y permitir que el anfitrión gestione estas situaciones.

### **Tiempo de respuesta**

Cada pregunta tendrá 45 segundos.

Si un jugador no responde, se ha propuesto utilizar una respuesta automática de un banco de respuestas graciosas.

Esta respuesta deberá identificarse como automática y no recibir puntos. Esta regla queda pendiente de confirmación definitiva.

## **13. Final de partida**

El final debe ser un momento especial, no simplemente una pantalla con números.

La experiencia propuesta será una ceremonia final.

[Pocket Champs](https://images.openai.com/static-rsc-4/yGYER46egKAdJe00nn4ixtJaEurmNkDjGtseJ-t-QMHYsu56G62M29y8ZBvNpsosq9piYJwOR2fn8Z9aNnR6mtvBtspZMOkVKdQwZJVCMp39NaWg1FogXOTeQDeOM9G4HLf1g_VtjD5_F1Gr9KTGGxkk_IlnxxSFOc58VOpIQ6M?purpose=inline)

[hub.pocketchamps.com](https://hub.pocketchamps.com/?utm_source=chatgpt.com)

### **Desarrollo**

1. Finaliza la tercera ronda.
2. Se actualiza la clasificación definitiva.
3. Se reproduce música de suspense.
4. Se inicia una cuenta atrás.
5. Aparece el tercer clasificado.
6. Aparece el segundo clasificado.
7. Se revela el ganador.
8. Se activa la celebración con confeti y música.

### **Podio**

- Tercer clasificado: bronce.
- Segundo clasificado: plata.
- Primer clasificado: oro.

El ganador será coronado como campeón de Adria Game.

### **Premios especiales propuestos**

Además de la clasificación general, queremos entregar premios independientes:

- Respuesta más divertida.
- Respuesta más atrevida.
- Respuesta más absurda.
- Rey o reina de Adria Game.

La forma de elegir estos premios todavía debe definirse.

## **14. Arquitectura técnica**

El proyecto se desarrollará inicialmente en local y se conectarán los servicios externos cuando la aplicación esté preparada.

### **Tecnologías previstas**

| Tecnología        | Función                       |
| ----------------- | ----------------------------- |
| React             | Interfaz de usuario           |
| Vite              | Entorno de desarrollo         |
| CSS propio        | Diseño visual                 |
| React Router      | Navegación                    |
| Lucide React      | Iconografía                   |
| Supabase          | Base de datos y backend       |
| Supabase Realtime | Sincronización en tiempo real |
| Vercel            | Despliegue web                |
| GitHub            | Control de versiones          |

### **Estado actual de la base**

Existe un proyecto inicial de React y Vite con:

- Página de inicio.
- Navegación básica.
- Pantallas iniciales de anfitrión y jugador.
- Configuración inicial de Supabase.
- Archivo de variables de entorno de ejemplo.
- Esquema SQL preliminar.

No obstante, todavía no tenemos una partida multijugador funcional ni la conexión real con Supabase.

La primera tarea de Codex deberá ser inspeccionar los archivos existentes y determinar qué está implementado realmente.

### **14.1. Estructura orientativa**

Una posible organización del proyecto:

```
adria-game/
│
├── public/
│   ├── avatars/
│   ├── presenters/
│   ├── audio/
│   ├── animations/
│   └── images/
│
├── src/
│   ├── components/
│   │   ├── common/
│   │   ├── lobby/
│   │   ├── questions/
│   │   ├── voting/
│   │   ├── leaderboard/
│   │   ├── racing-grid/
│   │   └── presenters/
│   │
│   ├── pages/
│   │   ├── Home.jsx
│   │   ├── Host.jsx
│   │   ├── Player.jsx
│   │   └── Join.jsx
│   │
│   ├── hooks/
│   ├── context/
│   ├── services/
│   ├── data/
│   ├── lib/
│   ├── styles/
│   └── utils/
│
├── supabase/
│   └── schema.sql
│
├── .env.example
└── package.json
```

Esta estructura es orientativa. Codex deberá adaptarla a la estructura que ya exista, evitando duplicidades.

### **14.2. Base de datos prevista**

Las entidades principales serán:

| Tabla       | Contenido                   |
| ----------- | --------------------------- |
| rooms       | Salas y códigos             |
| players     | Jugadores                   |
| avatars     | Avatares disponibles        |
| questions   | Catálogo de preguntas       |
| games       | Partidas                    |
| rounds      | Rondas                      |
| duels       | Enfrentamientos             |
| answers     | Respuestas                  |
| votes       | Votaciones                  |
| scores      | Puntuaciones                |
| game_events | Eventos y cambios de estado |

La estructura definitiva debe diseñarse antes de conectar la base de datos.

### **14.3. Sincronización**

El sistema debe mantener sincronizados:

- Estado de la sala.
- Jugadores.
- Preguntas asignadas.
- Temporizadores.
- Respuestas.
- Votos.
- Resultados.
- Clasificación.
- Estado de la partida.

La televisión y los móviles deben mostrar información coherente en todo momento.

No se debe confiar en el navegador del jugador para decidir puntuaciones, validar votos o controlar el estado definitivo de la partida. Estas operaciones deberán verificarse de forma segura en el backend cuando se implemente Supabase.

## **15. Seguridad y reglas técnicas**

La aplicación deberá contemplar:

- Códigos de sala únicos.
- Validación de jugadores.
- Control de acceso del anfitrión.
- Protección contra votos duplicados.
- Protección contra respuestas duplicadas.
- Validación de tiempos.
- Control de desconexiones.
- Validación de puntuaciones.
- Prevención de manipulación desde el navegador.
- Protección de las respuestas durante la votación.

Los autores de las respuestas no deben revelarse a los votantes hasta que termine el enfrentamiento.

## **16. Experiencia de usuario y diseño responsive**

Adria Game tendrá dos experiencias complementarias.

### **Televisión**

Debe ser visualmente espectacular.

Prioridades:

- Elementos grandes.
- Preguntas legibles desde lejos.
- Respuestas muy visibles.
- Animaciones.
- Presentadores.
- Clasificación.
- Información clara sobre el estado de la partida.

### **Móviles**

Debe ser rápida y funcional.

Prioridades:

- Botones grandes.
- Texto legible.
- Navegación sencilla.
- Responder sin distracciones.
- Votar en un solo toque.
- Consultar la clasificación.
- Destacar el estado personal.

El juego no debe exigir que el usuario navegue por múltiples menús mientras está participando.

# **17. Plan de desarrollo por fases**

Mi recomendación es construir el juego de forma modular. Cada fase deberá probarse antes de continuar.

## **Hoja de ruta**

1. **Fase 1. Auditoría y preparación**

   Analizar el proyecto, limpiar la estructura si es necesario y comprobar que funciona.

   Primera tarea
2. **Fase 2. Diseño de interfaces**

   Inicio, creación de sala, entrada de jugadores y sala de espera.
3. **Fase 3. Sistema de jugadores**

   Avatares, nombres, códigos QR y control de participantes.
4. **Fase 4. Motor de preguntas**

   Catálogo, asignaciones, temporizador y respuestas.
5. **Fase 5. Sistema de duelos**

   Enfrentamientos de dos respuestas, presentación en TV y votación móvil.
6. **Fase 6. Puntuación y clasificación**

   Puntos, resultados, parrilla de carreras y animaciones.
7. **Fase 7. Presentadores**

   Bruno, Vega, voces, animaciones y efectos.
8. **Fase 8. Final de partida**

   Podio, ceremonia, premios y celebración.
9. **Fase 9. Backend y multijugador real**

   Supabase, Realtime, seguridad y persistencia.
10. **Fase 10. Pruebas y publicación**

    Pruebas con 8-16 dispositivos, GitHub y Vercel.

## **18. Decisiones pendientes de cerrar**

Estas cuestiones no deben darse por decididas todavía:

| Tema                                        | Estado              |
| ------------------------------------------- | ------------------- |
| Respuesta automática si alguien no contesta | Propuesta pendiente |
| Qué sucede cuando un jugador se desconecta  | Pendiente           |
| Duración de la votación                     | Pendiente           |
| Elección de premios especiales              | Pendiente           |
| Posibilidad de personalizar música          | Pendiente           |
| Sistema definitivo de gestión de empates    | Pendiente           |
| Configuración de diferentes idiomas         | Pendiente           |

Codex no debe inventar reglas definitivas para estos apartados. Debe mantener una implementación configurable o esperar instrucciones.

# **19. Instrucciones maestras para Codex**

Esta es la parte más importante para trasladar el proyecto a tu otra cuenta.

El documento anterior explica qué queremos construir. Este último bloque explica cómo queremos que Codex trabaje.

# INSTRUCCIONES DE DESARROLLO PARA ADRIA GAME

Actúa como desarrollador senior especializado en React, Vite, aplicaciones web multijugador, diseño de interfaces y arquitectura de videojuegos sociales.

Tu objetivo es desarrollar Adria Game siguiendo el documento maestro de producto que acompaña estas instrucciones.

## REGLAS OBLIGATORIAS

1. Antes de modificar archivos, analiza todo el proyecto existente.
2. No empieces desde cero si ya existen componentes o funcionalidades aprovechables.
3. No elimines funcionalidades sin justificarlo.
4. No conectes Supabase, GitHub o Vercel sin autorización.
5. No implementes funcionalidades simuladas como si fueran multijugador real.
6. Mantén separada la interfaz de televisión y la interfaz móvil.
7. Respeta la identidad visual pastel de Adria Game.
8. Mantén el código modular, limpio y reutilizable.
9. No concentres toda la lógica del juego en un único componente.
10. No inventes reglas para las decisiones pendientes.
11. Comprueba los cambios antes de dar una fase por terminada.
12. Informa de los archivos creados o modificados.

## METODOLOGÍA DE TRABAJO

Trabaja por fases.

Para cada fase:

1. Explica qué vas a construir.
2. Identifica los archivos afectados.
3. Implementa la funcionalidad.
4. Ejecuta las pruebas disponibles.
5. Corrige los errores.
6. Comprueba que no has roto funcionalidades anteriores.
7. Resume el resultado y los aspectos pendientes.

No avances automáticamente a la siguiente fase sin comprobar la anterior.

## PRIORIDADES

El orden de prioridad es:

1. Aplicación visual y navegación.
2. Sala de espera.
3. Jugadores y avatares.
4. Preguntas y respuestas.
5. Duelos y votaciones.
6. Puntuaciones.
7. Parrilla de carreras.
8. Presentadores.
9. Final de partida.
10. Backend real y publicación.

## IMPORTANTE SOBRE EL DISEÑO

No quiero una interfaz genérica de administración.

Adria Game debe parecer un auténtico videojuego de fiesta.

La televisión será el escenario principal y los móviles serán los mandos de los participantes.

La clasificación debe representarse como una parrilla de salida de carreras, con casillas dibujadas sobre un circuito visto desde arriba.

Las preguntas y respuestas deben tener protagonismo visual.

Los presentadores Bruno y Vega deben aparecer en momentos especiales, sin permanecer constantemente en pantalla.

## PRIMER ENCARGO

De momento, NO desarrolles ninguna funcionalidad.

Realiza una auditoría completa del proyecto y entrega:

- Estructura actual.
- Tecnologías utilizadas.
- Componentes existentes.
- Funcionalidades reales.
- Funcionalidades pendientes.
- Errores detectados.
- Arquitectura recomendada.
- Plan de implementación.

Espera mi autorización antes de empezar a modificar archivos.

## **20. Mi recomendación para empezar en la otra cuenta**

Te aconsejo pasarle a Codex dos cosas:

1. **Este documento maestro**, para que entienda qué es Adria Game y cómo debe funcionar.
2. **El proyecto React/Vite existente**, para que trabaje sobre la base real y no cree una aplicación nueva innecesariamente.

No conectaría Supabase todavía. Primero construiría una versión visual muy completa, con datos simulados y todos los flujos principales funcionando en local.

Después implementaríamos el multijugador real.

**El objetivo final:** que puedas abrir Adria Game en una televisión, conectar entre 8 y 16 móviles, crear una partida y jugar las tres rondas completas, con preguntas, duelos, votaciones, puntuaciones, parrilla de carreras y ceremonia final.

Esa será nuestra primera versión funcional de Adria Game. 🏁