import 'dart:math';

class DailyQuestionEntry {
  final String categoryEs;
  final String categoryEn;
  final String es;
  final String en;

  const DailyQuestionEntry({
    required this.categoryEs,
    required this.categoryEn,
    required this.es,
    required this.en,
  });

  String question(bool isEn) => isEn ? en : es;
  String category(bool isEn) => isEn ? categoryEn : categoryEs;
}

/// Clave diaria local (YYYY-MM-DD) para sincronizar la pregunta del día.
String dailyQuestionDateKey([DateTime? now]) {
  final t = now ?? DateTime.now();
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}

/// Elige un índice determinista sin repeticiones durante 180 días seguidos
/// (permutación estable por pareja).
int dailyQuestionIndexFor(String coupleId, String dateKey) {
  final total = kDailyQuestionBank.length;
  final parsed = DateTime.tryParse(dateKey) ?? DateTime.now();
  final epochDay = parsed.toUtc().millisecondsSinceEpoch ~/ 86400000;

  int seed = 17;
  for (final code in coupleId.codeUnits) {
    seed = (seed * 31 + code) & 0x7fffffff;
  }
  final rng = Random(seed);
  final order = List<int>.generate(total, (i) => i);
  for (int i = total - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final tmp = order[i];
    order[i] = order[j];
    order[j] = tmp;
  }
  final slot = ((epochDay % total) + total) % total;
  return order[slot];
}

DailyQuestionEntry getDailyQuestionByIndex(int index) {
  final safe = ((index % kDailyQuestionBank.length) + kDailyQuestionBank.length) %
      kDailyQuestionBank.length;
  return kDailyQuestionBank[safe];
}

