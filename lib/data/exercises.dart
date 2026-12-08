// Catálogo inicial de ejercicios.
// IMPORTANTE: las claves técnicas son un borrador. Antes de publicar la app,
// cada ficha debe revisarla y firmarla un profesional titulado (ver documento
// de diseño, sección "Contenido experto").

enum Muscle {
  pecho('Pecho'),
  espalda('Espalda'),
  hombros('Hombros'),
  biceps('Bíceps'),
  triceps('Tríceps'),
  cuadriceps('Cuádriceps'),
  isquios('Isquiotibiales'),
  gluteos('Glúteos'),
  gemelos('Gemelos'),
  core('Core');

  const Muscle(this.label);
  final String label;
}

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.primary,
    this.secondary = const [],
    required this.equipment,
    this.compound = false,
    this.lower = false,
    this.bodyweight = false,
    this.timed = false,
    required this.cues,
    required this.mistakes,
    this.easier,
    this.harder,
  });

  final String id;
  final String name;
  final Muscle primary;
  final List<Muscle> secondary;
  final String equipment;

  /// Multiarticular (sentadilla, press, remo...).
  final bool compound;

  /// Tren inferior: determina el salto de carga al progresar.
  final bool lower;

  /// Se progresa por repeticiones o lastre, no por carga en barra.
  final bool bodyweight;

  /// Se registra en segundos en lugar de repeticiones.
  final bool timed;

  final List<String> cues;
  final List<String> mistakes;
  final String? easier;
  final String? harder;

  /// Salto de carga sugerido cuando toca subir peso (kg).
  double get increment {
    if (lower && compound) return 5.0;
    if (equipment == 'Mancuernas') return compound ? 2.0 : 1.0;
    return 2.5;
  }
}

