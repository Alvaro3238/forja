// Datos generados a partir de lib/data/*.dart (catálogo y planes).
// Claves de técnica: borrador pendiente de revisión profesional.
const MUSCLES = {"pecho": "Pecho", "espalda": "Espalda", "hombros": "Hombros", "biceps": "Bíceps", "triceps": "Tríceps", "cuadriceps": "Cuádriceps", "isquios": "Isquiotibiales", "gluteos": "Glúteos", "gemelos": "Gemelos", "core": "Core"};
const EXERCISES = [
{
"id": "sentadilla",
"name": "Sentadilla trasera",
"primary": "cuadriceps",
"secondary": [
"gluteos",
"core"
],
"equipment": "Barra",
"compound": true,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Barra apoyada sobre los trapecios, manos firmes",
"Rodillas siguen la dirección de las puntas de los pies",
"Baja hasta que la cadera quede al menos a la altura de la rodilla"
],
"mistakes": [
"Rodillas hacia dentro al subir",
"Talones que se levantan"
],
"easier": "Sentadilla goblet",
"harder": "Sentadilla con pausa abajo"
},
{
"id": "goblet",
"name": "Sentadilla goblet",
"primary": "cuadriceps",
"secondary": [
"gluteos",
"core"
],
"equipment": "Mancuernas",
"compound": true,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Mancuerna pegada al pecho, codos hacia abajo",
"Torso erguido durante todo el recorrido",
"Baja entre las rodillas, sin perder el arco natural de la espalda"
],
"mistakes": [
"Redondear la espalda abajo"
],
"easier": null,
"harder": "Sentadilla trasera"
},
{
"id": "prensa",
"name": "Prensa de piernas",
"primary": "cuadriceps",
"secondary": [
"gluteos"
],
"equipment": "Máquina",
"compound": true,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Pies a la anchura de la cadera en el centro de la plataforma",
"Baja hasta donde la zona lumbar siga pegada al respaldo",
"No bloquees las rodillas arriba"
],
"mistakes": [
"Despegar la pelvis del asiento al bajar"
],
"easier": null,
"harder": null
},
{
"id": "pm_rumano",
"name": "Peso muerto rumano",
"primary": "isquios",
"secondary": [
"gluteos",
"espalda"
],
"equipment": "Barra",
"compound": true,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Rodillas ligeramente flexionadas y fijas",
"Lleva la cadera hacia atrás, la barra roza los muslos",
"Baja hasta notar estiramiento en los isquios, espalda neutra"
],
"mistakes": [
"Convertirlo en una sentadilla",
"Redondear la espalda"
],
"easier": "Peso muerto rumano con mancuernas",
"harder": null
},
{
"id": "pm_convencional",
"name": "Peso muerto convencional",
"primary": "isquios",
"secondary": [
"gluteos",
"espalda",
"cuadriceps"
],
"equipment": "Barra",
"compound": true,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Barra sobre el medio del pie, espinillas cerca",
"Pecho arriba y dorsales activos antes de tirar",
"Empuja el suelo con las piernas, la barra sube pegada al cuerpo"
],
"mistakes": [
"Tirar con la espalda redondeada",
"Barra alejada del cuerpo"
],
"easier": "Peso muerto rumano",
"harder": null
},
{
"id": "hip_thrust",
"name": "Hip thrust",
"primary": "gluteos",
"secondary": [
"isquios"
],
"equipment": "Barra",
"compound": true,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Escápulas apoyadas en el banco, barra sobre la cadera",
"Barbilla hacia el pecho, costillas abajo",
"Arriba, cadera extendida y pausa de un segundo"
],
"mistakes": [
"Arquear la zona lumbar en lugar de extender la cadera"
],
"easier": null,
"harder": null
},
{
"id": "bulgara",
"name": "Zancada búlgara",
"primary": "cuadriceps",
"secondary": [
"gluteos"
],
"equipment": "Mancuernas",
"compound": true,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Pie trasero apoyado en un banco",
"Baja en vertical hasta que la rodilla trasera casi toque el suelo",
"Peso repartido sobre todo el pie delantero"
],
"mistakes": [
"Paso demasiado corto que carga la rodilla delantera"
],
"easier": "Zancada estática",
"harder": null
},
{
"id": "curl_femoral",
"name": "Curl femoral en máquina",
"primary": "isquios",
"secondary": [],
"equipment": "Máquina",
"compound": false,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Rodilla alineada con el eje de la máquina",
"Sube controlado y baja en 2–3 segundos",
"Cadera pegada al banco"
],
"mistakes": [
"Levantar la cadera para ayudarte"
],
"easier": null,
"harder": null
},
{
"id": "ext_cuadriceps",
"name": "Extensión de cuádriceps",
"primary": "cuadriceps",
"secondary": [],
"equipment": "Máquina",
"compound": false,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Rodilla alineada con el eje de la máquina",
"Extiende del todo y aprieta un segundo arriba",
"Baja controlado"
],
"mistakes": [
"Usar impulso con todo el cuerpo"
],
"easier": null,
"harder": null
},
{
"id": "gemelos",
"name": "Elevación de gemelos de pie",
"primary": "gemelos",
"secondary": [],
"equipment": "Máquina",
"compound": false,
"lower": true,
"bodyweight": false,
"timed": false,
"cues": [
"Baja hasta notar estiramiento completo",
"Pausa de un segundo abajo",
"Sube hasta la punta de los pies"
],
"mistakes": [
"Rebotar abajo con recorridos cortos"
],
"easier": null,
"harder": null
},
{
"id": "press_banca",
"name": "Press banca",
"primary": "pecho",
"secondary": [
"triceps",
"hombros"
],
"equipment": "Barra",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Escápulas juntas y hacia abajo, pies firmes en el suelo",
"Baja la barra a la parte baja del pecho",
"Codos a unos 45–70° del torso, no abiertos del todo"
],
"mistakes": [
"Rebotar la barra en el pecho",
"Glúteos que se despegan del banco"
],
"easier": "Flexiones",
"harder": "Press banca con pausa"
},
{
"id": "press_inclinado",
"name": "Press inclinado con mancuernas",
"primary": "pecho",
"secondary": [
"hombros",
"triceps"
],
"equipment": "Mancuernas",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Banco a 30–45°",
"Baja las mancuernas hasta los lados del pecho",
"Sube juntándolas ligeramente sin chocar"
],
"mistakes": [
"Banco demasiado inclinado, que lo convierte en press de hombro"
],
"easier": null,
"harder": null
},
{
"id": "press_militar",
"name": "Press militar con barra",
"primary": "hombros",
"secondary": [
"triceps",
"core"
],
"equipment": "Barra",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Glúteos y abdomen apretados, sin arquear la espalda",
"Mete la cabeza hacia delante cuando la barra pasa la frente",
"Termina con la barra sobre la mitad del pie"
],
"mistakes": [
"Inclinar el tronco hacia atrás para empujar"
],
"easier": "Press de hombro con mancuernas sentado",
"harder": null
},
{
"id": "press_hombro_db",
"name": "Press de hombro con mancuernas sentado",
"primary": "hombros",
"secondary": [
"triceps"
],
"equipment": "Mancuernas",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Respaldo casi vertical, espalda apoyada",
"Mancuernas a la altura de las orejas al bajar",
"Sube sin bloquear del todo los codos"
],
"mistakes": [
"Recorrido corto arriba y abajo"
],
"easier": null,
"harder": null
},
{
"id": "fondos",
"name": "Fondos en paralelas",
"primary": "pecho",
"secondary": [
"triceps",
"hombros"
],
"equipment": "Peso corporal",
"compound": true,
"lower": false,
"bodyweight": true,
"timed": false,
"cues": [
"Hombros abajo, lejos de las orejas",
"Baja hasta que el brazo quede paralelo al suelo",
"Ligera inclinación del torso hacia delante"
],
"mistakes": [
"Bajar demasiado con los hombros encogidos"
],
"easier": "Fondos asistidos",
"harder": "Fondos con lastre"
},
{
"id": "flexiones",
"name": "Flexiones",
"primary": "pecho",
"secondary": [
"triceps",
"core"
],
"equipment": "Peso corporal",
"compound": true,
"lower": false,
"bodyweight": true,
"timed": false,
"cues": [
"Cuerpo en línea recta de cabeza a talones",
"Manos algo más abiertas que los hombros",
"El pecho casi toca el suelo"
],
"mistakes": [
"Cadera hundida"
],
"easier": "Flexiones con manos en un banco",
"harder": "Flexiones con los pies elevados"
},
{
"id": "aperturas_polea",
"name": "Aperturas en polea",
"primary": "pecho",
"secondary": [],
"equipment": "Polea",
"compound": false,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Codos ligeramente flexionados y fijos",
"Junta las manos delante del pecho",
"Abre hasta notar estiramiento, sin pasar los hombros"
],
"mistakes": [
"Convertirlo en un press doblando los codos"
],
"easier": null,
"harder": null
},
{
"id": "laterales",
"name": "Elevaciones laterales",
"primary": "hombros",
"secondary": [],
"equipment": "Mancuernas",
"compound": false,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Sube hasta la altura de los hombros",
"Codos ligeramente flexionados, guían el movimiento",
"Baja en 2–3 segundos"
],
"mistakes": [
"Balancear el cuerpo para subir más peso"
],
"easier": null,
"harder": null
},
{
"id": "ext_triceps",
"name": "Extensión de tríceps en polea",
"primary": "triceps",
"secondary": [],
"equipment": "Polea",
"compound": false,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Codos pegados a los costados",
"Extiende por completo abajo",
"Sube hasta 90° sin mover los codos"
],
"mistakes": [
"Mover los hombros para empujar"
],
"easier": null,
"harder": null
},
{
"id": "press_frances",
"name": "Press francés",
"primary": "triceps",
"secondary": [],
"equipment": "Barra",
"compound": false,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Tumbado, brazos casi verticales",
"Baja la barra hacia la frente doblando solo los codos",
"Codos apuntando al techo"
],
"mistakes": [
"Abrir los codos hacia fuera"
],
"easier": null,
"harder": null
},
{
"id": "dominadas",
"name": "Dominadas",
"primary": "espalda",
"secondary": [
"biceps"
],
"equipment": "Peso corporal",
"compound": true,
"lower": false,
"bodyweight": true,
"timed": false,
"cues": [
"Empieza colgado con los brazos estirados",
"Lleva el pecho hacia la barra bajando los codos",
"Baja controlado hasta estirar del todo"
],
"mistakes": [
"Recorrido corto",
"Balanceos con las piernas"
],
"easier": "Jalón al pecho",
"harder": "Dominadas con lastre"
},
{
"id": "jalon",
"name": "Jalón al pecho",
"primary": "espalda",
"secondary": [
"biceps"
],
"equipment": "Polea",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Agarre algo más ancho que los hombros",
"Lleva la barra a la parte alta del pecho",
"Pecho arriba, sin echarte muy atrás"
],
"mistakes": [
"Tirar con los brazos en lugar de bajar los codos"
],
"easier": null,
"harder": "Dominadas"
},
{
"id": "remo_barra",
"name": "Remo con barra",
"primary": "espalda",
"secondary": [
"biceps",
"isquios"
],
"equipment": "Barra",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Torso inclinado unos 45°, espalda neutra",
"Lleva la barra hacia el ombligo",
"Aprieta las escápulas arriba"
],
"mistakes": [
"Levantar el torso para mover más peso"
],
"easier": "Remo con mancuerna a una mano",
"harder": null
},
{
"id": "remo_mancuerna",
"name": "Remo con mancuerna a una mano",
"primary": "espalda",
"secondary": [
"biceps"
],
"equipment": "Mancuernas",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Mano y rodilla apoyadas en un banco",
"Lleva la mancuerna hacia la cadera",
"Sin girar el tronco"
],
"mistakes": [
"Rotar el torso para subir más"
],
"easier": null,
"harder": null
},
{
"id": "remo_polea",
"name": "Remo en polea baja sentado",
"primary": "espalda",
"secondary": [
"biceps"
],
"equipment": "Polea",
"compound": true,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Torso quieto y erguido",
"Lleva el agarre al abdomen juntando escápulas",
"Deja que los hombros se adelanten al volver"
],
"mistakes": [
"Balancear el torso adelante y atrás"
],
"easier": null,
"harder": null
},
{
"id": "face_pull",
"name": "Face pull",
"primary": "hombros",
"secondary": [
"espalda"
],
"equipment": "Polea",
"compound": false,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Polea a la altura de la cara, agarre con cuerda",
"Tira hacia la frente separando las manos",
"Codos altos al final"
],
"mistakes": [
"Usar demasiado peso y tirar con la espalda baja"
],
"easier": null,
"harder": null
},
{
"id": "curl_barra",
"name": "Curl con barra",
"primary": "biceps",
"secondary": [],
"equipment": "Barra",
"compound": false,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Codos fijos a los costados",
"Sube sin balancear el cuerpo",
"Baja hasta estirar del todo"
],
"mistakes": [
"Impulso con la cadera"
],
"easier": null,
"harder": null
},
{
"id": "curl_martillo",
"name": "Curl martillo",
"primary": "biceps",
"secondary": [],
"equipment": "Mancuernas",
"compound": false,
"lower": false,
"bodyweight": false,
"timed": false,
"cues": [
"Palmas mirándose entre sí",
"Codos fijos",
"Baja controlado"
],
"mistakes": [
"Subir los codos al final"
],
"easier": null,
"harder": null
},
{
"id": "rueda",
"name": "Rueda abdominal",
"primary": "core",
"secondary": [],
"equipment": "Rueda",
"compound": false,
"lower": false,
"bodyweight": true,
"timed": false,
"cues": [
"Empieza de rodillas, abdomen apretado",
"Avanza sin que la zona lumbar se hunda",
"Vuelve tirando con el abdomen, no con los brazos"
],
"mistakes": [
"Arquear la espalda al estirarte"
],
"easier": null,
"harder": null
},
{
"id": "elev_piernas",
"name": "Elevación de piernas colgado",
"primary": "core",
"secondary": [],
"equipment": "Barra fija",
"compound": false,
"lower": false,
"bodyweight": true,
"timed": false,
"cues": [
"Cuelga con los hombros activos",
"Sube las piernas enrollando la pelvis",
"Baja sin balancearte"
],
"mistakes": [
"Usar el balanceo para subir"
],
"easier": "Elevación de rodillas colgado",
"harder": null
},
{
"id": "plancha",
"name": "Plancha",
"primary": "core",
"secondary": [],
"equipment": "Peso corporal",
"compound": false,
"lower": false,
"bodyweight": true,
"timed": true,
"cues": [
"Antebrazos bajo los hombros",
"Glúteos y abdomen apretados",
"Cuerpo en línea recta"
],
"mistakes": [
"Cadera demasiado alta o hundida"
],
"easier": null,
"harder": null
}
];
const PLANS = [
{
"id": "tp4",
"name": "Torso / pierna · 4 días",
"summary": "Cada grupo muscular 2 veces por semana. El más completo para ganar fuerza y músculo.",
"days": [
{
"name": "Torso A",
"items": [
{
"ex": "press_banca",
"sets": 3,
"min": 5,
"max": 8
},
{
"ex": "remo_barra",
"sets": 3,
"min": 6,
"max": 10
},
{
"ex": "press_militar",
"sets": 3,
"min": 6,
"max": 10
},
{
"ex": "jalon",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "laterales",
"sets": 3,
"min": 12,
"max": 15
},
{
"ex": "curl_barra",
"sets": 2,
"min": 8,
"max": 12
},
{
"ex": "ext_triceps",
"sets": 2,
"min": 10,
"max": 15
}
]
},
{
"name": "Pierna A",
"items": [
{
"ex": "sentadilla",
"sets": 3,
"min": 5,
"max": 8
},
{
"ex": "pm_rumano",
"sets": 3,
"min": 6,
"max": 10
},
{
"ex": "prensa",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "curl_femoral",
"sets": 3,
"min": 10,
"max": 15
},
{
"ex": "gemelos",
"sets": 3,
"min": 10,
"max": 15
},
{
"ex": "rueda",
"sets": 3,
"min": 8,
"max": 12
}
]
},
{
"name": "Torso B",
"items": [
{
"ex": "press_inclinado",
"sets": 3,
"min": 6,
"max": 10
},
{
"ex": "dominadas",
"sets": 3,
"min": 5,
"max": 10
},
{
"ex": "press_hombro_db",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "remo_polea",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "aperturas_polea",
"sets": 2,
"min": 10,
"max": 15
},
{
"ex": "face_pull",
"sets": 2,
"min": 12,
"max": 15
},
{
"ex": "curl_martillo",
"sets": 2,
"min": 10,
"max": 12
},
{
"ex": "press_frances",
"sets": 2,
"min": 8,
"max": 12
}
]
},
{
"name": "Pierna B",
"items": [
{
"ex": "pm_convencional",
"sets": 3,
"min": 3,
"max": 6,
"rest": 180
},
{
"ex": "bulgara",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "hip_thrust",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "ext_cuadriceps",
"sets": 3,
"min": 10,
"max": 15
},
{
"ex": "curl_femoral",
"sets": 2,
"min": 10,
"max": 15
},
{
"ex": "gemelos",
"sets": 3,
"min": 10,
"max": 15
},
{
"ex": "elev_piernas",
"sets": 3,
"min": 8,
"max": 15
}
]
}
]
},
{
"id": "fb3",
"name": "Cuerpo completo · 3 días",
"summary": "Tres sesiones de cuerpo entero. Ideal si no puedes entrenar más de 3 días.",
"days": [
{
"name": "Día A",
"items": [
{
"ex": "sentadilla",
"sets": 3,
"min": 5,
"max": 8
},
{
"ex": "press_banca",
"sets": 3,
"min": 5,
"max": 8
},
{
"ex": "remo_barra",
"sets": 3,
"min": 6,
"max": 10
},
{
"ex": "pm_rumano",
"sets": 2,
"min": 8,
"max": 10
},
{
"ex": "laterales",
"sets": 2,
"min": 12,
"max": 15
},
{
"ex": "curl_barra",
"sets": 2,
"min": 8,
"max": 12
}
]
},
{
"name": "Día B",
"items": [
{
"ex": "pm_convencional",
"sets": 3,
"min": 3,
"max": 6,
"rest": 180
},
{
"ex": "press_militar",
"sets": 3,
"min": 6,
"max": 10
},
{
"ex": "dominadas",
"sets": 3,
"min": 5,
"max": 10
},
{
"ex": "bulgara",
"sets": 2,
"min": 8,
"max": 12
},
{
"ex": "ext_triceps",
"sets": 2,
"min": 10,
"max": 15
},
{
"ex": "rueda",
"sets": 2,
"min": 8,
"max": 12
}
]
},
{
"name": "Día C",
"items": [
{
"ex": "prensa",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "press_inclinado",
"sets": 3,
"min": 6,
"max": 10
},
{
"ex": "jalon",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "hip_thrust",
"sets": 3,
"min": 8,
"max": 12
},
{
"ex": "face_pull",
"sets": 2,
"min": 12,
"max": 15
},
{
"ex": "curl_martillo",
"sets": 2,
"min": 10,
"max": 12
}
]
}
]
}
];