/// Banco dedicado de 180 preguntas diarias abiertas (ES / EN, sin emojis)
/// para evitar repeticiones durante 6 meses completos.
const List<DailyQuestionEntry> kDailyQuestionBank = [
  // --- Gustos y esencia (1-30) ---
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es tu color favorito en este momento y por qué?', en: 'What is your favorite color right now and why?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué comida podrías comer tres días seguidos sin aburrirte?', en: 'What food could you eat three days in a row without getting tired of it?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué canción te levanta el ánimo casi al instante?', en: 'What song instantly lifts your mood?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Prefieres amanecer temprano o quedarte despierto hasta tarde?', en: 'Do you prefer waking up early or staying up late?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es el olor que más te relaja o te trae buenos recuerdos?', en: 'What scent relaxes you the most or brings back great memories?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué bebida elegirías para una tarde lluviosa?', en: 'What drink would you pick for a rainy afternoon?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es tu postre favorito de toda la vida?', en: 'What is your all-time favorite dessert?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué película o serie podrías volver a ver mil veces?', en: 'What movie or series could you rewatch a thousand times?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es tu estación o clima favorito del año?', en: 'What is your favorite season or weather of the year?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué desayuno te hace sentir que el día empezó increíble?', en: 'What breakfast makes you feel like the day started off amazing?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué animal te gustaría tener si pudieras cuidar cualquiera?', en: 'What animal would you adopt if you could care for any?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es tu snack favorito para ver una película?', en: 'What is your go-to movie snack?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué sabor de helado nunca falla contigo?', en: 'What ice cream flavor never lets you down?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué juego de mesa o videojuego te trae más nostalgia?', en: 'What board game or video game gives you the most nostalgia?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué tipo de música escuchas cuando quieres concentrarte?', en: 'What kind of music do you listen to when you want to focus?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es tu prenda de ropa más cómoda?', en: 'What is the most comfortable piece of clothing you own?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué fruta te gusta más y cuál casi nunca comes?', en: 'What fruit do you love most and which one do you rarely eat?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es el lugar más tranquilo donde has estado?', en: 'What is the most peaceful place you have ever been?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué pequeño lujo cotidiano disfrutas muchísimo?', en: 'What small everyday luxury do you really enjoy?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Prefieres montaña, playa o ciudad para descansar?', en: 'Do you prefer mountains, beach, or city to unwind?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué caricatura de tu infancia todavía recuerdas con cariño?', en: 'What childhood cartoon do you still remember fondly?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué aroma de comida te hace dar hambre de inmediato?', en: 'What cooking smell makes you hungry immediately?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es tu hora favorita del día?', en: 'What is your favorite time of the day?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué sonido de la naturaleza te da más paz?', en: 'What sound in nature gives you the most peace?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué bebida fría te refresca más en un día caluroso?', en: 'What cold drink refreshes you best on a hot day?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Cuál es tu día favorito de la semana y por qué?', en: 'What is your favorite day of the week and why?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué pasatiempo te hace perder la noción del tiempo?', en: 'What hobby makes you lose track of time?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué cosa sencilla te saca una sonrisa sin fallar?', en: 'What simple thing makes you smile without fail?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué tipo de restaurantes te emociona más probar?', en: 'What kind of restaurant excites you most to try?'),
  DailyQuestionEntry(categoryEs: 'Gustos', categoryEn: 'Favorites', es: '¿Qué libro, historia o manga te marcó bastante?', en: 'What book, story, or manga left a big impression on you?'),

  // --- Nosotros y vínculo (31-70) ---
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué pequeño detalle mío te hizo sonreír recientemente?', en: 'What small thing I did made you smile recently?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál es uno de tus recuerdos favoritos juntos?', en: 'What is one of your favorite memories of us together?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué canción te recuerda a nosotros?', en: 'What song reminds you of us?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué es lo primero que notaste de mí cuando nos conocimos?', en: 'What was the first thing you noticed about me when we met?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál es una costumbre mía que te parece tierna o graciosa?', en: 'What habit of mine do you find cute or funny?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿En qué momento del día sueles pensar más en mí?', en: 'What time of day do you usually think of me most?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué actividad cotidiana disfrutas más cuando la hacemos juntos?', en: 'What everyday activity do you enjoy more when we do it together?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué palabra describe mejor cómo te sientes conmigo?', en: 'What word best describes how you feel with me?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué comida deberíamos intentar cocinar juntos pronto?', en: 'What meal should we try cooking together soon?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál ha sido una de las risas más grandes que hemos tenido?', en: 'What has been one of our biggest laughs together?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué te gustaría que hiciéramos este fin de semana?', en: 'What would you love for us to do this weekend?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál es una cualidad mía que admiras bastante?', en: 'What is one quality of mine that you really admire?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cómo te gusta que te consienta cuando tuviste un día pesado?', en: 'How do you like me to comfort you after a rough day?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué foto nuestra te gusta ver una y otra vez?', en: 'Which photo of us do you love looking at again and again?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué tradición de pareja te gustaría que inventáramos?', en: 'What couple tradition would you love for us to start?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué cosa nueva te gustaría aprender conmigo?', en: 'What new skill or hobby would you like to learn with me?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué gesto pequeño te hace sentir más querido?', en: 'What small gesture makes you feel the most loved?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál sería nuestra cita ideal sin gastar casi dinero?', en: 'What would our ideal date look like without spending much money?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué apodo nuestro es tu favorito?', en: 'Which of our nicknames is your favorite?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué momento reciente agradecerías repetir en cámara lenta?', en: 'What recent moment would you love to replay in slow motion?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué plan espontáneo te encantaría que te proponga un día?', en: 'What spontaneous plan would you love me to surprise you with?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué te da más tranquilidad de nuestra relación?', en: 'What brings you the most peace about our relationship?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué cosa divertida recuerdas de una de nuestras primeras salidas?', en: 'What funny thing do you remember from one of our first outings?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿En qué nos parecemos más de lo que imaginábamos?', en: 'How are we more alike than we first expected?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿En qué diferencia nuestra crees que nos complementamos mejor?', en: 'Which difference between us makes us complement each other best?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué película o maratón tenemos pendiente de ver juntos?', en: 'What movie or marathon do we still owe ourselves to watch together?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué detalle te gustaría recibir en una carta hecha a mano?', en: 'What would you love to read in a handwritten letter?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál es el mejor consejo o frase que nos hemos dado?', en: 'What is the best advice or phrase we have shared?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué lugar de nuestra ciudad te gusta visitar conmigo?', en: 'What spot in our city do you love visiting with me?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cómo describirías nuestro equipo en tres palabras?', en: 'How would you describe us as a team in three words?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué te hace sentir escuchado cuando hablas conmigo?', en: 'What makes you feel truly heard when you talk with me?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué recuerdo te gustaría crear antes de que termine este año?', en: 'What memory would you love to make before this year ends?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál es el abrazo que más necesitas hoy?', en: 'What kind of hug do you need most today?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué parte de nuestra rutina diaria no cambiarías por nada?', en: 'What part of our daily routine would you never trade?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué cosa pequeña me agradeces de esta semana?', en: 'What small thing from this week are you grateful to me for?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué te hizo reír hoy o ayer?', en: 'What made you laugh today or yesterday?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Cuál fue un momento en el que te sentiste muy orgulloso de mí?', en: 'When was a moment you felt really proud of me?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué juego o reto deberíamos jugar juntos hoy?', en: 'What game or challenge should we play together today?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Qué frase nuestra debería decir nuestro Garabu más seguido?', en: 'What phrase of ours should our Garabu say more often?'),
  DailyQuestionEntry(categoryEs: 'Nosotros', categoryEn: 'Us', es: '¿Si hoy tuviéramos dos horas libres sin celular, qué haríamos?', en: 'If we had two free phone-free hours today, what would we do?'),

  // --- Imaginación y escenarios locos (71-115) ---
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras teletransportarnos a cualquier lugar por 24 horas, ¿a dónde iríamos?', en: 'If you could teleport us anywhere for 24 hours, where would we go?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si ganáramos un viaje todo pago mañana, ¿qué empacarías primero?', en: 'If we won an all-expenses-paid trip tomorrow, what would you pack first?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras un superpoder pequeño pero útil en el día a día, ¿cuál elegirías?', en: 'If you had a small but useful everyday superpower, what would it be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si abriéramos una cafetería juntos, ¿cómo se llamaría y qué vendería?', en: 'If we opened a cafe together, what would it be called and what would we sell?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudiéramos vivir dentro de un videojuego o película por una semana, ¿cuál sería?', en: 'If we could live inside a video game or movie for a week, which one would it be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si nuestro Garabu cobrara vida de verdad hoy, ¿qué sería lo primero que haría?', en: 'If our Garabu came to life for real today, what is the first thing it would do?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras viajar al pasado por diez minutos solo a observar, ¿qué día elegirías?', en: 'If you could travel to the past for ten minutes just to watch, which day would you pick?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuviéramos que sobrevivir en una isla desierta con solo tres objetos, ¿cuáles llevarías?', en: 'If we were on a desert island with only three items, what would you bring?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si fueras dueño de una panadería, ¿qué pan o pastel sería tu especialidad?', en: 'If you owned a bakery, what pastry or cake would be your signature item?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras aprender cualquier idioma al instante, ¿cuál elegirías primero?', en: 'If you could instantly master any language, which one would you pick first?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si diseñáramos nuestra casa soñada, ¿qué habitación especial tendría sí o sí?', en: 'If we designed our dream home, what special room would it definitely have?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras cenar con cualquier personaje ficticio, ¿a quién invitarías?', en: 'If you could have dinner with any fictional character, who would you invite?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras un botón de pausa para el tiempo durante una hora al día, ¿en qué lo usarías?', en: 'If you could pause time for one hour a day, how would you use it?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si fuéramos detectives en una serie, ¿cuál sería el rol de cada uno?', en: 'If we were detectives in a TV show, what would each of our roles be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras inventar un feriado nuevo en el año, ¿qué se celebraría?', en: 'If you could invent a brand-new holiday, what would it celebrate?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si encontráramos un mapa del tesoro real, ¿me convencerías de ir hoy mismo?', en: 'If we found a real treasure map, would you convince me to go right away?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras que elegir una banda sonora para nuestra vida, ¿qué género sería?', en: 'If our life had a soundtrack, what music genre would it be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si nos regalaran un terreno gigante, ¿construirías cabaña, huerto o parque?', en: 'If we were gifted a huge plot of land, would you build a cabin, garden, or park?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras hablar con un animal por cinco minutos, ¿a cuál elegirías y qué le preguntarías?', en: 'If you could talk to one animal for five minutes, which one and what would you ask?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si creáramos nuestro propio sabor de pizza, ¿qué ingredientes tendría?', en: 'If we invented our own pizza flavor, what toppings would it have?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudiéramos vivir un año en otro país, ¿cuál elegirías?', en: 'If we could live abroad for a year, which country would you pick?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras una máquina para duplicar un objeto, ¿qué duplicarías primero?', en: 'If you had a machine that duplicates one item, what would you duplicate first?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuviéramos un camión de comida, ¿qué comida callejera venderíamos?', en: 'If we ran a food truck, what street food would we serve?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudiéramos cambiar de cuerpo por un día, ¿qué sería lo primero que harías?', en: 'If we swapped bodies for a day, what is the first thing you would do?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si ganaras un concurso de talento inesperado, ¿de qué talento sería?', en: 'If you won an unexpected talent show, what talent would it be for?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras teletransportar un snack ahora mismo a tu mano, ¿cuál sería?', en: 'If you could teleport one snack into your hand right now, what would it be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si nos tocara acampar bajo las estrellas esta noche, ¿qué no puede faltar?', en: 'If we went stargazing camping tonight, what is one must-have item?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras tocar cualquier instrumento como profesional sin practicar, ¿cuál elegirías?', en: 'If you could play any instrument like a pro without practicing, which one?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si nuestra historia fuera un libro ilustrado, ¿qué título le pondrías?', en: 'If our story were an illustrated book, what title would you give it?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras que organizar una fiesta temática para los dos, ¿cuál sería el tema?', en: 'If you threw a themed party just for the two of us, what would the theme be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si un robot pudiera hacer una sola tarea del hogar por ti para siempre, ¿cuál le darías?', en: 'If a robot could handle one household chore for you forever, which one would you pick?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras ver una estadística curiosa de tu vida hasta hoy, ¿cuál pedirías?', en: 'If you could view one fun lifetime stat about yourself, what would you check?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si hiciéramos un viaje en carretera sin rumbo fijo, ¿qué playlist pondrías?', en: 'If we went on an unplanned road trip, what playlist would you put on?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras traer de vuelta una moda o recuerdo de tu niñez, ¿cuál sería?', en: 'If you could bring back one trend or memory from your childhood, what would it be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras que dibujar tu estado de ánimo de hoy como un clima, ¿cómo se vería?', en: 'If you drew your mood today as weather, what would it look like?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudiéramos alquilar un cine entero para nosotros solos, ¿qué película pondrías?', en: 'If we rented a whole movie theater just for us, what movie would you play?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si adoptáramos una mascota real mañana, ¿cómo le pondrías?', en: 'If we adopted a real pet tomorrow, what would you name it?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras un día libre total con presupuesto ilimitado en tu ciudad, ¿cómo lo armarías?', en: 'If you had a totally free day with an unlimited budget in your city, how would you plan it?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras viajar a cualquier época histórica solo por una tarde, ¿cuál visitarías?', en: 'If you could visit any historical era for one afternoon, which one would it be?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudiéramos poner un portal mágico en una pared de casa, ¿a dónde daría?', en: 'If we could put a magic portal on a wall at home, where would it lead?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si un genio te diera un deseo solo para mejorar tus mañanas, ¿qué pedirías?', en: 'If a genie gave you one wish just to improve your mornings, what would you ask for?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si inventáramos un saludo secreto de pareja, ¿qué movimiento tendría?', en: 'If we invented a secret couple handshake, what move would it include?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si pudieras probar la comida de cualquier película animada, ¿cuál elegirías?', en: 'If you could taste food from any animated movie, which dish would you pick?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si fuéramos vecinos en un pueblo pequeño, ¿qué haríamos las tardes de domingo?', en: 'If we lived in a cozy small town, what would we do on Sunday afternoons?'),
  DailyQuestionEntry(categoryEs: 'Imaginación', categoryEn: 'Imagination', es: 'Si tuvieras que elegir un objeto que represente nuestra amistad y amor, ¿cuál sería?', en: 'If you had to pick one object that represents our bond, what would it be?'),

  // --- Día a día y risas (116-150) ---
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cómo va tu energía hoy del 1 al 10 y qué te ayudaría a subirla?', en: 'How is your energy today from 1 to 10 and what would boost it?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué es lo mejor que te pasó hoy, aunque sea algo chiquito?', en: 'What is the best thing that happened to you today, even if tiny?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué antojo tienes exactamente en este momento?', en: 'What are you craving right this second?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cuál es tu manera favorita de desconectarte del estrés?', en: 'What is your favorite way to unplug from stress?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Eres más de planear todo con listas o de improvisar sobre la marcha?', en: 'Are you more of a list planner or an improvise-as-you-go person?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cuántas alarmas pones normalmente antes de levantarte?', en: 'How many alarms do you normally set before getting up?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué tarea aburrida siempre dejas para el último minuto?', en: 'What boring chore do you always leave until the last minute?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué cosa graciosa haces cuando nadie te está viendo?', en: 'What funny thing do you do when nobody is watching?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cuál es tu bebida imprescindible para sobrevivir la semana?', en: 'What drink is essential for you to survive the week?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué te pone de mal humor rápido y qué te lo quita igual de rápido?', en: 'What puts you in a bad mood fast and what fixes it just as fast?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cuál es tu talento oculto más raro o inútil?', en: 'What is your weirdest or most useless hidden talent?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué parte del día se te pasa más rápido últimamente?', en: 'Which part of the day flies by the fastest for you lately?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Prefieres recibir mensajes largos, audios o llamadas cortas?', en: 'Do you prefer long texts, voice notes, or quick calls?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué cosa pequeña te hace sentir que tu cuarto está acogedor?', en: 'What small thing makes your room feel cozy?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué costumbre rara tenías de niño que todavía te da risa?', en: 'What funny habit did you have as a kid that still makes you laugh?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué es algo que siempre olvidas dónde dejaste?', en: 'What is something you constantly forget where you put?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué meme o video reciente te hizo reír demasiado?', en: 'What recent meme or video made you laugh way too hard?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cómo sería tu domingo perfecto de principio a fin?', en: 'What would your perfect Sunday look like from start to finish?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué hábito sano te gustaría mantener este mes?', en: 'What healthy habit would you like to keep up this month?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué compras impulsivas nunca te arrepientes de hacer?', en: 'What impulse purchases do you never regret making?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué te da más sueño: la lluvia, el calor o una comida pesada?', en: 'What makes you sleepiest: rain, warm weather, or a heavy meal?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cuál fue el último cumplido que te alegró el día?', en: 'What was the last compliment that made your day?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué cosa sencilla te gustaría hacer más seguido esta semana?', en: 'What simple thing would you like to do more often this week?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué canción has tenido pegada en la cabeza últimamente?', en: 'What song has been stuck in your head lately?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cómo recargas pilas: saliendo a pasear o descansando en casa?', en: 'How do you recharge: going out for a walk or resting at home?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cuál es tu receta rápida favorita cuando no hay ganas de cocinar?', en: 'What is your favorite quick meal when you do not feel like cooking?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué detalle de una persona te cae bien al instante?', en: 'What trait makes you instantly like someone?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué ruido cotidiano te resulta curiosamente satisfactorio?', en: 'What everyday sound do you find oddly satisfying?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué foto en tu galería te da risa cada vez que la ves?', en: 'What photo in your camera roll makes you laugh every time?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué cosa pequeña te daría mucha paz terminar hoy?', en: 'What small task would bring you peace to finish today?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Cuál es tu forma favorita de celebrar una buena noticia?', en: 'What is your favorite way to celebrate good news?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué te gusta hacer primero cuando llegas a casa cansado?', en: 'What is the first thing you like to do when you get home tired?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Prefieres frío con cobija o calor con brisa?', en: 'Do you prefer chilly weather with a blanket or warm weather with a breeze?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué pequeña victoria tuviste esta semana?', en: 'What small win did you have this week?'),
  DailyQuestionEntry(categoryEs: 'Día a día', categoryEn: 'Daily Life', es: '¿Qué te gustaría que recordemos cuando estemos viejitos?', en: 'What would you love for us to still remember when we are old?'),

  // --- Profundas y futuro (151-180) ---
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Cuál es una meta personal que te emociona cumplir este año?', en: 'What personal goal are you excited to achieve this year?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué viaje sueñas que hagamos juntos algún día?', en: 'What trip do you dream of us taking together someday?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Cómo te imaginas un fin de semana nuestro dentro de cinco años?', en: 'How do you picture a weekend for us five years from now?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué valor es el más importante para ti en una relación?', en: 'What value matters most to you in a relationship?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿En qué sientes que has crecido más durante el último año?', en: 'How do you feel you have grown the most over the past year?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué miedo pequeño te gustaría superar pronto?', en: 'What small fear would you like to overcome soon?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué tipo de hogar sueñas construir algún día?', en: 'What kind of home do you dream of building someday?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué experiencia de tu lista de deseos quieres tachar primero?', en: 'Which bucket-list experience do you want to check off first?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué promesa sencilla te gustaría que nos mantengamos siempre?', en: 'What simple promise would you love for us to always keep?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Cómo puedo apoyarte mejor en tus proyectos actuales?', en: 'How can I better support you in your current goals?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué lección valiosa te dejó un momento difícil del pasado?', en: 'What valuable lesson did a tough moment in the past teach you?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué significa para ti sentirte en casa con alguien?', en: 'What does feeling at home with someone mean to you?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué habilidad creativa te gustaría dominar con el tiempo?', en: 'What creative skill would you love to master over time?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué te gustaría que nunca perdamos como pareja?', en: 'What do you hope we never lose as a couple?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Cuál es un sueño loco que casi no cuentas pero te ilusiona?', en: 'What is a wild dream you rarely share but secretly love?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué actividad al aire libre te gustaría vivir conmigo?', en: 'What outdoor experience would you love to share with me?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué concierto, festival o evento te encantaría que fuéramos juntos?', en: 'What concert, festival, or event would you love us to attend together?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué te motiva cuando sientes que te cuesta arrancar el día?', en: 'What motivates you when it feels hard to get the day started?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué consejo le darías a tu yo de hace tres años?', en: 'What advice would you give your self from three years ago?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué proyecto pequeño podríamos hacer en equipo este mes?', en: 'What small project could we do as a team this month?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué momento del pasado agradeces porque te trajo hasta aquí?', en: 'What past moment are you grateful for because it led you here?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué te da más ilusión de los próximos meses?', en: 'What excites you most about the next few months?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Cómo te gusta celebrar los aniversarios o fechas especiales?', en: 'How do you like to celebrate anniversaries or special dates?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué cosa nueva quieres probar antes de cumplir un año más?', en: 'What new thing do you want to try before your next birthday?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué te ayuda a volver a la calma cuando estás abrumado?', en: 'What helps you return to calm when you feel overwhelmed?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué recuerdo te gustaría enmarcar en una pared algún día?', en: 'What memory would you love to frame on a wall someday?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué costumbre buena aprendiste de tu familia o amigos?', en: 'What good habit did you pick up from your family or friends?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué lugar de naturaleza te quita el aliento con solo imaginarlo?', en: 'What natural place takes your breath away just imagining it?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: '¿Qué te gustaría agradecer hoy antes de dormir?', en: 'What would you like to be grateful for before sleeping tonight?'),
  DailyQuestionEntry(categoryEs: 'Futuro', categoryEn: 'Future', es: 'Si pudieras dejarnos una nota para leer dentro de un año, ¿qué diría?', en: 'If you could leave a note for us to read a year from now, what would it say?'),
];
