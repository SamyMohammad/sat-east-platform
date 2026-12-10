import 'package:flutter/widgets.dart';

/// An engine that draws its own video surface (native platforms), instead of
/// a registered web platform view.
// ignore: one_member_abstracts, a seam the cubit and screen depend on.
abstract interface class SurfaceVideoEngine {
  Widget buildSurface(BuildContext context);
}
