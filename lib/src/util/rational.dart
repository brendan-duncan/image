/// Represents a floating-point number in rational form of [numerator]
/// and [denominator].
class Rational {
  int numerator;
  int denominator;

  Rational(this.numerator, this.denominator);

  /// Divides both terms in place by their greatest common divisor if nonzero.
  void simplify() {
    final d = numerator.gcd(denominator);
    if (d != 0) {
      numerator ~/= d;
      denominator ~/= d;
    }
  }

  /// Divides the terms and truncates toward zero. Returns zero for a zero
  /// denominator.
  int toInt() => denominator == 0 ? 0 : numerator ~/ denominator;

  /// Returns the quotient as a double or 0.0 for a zero denominator.
  double toDouble() => denominator == 0 ? 0.0 : numerator / denominator;

  @override
  bool operator ==(Object other) =>
      other is Rational &&
      numerator == other.numerator &&
      denominator == other.denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  @override
  String toString() => '$numerator/$denominator';
}
