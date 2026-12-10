import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:memex/data/services/avatar_media_service.dart';

/// Phone build: cached-file avatar flow (download → local SVG → render).
class AvatarFileBody extends StatelessWidget {
  final String seed;
  final double size;
  final Color? backgroundColor;
  final Future<File?>? fileFuture;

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

  Widget _loadingIndicator() {
    return Container(
      width: size,
      height: size,
      color: backgroundColor ?? const Color(0xFFEEF2FF),
      child: Center(
        child: SizedBox(
          width: size * 0.3,
          height: size * 0.3,
          child: const CircularProgressIndicator(
            strokeWidth: 2,
            color: Color(0xFF5B6CFF),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: fileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _loadingIndicator();
        }

        if (snapshot.hasData && snapshot.data!.existsSync()) {
          try {
            return SvgPicture.file(
              snapshot.data!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _placeholder(),
            );
          } catch (_) {
            return _placeholder();
          }
        }
        return _placeholder();
      },
    );
  }
}
