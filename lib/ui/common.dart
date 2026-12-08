import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

bool isCupertino(BuildContext context) {
  final p = Theme.of(context).platform;
  return p == TargetPlatform.iOS || p == TargetPlatform.macOS;
}

/// Botón de diálogo con el estilo de cada plataforma.
Widget adaptiveAction(
  BuildContext context, {
  required VoidCallback onPressed,
  required String label,
  bool destructive = false,
  bool isDefault = false,
}) {
  if (isCupertino(context)) {
    return CupertinoDialogAction(
      onPressed: onPressed,
      isDestructiveAction: destructive,
      isDefaultAction: isDefault,
      child: Text(label),
    );
  }
  return TextButton(
    onPressed: onPressed,
    style: destructive
        ? TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error)
        : null,
    child: Text(label),
  );
}

/// Diálogo de confirmación nativo (Cupertino en iOS, Material en Android).
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showAdaptiveDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog.adaptive(
      title: Text(title),
      content: Text(message),
      actions: [
        adaptiveAction(ctx,
            onPressed: () => Navigator.of(ctx).pop(false), label: 'Cancelar'),
        adaptiveAction(ctx,
            onPressed: () => Navigator.of(ctx).pop(true),
            label: confirmLabel,
            destructive: destructive,
            isDefault: !destructive),
      ],
    ),
  );
  return result ?? false;
}

/// Encabezado de sección dentro de listas.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Mezcla para recargar datos cuando cambia la revisión del estado global.
/// Uso: en didChangeDependencies, `if (revisionChanged(state.revision))`.
mixin RevisionWatcher<T extends StatefulWidget> on State<T> {
  int _rev = -1;
  bool revisionChanged(int rev) {
    if (rev == _rev) return false;
    _rev = rev;
    return true;
  }
}
