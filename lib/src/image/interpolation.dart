/// Interpolation method to use when resizing images.
enum Interpolation {
  /// Select the closest pixel. Fastest, lowest quality.
  nearest,

  /// Linearly blend between the neighboring pixels.
  linear,

  /// Cubic blend between the neighboring pixels. Sharper than [linear].
  cubic,

  /// Average the colors of the neighboring pixels.
  average,

  /// Blend a wide area of neighboring pixels with a Lanczos filter when
  /// resizing. Slowest, sharpest result. Other operations use [cubic].
  lanczos
}
