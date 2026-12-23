import '../../color/channel.dart';
import '../../filter/barrel_distortion.dart';
import '../../image/interpolation.dart';
import '../command.dart';

class BarrelDistortionCmd extends Command {
  num k1;
  num k2;
  num zoom;
  num? centerX;
  num? centerY;
  Interpolation interpolation;
  Command? mask;
  Channel maskChannel;
  bool linearBlend;

  BarrelDistortionCmd(Command? input,
      {this.k1 = 0.2,
      this.k2 = 0,
      this.zoom = 1,
      this.centerX,
      this.centerY,
      this.interpolation = Interpolation.nearest,
      this.mask,
      this.maskChannel = Channel.luminance,
      this.linearBlend = false})
      : super(input);

  @override
  Future<void> executeCommand() async {
    final img = await input?.getImage();
    final maskImg = await mask?.getImage();
    outputImage = img != null
        ? barrelDistortion(img,
            k1: k1,
            k2: k2,
            zoom: zoom,
            centerX: centerX,
            centerY: centerY,
            interpolation: interpolation,
            mask: maskImg,
            maskChannel: maskChannel,
            linearBlend: linearBlend)
        : null;
  }
}
