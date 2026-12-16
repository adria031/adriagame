"""Banco de Dibújalo: cosas que dibujar, cada una con tres opciones parecidas para despistar.

Uso: python3 scripts/dibujalo_banco.py > supabase/migrations/<fecha>_dibujalo_banco.sql
Formato de cada línea: respuesta | señuelo 1, señuelo 2, señuelo 3
"""
import sys

BANCO = {
    'personas': """
Bombero | Policía, Socorrista, Electricista
Astronauta | Buzo, Piloto, Apicultor
Pirata | Vikingo, Marinero, Mosquetero
Vampiro | Zombi, Brujo, Hombre lobo
Cocinero | Panadero, Camarero, Pastelero
Médico | Enfermero, Dentista, Veterinario
Payaso | Mimo, Malabarista, Arlequín
Rey | Príncipe, Emperador, Faraón
Bruja | Hada, Hechicera, Momia
Caballero | Gladiador, Mosquetero, Samurái
Vaquero | Granjero, Sheriff, Torero
Superhéroe | Ninja, Luchador, Acróbata
Fantasma | Momia, Zombi, Esqueleto
Profesora | Bibliotecaria, Directora, Científica
Científico | Inventor, Químico, Médico
Pintor | Escultor, Fotógrafo, Decorador
Futbolista | Portero, Árbitro, Entrenador
Cantante | Rapero, Guitarrista, DJ
Detective | Espía, Ladrón, Policía
Ladrón | Preso, Espía, Detective
Jardinero | Granjero, Leñador, Florista
Peluquero | Barbero, Maquilladora, Estilista
Cartero | Repartidor, Taxista, Mensajero
Socorrista | Nadador, Surfista, Buzo
Bailarina | Patinadora, Gimnasta, Acróbata
Ninja | Samurái, Karateka, Espía
Momia | Zombi, Fantasma, Faraón
Mago | Brujo, Hechicero, Druida
Sirena | Hada, Princesa, Ninfa
Bebé | Niño, Muñeca, Duende
Fontanero | Mecánico, Electricista, Albañil
Pescador | Marinero, Socorrista, Pirata
""",
    'animales': """
Gato | Tigre, León, Lince
Perro | Lobo, Zorro, Hiena
Elefante | Mamut, Rinoceronte, Hipopótamo
Jirafa | Camello, Cebra, Llama
Pingüino | Pato, Gaviota, Foca
Tiburón | Delfín, Ballena, Orca
Pulpo | Calamar, Medusa, Sepia
Serpiente | Lombriz, Anguila, Lagarto
Tortuga | Caracol, Armadillo, Cangrejo
Conejo | Liebre, Ratón, Canguro
Caballo | Burro, Cebra, Unicornio
Mariposa | Abeja, Libélula, Polilla
Búho | Lechuza, Águila, Loro
Mono | Gorila, Perezoso, Mapache
Oso | Panda, Koala, Gorila
Cocodrilo | Lagarto, Dinosaurio, Iguana
Vaca | Toro, Búfalo, Oveja
Cerdo | Jabalí, Vaca, Hipopótamo
Gallina | Pato, Pavo, Gallo
Araña | Hormiga, Escorpión, Cangrejo
Caracol | Babosa, Tortuga, Gusano
Rana | Sapo, Salamandra, Lagartija
Murciélago | Cuervo, Búho, Polilla
Canguro | Liebre, Ciervo, Suricata
Ciervo | Reno, Alce, Cabra
Erizo | Puercoespín, Topo, Ratón
Ballena | Delfín, Orca, Morsa
Dinosaurio | Dragón, Cocodrilo, Lagarto
Flamenco | Cigüeña, Garza, Avestruz
Abeja | Avispa, Mosca, Mariquita
Perezoso | Koala, Mono, Mapache
Camello | Dromedario, Llama, Jirafa
Loro | Tucán, Gallo, Canario
""",
    'objetos': """
Paraguas | Sombrilla, Seta, Lámpara
Gafas | Prismáticos, Antifaz, Monóculo
Reloj | Brújula, Despertador, Plato
Tijeras | Alicates, Pinzas, Cuchillo
Guitarra | Violín, Ukelele, Contrabajo
Bicicleta | Moto, Patinete, Triciclo
Teléfono móvil | Mando a distancia, Calculadora, Tablet
Llave | Candado, Abrelatas, Tornillo
Silla | Taburete, Sillón, Banco
Vela | Linterna, Bombilla, Antorcha
Cama | Sofá, Hamaca, Ataúd
Martillo | Hacha, Mazo, Destornillador
Lavadora | Microondas, Horno, Nevera
Escoba | Fregona, Rastrillo, Plumero
Cohete | Avión, Faro, Satélite
Barco | Submarino, Canoa, Balsa
Corona | Tiara, Sombrero, Diadema
Mochila | Maleta, Bolso, Cartera
Televisor | Ordenador, Microondas, Pecera
Bombilla | Vela, Lámpara, Linterna
Globo | Cometa, Pelota, Burbuja
Zapato | Bota, Sandalia, Zapatilla
Cámara de fotos | Prismáticos, Radio, Proyector
Espada | Daga, Lanza, Hacha
Tienda de campaña | Iglú, Cabaña, Pirámide
Sombrero | Gorra, Casco, Corona
Escalera | Tobogán, Valla, Puente
Pizarra | Cuadro, Ventana, Televisor
Ancla | Gancho, Tridente, Llave
Lápiz | Bolígrafo, Pincel, Cera
Ventilador | Molinillo, Hélice, Reloj
Cometa | Globo, Paracaídas, Avión de papel
""",
    'comida': """
Pizza | Tarta, Tortilla, Galleta
Hamburguesa | Sándwich, Bocadillo, Perrito caliente
Plátano | Pepino, Maíz, Calabacín
Helado | Cupcake, Yogur, Batido
Huevo frito | Tortilla, Flan, Tostada
Sandía | Melón, Calabaza, Pepino
Piña | Coco, Granada, Alcachofa
Zanahoria | Rábano, Chile, Nabo
Uvas | Cerezas, Aceitunas, Arándanos
Manzana | Pera, Tomate, Melocotón
Fresa | Frambuesa, Cereza, Tomate cherry
Donut | Rosquilla, Bagel, Galleta
Palomitas | Nubes, Arroz, Maíz
Espaguetis | Fideos, Ramen, Macarrones
Perrito caliente | Bocadillo, Hamburguesa, Burrito
Tarta de cumpleaños | Flan, Magdalena, Queso
Queso | Mantequilla, Bizcocho, Turrón
Paella | Risotto, Cocido, Ensalada
Churros | Porras, Patatas fritas, Palitos de pan
Croqueta | Albóndiga, Nugget, Patata
Brócoli | Coliflor, Lechuga, Alcachofa
Pan | Bollo, Tostada, Croissant
Croissant | Ensaimada, Rosquilla, Napolitana
Sushi | Rollito de primavera, Croqueta, Canapé
Taco | Burrito, Fajita, Empanada
Café | Chocolate caliente, Té, Batido
Limón | Lima, Naranja, Pomelo
Gambas | Langosta, Cangrejo, Cigala
Aguacate | Pera, Kiwi, Mango
Piruleta | Chupa-chups, Caramelo, Algodón de azúcar
""",
    'lugares': """
Playa | Desierto, Piscina, Isla
Castillo | Palacio, Fortaleza, Iglesia
Hospital | Farmacia, Colegio, Hotel
Volcán | Montaña, Chimenea, Isla
Iglú | Tienda de campaña, Cueva, Cabaña
Faro | Torre, Cohete, Molino
Cine | Teatro, Circo, Estadio
Circo | Feria, Teatro, Zoo
Granja | Establo, Huerto, Zoo
Aeropuerto | Estación de tren, Puerto, Autopista
Piscina | Playa, Bañera, Lago
Pirámide | Montaña, Templo, Tienda de campaña
Cementerio | Jardín, Parque, Iglesia
Biblioteca | Librería, Colegio, Oficina
Supermercado | Mercado, Tienda, Gasolinera
Discoteca | Concierto, Bar, Karaoke
Isla desierta | Playa, Barco, Oasis
Montaña rusa | Tobogán, Tren, Noria
Noria | Reloj, Rueda, Molino
Gimnasio | Estadio, Polideportivo, Spa
Cárcel | Zoo, Jaula, Comisaría
Zoo | Granja, Selva, Circo
Selva | Bosque, Pantano, Huerto
Cueva | Túnel, Mina, Iglú
Desierto | Playa, Oasis, Sabana
Puente | Escalera, Arco, Muelle
Estación de tren | Aeropuerto, Metro, Parada de autobús
Restaurante | Cocina, Cafetería, Bar
Iglesia | Castillo, Ayuntamiento, Casa
Parque de atracciones | Feria, Circo, Parque
""",
    'acciones': """
Jugar al fútbol | Jugar al baloncesto, Jugar al rugby, Jugar al balonmano
Jugar al tenis | Jugar al pádel, Jugar al bádminton, Jugar al ping-pong
Esquiar | Hacer snowboard, Patinar sobre hielo, Ir en trineo
Hacer surf | Hacer windsurf, Nadar, Ir en skate
Boxear | Hacer kárate, Hacer lucha libre, Hacer judo
Jugar al golf | Jugar al hockey, Jugar al minigolf, Jugar al béisbol
Nadar | Bucear, Hacer surf, Jugar al waterpolo
Montar en bici | Montar en moto, Hacer spinning, Patinar
Saltar en paracaídas | Hacer parapente, Hacer puenting, Volar en ala delta
Escalar | Hacer senderismo, Explorar una cueva, Subir una escalera
Jugar a los bolos | Jugar a la petanca, Jugar al billar, Jugar al curling
Dormir | Soñar, Descansar, Bostezar
Bailar | Saltar, Cantar, Hacer yoga
Estornudar | Toser, Bostezar, Gritar
Llorar | Reír, Sudar, Bostezar
Cocinar | Fregar, Comer, Planchar
Hacer la compra | Ir de tiendas, Hacer la maleta, Pagar la cuenta
Hacerse un selfie | Hacer una foto, Mirarse al espejo, Llamar por teléfono
Roncar | Dormir, Bostezar, Cantar
Pescar | Remar, Bucear, Navegar
Tocar la batería | Tocar el piano, Tocar la guitarra, Hacer malabares
Correr una maratón | Huir de un perro, Hacer footing, Llegar tarde
Saltar a la comba | Hacer hula hoop, Saltar en cama elástica, Bailar
Caerse | Tropezar, Resbalar, Tumbarse
Soplar las velas | Comer tarta, Lanzar una tarta, Hacer una tarta
Planchar | Cocinar, Fregar, Pintar
Leer | Estudiar, Escribir, Dormir
Hacer yoga | Hacer pilates, Meditar, Estirarse
Enamorarse | Casarse, Tener una cita, Abrazarse
Pasear al perro | Correr con el perro, Bañar al perro, Huir de un perro
""",
}


