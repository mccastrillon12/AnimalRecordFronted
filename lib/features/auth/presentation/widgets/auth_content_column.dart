import 'package:animal_record/core/widgets/layout/compact_height.dart';
import 'package:flutter/material.dart';

/// Authentication steps without their own list or scroll controller.
class AuthContentColumn extends StatelessWidget {
  const AuthContentColumn({
    super.key,
    required this.children,
    this.mainAxisAlignment = MainAxisAlignment.start,
  });

  final List<Widget> children;
  final MainAxisAlignment mainAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisAlignment: mainAxisAlignment,
      children: children,
    );
    if (!hasCompactHeight(context)) return content;
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: IntrinsicHeight(child: content),
    );
  }
}
