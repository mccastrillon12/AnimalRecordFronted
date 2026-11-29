String transferStatusLabel(String status) => switch (status) {
  'PENDING' => 'Pendiente',
  'PROCESSING' => 'Traspaso en curso',
  'ACCEPTED' => 'Aceptado',
  'PARTIALLY_ACCEPTED' => 'Aceptado parcialmente',
  'REJECTED' => 'Rechazado',
  'EXPIRED' => 'El tiempo de la transferencia expiró',
  _ => status,
};
