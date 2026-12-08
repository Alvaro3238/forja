// Plantillas de plan orientadas a fuerza e hipertrofia.
// Basadas en el posicionamiento del ACSM de 2026: todos los grandes grupos
// musculares 2 o más veces por semana, cargas pesadas (~80 % 1RM, 2–3 series)
// en los básicos para fuerza y en torno a 10 series semanales por grupo para
// hipertrofia. Sin necesidad de llegar al fallo: se trabaja con 1–3
// repeticiones en reserva (RIR).

import 'exercises.dart';

class PlanItem {
  const PlanItem(this.exerciseId, this.sets, this.repMin, this.repMax,
      {this.restSec});

  final String exerciseId;
  final int sets;
  final int repMin;
  final int repMax;
  final int? restSec;

  Exercise get exercise => exerciseFor(exerciseId);

  /// Descanso: más largo en los multiarticulares pesados.
  int get rest => restSec ?? (exercise.compound ? 150 : 90);
}

class PlanDay {
  const PlanDay(this.name, this.items);
  final String name;
  final List<PlanItem> items;
}

class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.summary,
    required this.days,
  });

  final String id;
  final String name;
  final String summary;
  final List<PlanDay> days;
}

const List<Plan> plans = [
  Plan(
    id: 'tp4',
    name: 'Torso / pierna · 4 días',
    summary: 'Cada grupo muscular 2 veces por semana. '
        'El más completo para ganar fuerza y músculo.',
    days: [
      PlanDay('Torso A', [
        PlanItem('press_banca', 3, 5, 8),
        PlanItem('remo_barra', 3, 6, 10),
        PlanItem('press_militar', 3, 6, 10),
        PlanItem('jalon', 3, 8, 12),
        PlanItem('laterales', 3, 12, 15),
        PlanItem('curl_barra', 2, 8, 12),
        PlanItem('ext_triceps', 2, 10, 15),
      ]),
      PlanDay('Pierna A', [
        PlanItem('sentadilla', 3, 5, 8),
        PlanItem('pm_rumano', 3, 6, 10),
        PlanItem('prensa', 3, 8, 12),
        PlanItem('curl_femoral', 3, 10, 15),
        PlanItem('gemelos', 3, 10, 15),
        PlanItem('rueda', 3, 8, 12),
      ]),
      PlanDay('Torso B', [
        PlanItem('press_inclinado', 3, 6, 10),
        PlanItem('dominadas', 3, 5, 10),
        PlanItem('press_hombro_db', 3, 8, 12),
        PlanItem('remo_polea', 3, 8, 12),
        PlanItem('aperturas_polea', 2, 10, 15),
        PlanItem('face_pull', 2, 12, 15),
        PlanItem('curl_martillo', 2, 10, 12),
        PlanItem('press_frances', 2, 8, 12),
      ]),
      PlanDay('Pierna B', [
        PlanItem('pm_convencional', 3, 3, 6, restSec: 180),
        PlanItem('bulgara', 3, 8, 12),
        PlanItem('hip_thrust', 3, 8, 12),
        PlanItem('ext_cuadriceps', 3, 10, 15),
        PlanItem('curl_femoral', 2, 10, 15),
        PlanItem('gemelos', 3, 10, 15),
        PlanItem('elev_piernas', 3, 8, 15),
      ]),
    ],
  ),
  Plan(
    id: 'fb3',
    name: 'Cuerpo completo · 3 días',
    summary: 'Tres sesiones de cuerpo entero. '
        'Ideal si no puedes entrenar más de 3 días.',
    days: [
      PlanDay('Día A', [
        PlanItem('sentadilla', 3, 5, 8),
        PlanItem('press_banca', 3, 5, 8),
        PlanItem('remo_barra', 3, 6, 10),
        PlanItem('pm_rumano', 2, 8, 10),
        PlanItem('laterales', 2, 12, 15),
        PlanItem('curl_barra', 2, 8, 12),
      ]),
      PlanDay('Día B', [
        PlanItem('pm_convencional', 3, 3, 6, restSec: 180),
        PlanItem('press_militar', 3, 6, 10),
        PlanItem('dominadas', 3, 5, 10),
        PlanItem('bulgara', 2, 8, 12),
        PlanItem('ext_triceps', 2, 10, 15),
        PlanItem('rueda', 2, 8, 12),
      ]),
      PlanDay('Día C', [
        PlanItem('prensa', 3, 8, 12),
        PlanItem('press_inclinado', 3, 6, 10),
        PlanItem('jalon', 3, 8, 12),
        PlanItem('hip_thrust', 3, 8, 12),
        PlanItem('face_pull', 2, 12, 15),
        PlanItem('curl_martillo', 2, 10, 12),
      ]),
    ],
  ),
];

Plan planFor(String id) =>
    plans.firstWhere((p) => p.id == id, orElse: () => plans.first);

/// Objetivo semanal de series por grupo muscular (hipertrofia, ACSM 2026).
const int weeklySetGoal = 10;