const List<Exercise> exercises = [
  // ---------- Pierna ----------
  Exercise(
    id: 'sentadilla',
    name: 'Sentadilla trasera',
    primary: Muscle.cuadriceps,
    secondary: [Muscle.gluteos, Muscle.core],
    equipment: 'Barra',
    compound: true,
    lower: true,
    cues: [
      'Barra apoyada sobre los trapecios, manos firmes',
      'Rodillas siguen la dirección de las puntas de los pies',
      'Baja hasta que la cadera quede al menos a la altura de la rodilla',
    ],
    mistakes: ['Rodillas hacia dentro al subir', 'Talones que se levantan'],
    easier: 'Sentadilla goblet',
    harder: 'Sentadilla con pausa abajo',
  ),
  Exercise(
    id: 'goblet',
    name: 'Sentadilla goblet',
    primary: Muscle.cuadriceps,
    secondary: [Muscle.gluteos, Muscle.core],
    equipment: 'Mancuernas',
    compound: true,
    lower: true,
    cues: [
      'Mancuerna pegada al pecho, codos hacia abajo',
      'Torso erguido durante todo el recorrido',
      'Baja entre las rodillas, sin perder el arco natural de la espalda',
    ],
    mistakes: ['Redondear la espalda abajo'],
    harder: 'Sentadilla trasera',
  ),
  Exercise(
    id: 'prensa',
    name: 'Prensa de piernas',
    primary: Muscle.cuadriceps,
    secondary: [Muscle.gluteos],
    equipment: 'Máquina',
    compound: true,
    lower: true,
    cues: [
      'Pies a la anchura de la cadera en el centro de la plataforma',
      'Baja hasta donde la zona lumbar siga pegada al respaldo',
      'No bloquees las rodillas arriba',
    ],
    mistakes: ['Despegar la pelvis del asiento al bajar'],
  ),
  Exercise(
    id: 'pm_rumano',
    name: 'Peso muerto rumano',
    primary: Muscle.isquios,
    secondary: [Muscle.gluteos, Muscle.espalda],
    equipment: 'Barra',
    compound: true,
    lower: true,
    cues: [
      'Rodillas ligeramente flexionadas y fijas',
      'Lleva la cadera hacia atrás, la barra roza los muslos',
      'Baja hasta notar estiramiento en los isquios, espalda neutra',
    ],
    mistakes: ['Convertirlo en una sentadilla', 'Redondear la espalda'],
    easier: 'Peso muerto rumano con mancuernas',
  ),
  Exercise(
    id: 'pm_convencional',
    name: 'Peso muerto convencional',
    primary: Muscle.isquios,
    secondary: [Muscle.gluteos, Muscle.espalda, Muscle.cuadriceps],
    equipment: 'Barra',
    compound: true,
    lower: true,
    cues: [
      'Barra sobre el medio del pie, espinillas cerca',
      'Pecho arriba y dorsales activos antes de tirar',
      'Empuja el suelo con las piernas, la barra sube pegada al cuerpo',
    ],
    mistakes: ['Tirar con la espalda redondeada', 'Barra alejada del cuerpo'],
    easier: 'Peso muerto rumano',
  ),
  Exercise(
    id: 'hip_thrust',
    name: 'Hip thrust',
    primary: Muscle.gluteos,
    secondary: [Muscle.isquios],
    equipment: 'Barra',
    compound: true,
    lower: true,
    cues: [
      'Escápulas apoyadas en el banco, barra sobre la cadera',
      'Barbilla hacia el pecho, costillas abajo',
      'Arriba, cadera extendida y pausa de un segundo',
    ],
    mistakes: ['Arquear la zona lumbar en lugar de extender la cadera'],
  ),
  Exercise(
    id: 'bulgara',
    name: 'Zancada búlgara',
    primary: Muscle.cuadriceps,
    secondary: [Muscle.gluteos],
    equipment: 'Mancuernas',
    compound: true,
    lower: true,
    cues: [
      'Pie trasero apoyado en un banco',
      'Baja en vertical hasta que la rodilla trasera casi toque el suelo',
      'Peso repartido sobre todo el pie delantero',
    ],
    mistakes: ['Paso demasiado corto que carga la rodilla delantera'],
    easier: 'Zancada estática',
  ),
  Exercise(
    id: 'curl_femoral',
    name: 'Curl femoral en máquina',
    primary: Muscle.isquios,
    equipment: 'Máquina',
    lower: true,
    cues: [
      'Rodilla alineada con el eje de la máquina',
      'Sube controlado y baja en 2–3 segundos',
      'Cadera pegada al banco',
    ],
    mistakes: ['Levantar la cadera para ayudarte'],
  ),
  Exercise(
    id: 'ext_cuadriceps',
    name: 'Extensión de cuádriceps',
    primary: Muscle.cuadriceps,
    equipment: 'Máquina',
    lower: true,
    cues: [
      'Rodilla alineada con el eje de la máquina',
      'Extiende del todo y aprieta un segundo arriba',
      'Baja controlado',
    ],
    mistakes: ['Usar impulso con todo el cuerpo'],
  ),
  Exercise(
    id: 'gemelos',
    name: 'Elevación de gemelos de pie',
    primary: Muscle.gemelos,
    equipment: 'Máquina',
    lower: true,
    cues: [
      'Baja hasta notar estiramiento completo',
      'Pausa de un segundo abajo',
      'Sube hasta la punta de los pies',
    ],
    mistakes: ['Rebotar abajo con recorridos cortos'],
  ),

  // ---------- Empuje ----------
  Exercise(
    id: 'press_banca',
    name: 'Press banca',
    primary: Muscle.pecho,
    secondary: [Muscle.triceps, Muscle.hombros],
    equipment: 'Barra',
    compound: true,
    cues: [
      'Escápulas juntas y hacia abajo, pies firmes en el suelo',
      'Baja la barra a la parte baja del pecho',
      'Codos a unos 45–70° del torso, no abiertos del todo',
    ],
    mistakes: ['Rebotar la barra en el pecho', 'Glúteos que se despegan del banco'],
    easier: 'Flexiones',
    harder: 'Press banca con pausa',
  ),
  Exercise(
    id: 'press_inclinado',
    name: 'Press inclinado con mancuernas',
    primary: Muscle.pecho,
    secondary: [Muscle.hombros, Muscle.triceps],
    equipment: 'Mancuernas',
    compound: true,
    cues: [
      'Banco a 30–45°',
      'Baja las mancuernas hasta los lados del pecho',
      'Sube juntándolas ligeramente sin chocar',
    ],
    mistakes: ['Banco demasiado inclinado, que lo convierte en press de hombro'],
  ),
  Exercise(
    id: 'press_militar',
    name: 'Press militar con barra',
    primary: Muscle.hombros,
    secondary: [Muscle.triceps, Muscle.core],
    equipment: 'Barra',
    compound: true,
    cues: [
      'Glúteos y abdomen apretados, sin arquear la espalda',
      'Mete la cabeza hacia delante cuando la barra pasa la frente',
      'Termina con la barra sobre la mitad del pie',
    ],
    mistakes: ['Inclinar el tronco hacia atrás para empujar'],
    easier: 'Press de hombro con mancuernas sentado',
  ),
  Exercise(
    id: 'press_hombro_db',
    name: 'Press de hombro con mancuernas sentado',
    primary: Muscle.hombros,
    secondary: [Muscle.triceps],
    equipment: 'Mancuernas',
    compound: true,
    cues: [
      'Respaldo casi vertical, espalda apoyada',
      'Mancuernas a la altura de las orejas al bajar',
      'Sube sin bloquear del todo los codos',
    ],
    mistakes: ['Recorrido corto arriba y abajo'],
  ),
  Exercise(
    id: 'fondos',
    name: 'Fondos en paralelas',
    primary: Muscle.pecho,
    secondary: [Muscle.triceps, Muscle.hombros],
    equipment: 'Peso corporal',
    compound: true,
    bodyweight: true,
    cues: [
      'Hombros abajo, lejos de las orejas',
      'Baja hasta que el brazo quede paralelo al suelo',
      'Ligera inclinación del torso hacia delante',
    ],
    mistakes: ['Bajar demasiado con los hombros encogidos'],
    easier: 'Fondos asistidos',
    harder: 'Fondos con lastre',
  ),
  Exercise(
    id: 'flexiones',
    name: 'Flexiones',
    primary: Muscle.pecho,
    secondary: [Muscle.triceps, Muscle.core],
    equipment: 'Peso corporal',
    compound: true,
    bodyweight: true,
    cues: [
      'Cuerpo en línea recta de cabeza a talones',
      'Manos algo más abiertas que los hombros',
      'El pecho casi toca el suelo',
    ],
    mistakes: ['Cadera hundida'],
    easier: 'Flexiones con manos en un banco',
    harder: 'Flexiones con los pies elevados',
  ),
  Exercise(
    id: 'aperturas_polea',
    name: 'Aperturas en polea',
    primary: Muscle.pecho,
    equipment: 'Polea',
    cues: [
      'Codos ligeramente flexionados y fijos',
      'Junta las manos delante del pecho',
      'Abre hasta notar estiramiento, sin pasar los hombros',
    ],
    mistakes: ['Convertirlo en un press doblando los codos'],
  ),
  Exercise(
    id: 'laterales',
    name: 'Elevaciones laterales',
    primary: Muscle.hombros,
    equipment: 'Mancuernas',
    cues: [
      'Sube hasta la altura de los hombros',
      'Codos ligeramente flexionados, guían el movimiento',
      'Baja en 2–3 segundos',
    ],
    mistakes: ['Balancear el cuerpo para subir más peso'],
  ),
  Exercise(
    id: 'ext_triceps',
    name: 'Extensión de tríceps en polea',
    primary: Muscle.triceps,
    equipment: 'Polea',
    cues: [
      'Codos pegados a los costados',
      'Extiende por completo abajo',
      'Sube hasta 90° sin mover los codos',
    ],
    mistakes: ['Mover los hombros para empujar'],
  ),
  Exercise(
    id: 'press_frances',
    name: 'Press francés',
    primary: Muscle.triceps,
    equipment: 'Barra',
    cues: [
      'Tumbado, brazos casi verticales',
      'Baja la barra hacia la frente doblando solo los codos',
      'Codos apuntando al techo',
    ],
    mistakes: ['Abrir los codos hacia fuera'],
  ),

  // ---------- Tirón ----------
  Exercise(
    id: 'dominadas',
    name: 'Dominadas',
    primary: Muscle.espalda,
    secondary: [Muscle.biceps],
    equipment: 'Peso corporal',
    compound: true,
    bodyweight: true,
    cues: [
      'Empieza colgado con los brazos estirados',
      'Lleva el pecho hacia la barra bajando los codos',
      'Baja controlado hasta estirar del todo',
    ],
    mistakes: ['Recorrido corto', 'Balanceos con las piernas'],
    easier: 'Jalón al pecho',
    harder: 'Dominadas con lastre',
  ),
  Exercise(
    id: 'jalon',
    name: 'Jalón al pecho',
    primary: Muscle.espalda,
    secondary: [Muscle.biceps],
    equipment: 'Polea',
    compound: true,
    cues: [
      'Agarre algo más ancho que los hombros',
      'Lleva la barra a la parte alta del pecho',
      'Pecho arriba, sin echarte muy atrás',
    ],
    mistakes: ['Tirar con los brazos en lugar de bajar los codos'],
    harder: 'Dominadas',
  ),
  Exercise(
    id: 'remo_barra',
    name: 'Remo con barra',
    primary: Muscle.espalda,
    secondary: [Muscle.biceps, Muscle.isquios],
    equipment: 'Barra',
    compound: true,
    cues: [
      'Torso inclinado unos 45°, espalda neutra',
      'Lleva la barra hacia el ombligo',
      'Aprieta las escápulas arriba',
    ],
    mistakes: ['Levantar el torso para mover más peso'],
    easier: 'Remo con mancuerna a una mano',
  ),
  Exercise(
    id: 'remo_mancuerna',
    name: 'Remo con mancuerna a una mano',
    primary: Muscle.espalda,
    secondary: [Muscle.biceps],
    equipment: 'Mancuernas',
    compound: true,
    cues: [
      'Mano y rodilla apoyadas en un banco',
      'Lleva la mancuerna hacia la cadera',
      'Sin girar el tronco',
    ],
    mistakes: ['Rotar el torso para subir más'],
  ),
  Exercise(
    id: 'remo_polea',
    name: 'Remo en polea baja sentado',
    primary: Muscle.espalda,
    secondary: [Muscle.biceps],
    equipment: 'Polea',
    compound: true,
    cues: [
      'Torso quieto y erguido',
      'Lleva el agarre al abdomen juntando escápulas',
      'Deja que los hombros se adelanten al volver',
    ],
    mistakes: ['Balancear el torso adelante y atrás'],
  ),
  Exercise(
    id: 'face_pull',
    name: 'Face pull',
    primary: Muscle.hombros,
    secondary: [Muscle.espalda],
    equipment: 'Polea',
    cues: [
      'Polea a la altura de la cara, agarre con cuerda',
      'Tira hacia la frente separando las manos',
      'Codos altos al final',
    ],
    mistakes: ['Usar demasiado peso y tirar con la espalda baja'],
  ),
  Exercise(
    id: 'curl_barra',
    name: 'Curl con barra',
    primary: Muscle.biceps,
    equipment: 'Barra',
    cues: [
      'Codos fijos a los costados',
      'Sube sin balancear el cuerpo',
      'Baja hasta estirar del todo',
    ],
    mistakes: ['Impulso con la cadera'],
  ),
  Exercise(
    id: 'curl_martillo',
    name: 'Curl martillo',
    primary: Muscle.biceps,
    equipment: 'Mancuernas',
    cues: [
      'Palmas mirándose entre sí',
      'Codos fijos',
      'Baja controlado',
    ],
    mistakes: ['Subir los codos al final'],
  ),

  // ---------- Core ----------
  Exercise(
    id: 'rueda',
    name: 'Rueda abdominal',
    primary: Muscle.core,
    equipment: 'Rueda',
    bodyweight: true,
    cues: [
      'Empieza de rodillas, abdomen apretado',
      'Avanza sin que la zona lumbar se hunda',
      'Vuelve tirando con el abdomen, no con los brazos',
    ],
    mistakes: ['Arquear la espalda al estirarte'],
  ),
  Exercise(
    id: 'elev_piernas',
    name: 'Elevación de piernas colgado',
    primary: Muscle.core,
    equipment: 'Barra fija',
    bodyweight: true,
    cues: [
      'Cuelga con los hombros activos',
      'Sube las piernas enrollando la pelvis',
      'Baja sin balancearte',
    ],
    mistakes: ['Usar el balanceo para subir'],
    easier: 'Elevación de rodillas colgado',
  ),
  Exercise(
    id: 'plancha',
    name: 'Plancha',
    primary: Muscle.core,
    equipment: 'Peso corporal',
    bodyweight: true,
    timed: true,
    cues: [
      'Antebrazos bajo los hombros',
      'Glúteos y abdomen apretados',
      'Cuerpo en línea recta',
    ],
    mistakes: ['Cadera demasiado alta o hundida'],
  ),
];

final Map<String, Exercise> exerciseById = {
  for (final e in exercises) e.id: e,
};

Exercise exerciseFor(String id) =>
    exerciseById[id] ??
    Exercise(
      id: id,
      name: id,
      primary: Muscle.core,
      equipment: '-',
      cues: const [],
      mistakes: const [],
    );
