const coupleQuestions = [
  '¿Qué pequeño momento de esta semana te gustaría repetir?',
  '¿Qué te hace sentir más acompañado cuando tienes un mal día?',
  '¿Qué plan sencillo te apetece hacer juntos este mes?',
  '¿Qué recuerdo nuestro te sigue haciendo sonreír?',
  '¿Qué te gustaría que aprendiéramos juntos?',
  '¿Qué detalle mío valoras y quizá no me has contado?',
  '¿Qué lugar cercano te gustaría descubrir conmigo?',
];

String coupleQuestionFor(DateTime date, {int offset = 0}) {
  final day = DateTime.utc(date.year, date.month, date.day);
  final index = day.difference(DateTime.utc(2020)).inDays + offset;
  return coupleQuestions[index % coupleQuestions.length];
}

const coupleActivities = [
  (
    title: 'Paseo sin prisa',
    detail: 'Elegid una ruta corta y turnaos para señalar algo que no habíais visto.',
  ),
  (
    title: 'Cena elegida a medias',
    detail: 'Cada persona elige una parte del menú y la preparáis juntos.',
  ),
  (
    title: 'Volver a un recuerdo',
    detail: 'Elegid una foto de Recuerdos y contad qué recordáis de ese día.',
  ),
  (
    title: 'Intercambiar una canción',
    detail:
        'Elegid una canción y contad por qué os recuerda a la otra persona.',
  ),
  (
    title: 'Probar algo nuevo cerca',
    detail:
        'Buscad un lugar del barrio que ninguno conozca y planead una visita.',
  ),
];
