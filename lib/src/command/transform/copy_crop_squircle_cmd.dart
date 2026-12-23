import '../../transform/copy_crop_squircle.dart';
import '../command.dart';

class CopyCropSquircleCmd extends Command {
  int? size;
  int? centerX;
  int? centerY;
  num exponent;
  bool antialias;

  CopyCropSquircleCmd(Command? input,
      {this.size,
      this.centerX,
      this.centerY,
      this.exponent = 5,
      this.antialias = true})
      : super(input);

  @override
  Future<void> executeCommand() async {
    final img = await input?.getImage();
    outputImage = img != null
        ? copyCropSquircle(img,
            size: size,
            centerX: centerX,
            centerY: centerY,
            exponent: exponent,
            antialias: antialias)
        : null;
  }
}
