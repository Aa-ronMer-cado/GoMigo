String formatPesoAmount(int centavos) {
  final digits = (centavos.abs() ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final decimals = (centavos.abs() % 100).toString().padLeft(2, '0');
  return '${centavos < 0 ? '−' : ''}₱$digits.$decimals';
}
