/// How a meditation's figure is shown: chosen once per session, from the
/// app, Inner Lands' look and the meditation's own `look.figure`.
enum StageKind {
  /// Mind Art's traced outline (also Inner Lands for a figure it doesn't know).
  outline,

  /// Inner Lands' glass body (Space and Deep Blue looks).
  glass,

  /// Inner Lands' Paper look: the dotted figure with watercolour washes.
  paper,

  /// Envision: a horizon of light, no body.
  horizon,

  /// Feelings Mandala: rings and petals, no body.
  mandala,
}

/// The stage for a meditation whose figure is [figure] (route, regions,
/// choose, horizon, mandala). Mind Art always traces its outline.
StageKind stageFor({required bool innerLands, required bool paperLook, required String? figure}) {
  if (!innerLands) return StageKind.outline;
  return switch (figure) {
    'mandala' => StageKind.mandala,
    'horizon' => StageKind.horizon,
    'route' || 'regions' || 'choose' => paperLook ? StageKind.paper : StageKind.glass,
    _ => StageKind.outline,
  };
}
