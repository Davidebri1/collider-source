import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:memex/data/services/avatar_media_service.dart';

/// Web build: no local file cache exists (dart:io is a stub), so the avatar
/// renders straight from the DiceBear URL and falls back visibly.
class AvatarFileBody extends StatelessWidget {
  final String seed;
  final double size;
  final Color? backgroundColor;
  final Future<Object?>? fileFuture;

  const AvatarFileBody({
    super.key,
    required this.seed,
    required this.size,
    this.backgroundColor,
    required this.fileFuture,
  });

  Widget _placeholder() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? const Color(0xFFEEF2FF),
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.person,
        size: size * 0.5,
        color: const Color(0xFF5B6CFF),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SvgPicture.network(
      AvatarMediaService.diceBearUrl(seed),
      width: size,
      height: size,
      fit: BoxFit.cover,
      placeholderBuilder: (_) => _placeholder(),
    );
  }
}
