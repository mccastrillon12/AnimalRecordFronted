import 'package:flutter/widgets.dart';

/// Fixed headers and actions need a shorter layout on phones in landscape.
bool hasCompactHeight(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 560;
