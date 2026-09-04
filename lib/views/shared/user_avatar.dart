import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';

/// A circular user avatar with an optional online indicator ring.
///
/// Shows a shimmer placeholder while the image loads and a colored
/// initial-letter fallback if [photoUrl] is empty.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.photoUrl,
    required this.displayName,
    this.isOnline = false,
    this.radius = 24,
    this.showOnlineIndicator = true,
  });

  final String photoUrl;
  final String displayName;
  final bool isOnline;
  final double radius;
  final bool showOnlineIndicator;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // ── Avatar circle ────────────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: showOnlineIndicator
                ? Border.all(
                    color: isOnline
                        ? AppTheme.successColor
                        : Colors.transparent,
                    width: 2.5,
                  )
                : null,
          ),
          child: CircleAvatar(
            radius: radius,
            backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.3),
            child: photoUrl.isNotEmpty
                ? ClipOval(
                    child: CachedNetworkImage(
                      imageUrl: photoUrl,
                      width: radius * 2,
                      height: radius * 2,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => _InitialAvatar(
                          displayName: displayName, radius: radius),
                      errorWidget: (_, __, ___) => _InitialAvatar(
                          displayName: displayName, radius: radius),
                    ),
                  )
                : _InitialAvatar(displayName: displayName, radius: radius),
          ),
        ),

        // ── Online dot indicator ─────────────────────────────────────────────
        if (showOnlineIndicator)
          Positioned(
            right: 0,
            bottom: 0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: radius * 0.5,
              height: radius * 0.5,
              decoration: BoxDecoration(
                color: isOnline ? AppTheme.successColor : AppTheme.onSurfaceMutedLight,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.surfaceLight,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fallback avatar showing the first letter of the user's display name.
class _InitialAvatar extends StatelessWidget {
  const _InitialAvatar({
    required this.displayName,
    required this.radius,
  });

  final String displayName;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initial =
        displayName.isNotEmpty ? displayName[0].toUpperCase() : '?';
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: const BoxDecoration(
        gradient: AppTheme.primaryGradient,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.75,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