def parse():
    seen = set()
    rows = []
    for category, block in BANCO.items():
        for line in block.strip().splitlines():
            answer, rest = (part.strip() for part in line.split('|'))
            decoys = [d.strip() for d in rest.split(',')]
            assert len(decoys) == 3, line
            key = answer.lower()
            assert key not in seen, 'repetida: ' + answer
            assert key not in {d.lower() for d in decoys}, 'la respuesta está entre los señuelos: ' + answer
            assert len({d.lower() for d in decoys}) == 3, 'señuelos repetidos: ' + answer
            assert all(len(x) <= 40 for x in [answer, *decoys]), line
            seen.add(key)
            rows.append((category, answer, decoys))
    return rows


def sql_text(value):
    return "'" + value.replace("'", "''") + "'"


if __name__ == '__main__':
    rows = parse()
    values = ',\n'.join(
        f"  ({sql_text(c)}, {sql_text(a)}, array[{', '.join(sql_text(d) for d in ds)}])" for c, a, ds in rows)
    sys.stdout.write(f"""-- Banco de Dibújalo ({len(rows)} cosas que dibujar), generado con scripts/dibujalo_banco.py.
-- Cada una lleva tres opciones parecidas que salen junto a la buena en la votación.
create table if not exists game_private.draw_items (
  id bigint generated always as identity primary key,
  category text not null check (category in ('personas','animales','objetos','comida','lugares','acciones')),
  answer text not null unique check (char_length(answer) between 1 and 40),
  decoys text[] not null check (cardinality(decoys) = 3),
  active boolean not null default true
);
alter table game_private.draw_items enable row level security;
revoke all on game_private.draw_items from public, anon, authenticated;

insert into game_private.draw_items(category, answer, decoys) values
{values}
on conflict (answer) do update set category = excluded.category, decoys = excluded.decoys, active = true;
""")
