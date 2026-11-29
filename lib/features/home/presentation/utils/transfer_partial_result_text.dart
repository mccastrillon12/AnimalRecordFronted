const recipientPartialTransferBody =
    'Consulta los animales aceptados en “Mis animales”.';

String recipientPartialTransferTitle(
  int? accepted,
  int? total,
  String? sender,
) {
  final name = sender?.trim();
  final source = name == null || name.isEmpty ? '' : ' de $name';
  return accepted != null && total != null && accepted > 0 && accepted < total
      ? 'Aceptaste [$accepted/$total] animales$source.'
      : 'Aceptaste parte de la transferencia$source.';
}
