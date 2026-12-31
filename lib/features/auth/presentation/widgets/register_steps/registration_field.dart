import 'package:flutter/widgets.dart';

/// Keep format errors local to registration and show them after focus leaves.
Widget registrationField(Widget Function(bool editing) buildField) {
  return Focus(
    canRequestFocus: false,
    child: Builder(
      builder: (context) => buildField(Focus.of(context).hasFocus),
    ),
  );
}
