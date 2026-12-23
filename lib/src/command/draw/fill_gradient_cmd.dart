import '../../color/channel.dart';
import '../../color/color.dart';
import '../../draw/fill_gradient.dart';
import '../command.dart';

class FillLinearGradientCmd extends Command {
  num x1;
  num y1;
  num x2;
  num y2;
  List<Color> colors;
  List<num>? stops;
  Command? mask;
  Channel maskChannel;

  FillLinearGradientCmd(Command? input,
      {required this.x1,
      required this.y1,
      required this.x2,
      required this.y2,
      required this.colors,
      this.stops,
      this.mask,
      this.maskChannel = Channel.luminance})
      : super(input);

  @override
  Future<void> executeCommand() async {
    final img = await input?.getImage();
    final maskImg = await mask?.getImage();
    outputImage = img != null
        ? fillLinearGradient(img,
            x1: x1,
            y1: y1,
            x2: x2,
            y2: y2,
            colors: colors,
            stops: stops,
            mask: maskImg,
            maskChannel: maskChannel)
        : null;
  }
}

class FillRadialGradientCmd extends Command {
  num x;
  num y;
  num radius;
  List<Color> colors;
  List<num>? stops;
  Command? mask;
  Channel maskChannel;

  FillRadialGradientCmd(Command? input,
      {required this.x,
      required this.y,
      required this.radius,
      required this.colors,
      this.stops,
      this.mask,
      this.maskChannel = Channel.luminance})
      : super(input);

  @override
  Future<void> executeCommand() async {
    final img = await input?.getImage();
    final maskImg = await mask?.getImage();
    outputImage = img != null
        ? fillRadialGradient(img,
            x: x,
            y: y,
            radius: radius,
            colors: colors,
            stops: stops,
            mask: maskImg,
            maskChannel: maskChannel)
        : null;
  }
}
