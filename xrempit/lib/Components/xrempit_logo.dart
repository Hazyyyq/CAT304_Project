import 'package:flutter/material.dart';

class XRempitBrandMark extends StatelessWidget {
  final double iconSize;
  final double fontSize;
  final bool lightText;
  final bool showIcon;

  const XRempitBrandMark({
    super.key,
    this.iconSize = 28,
    this.fontSize = 22,
    this.lightText = false,
    this.showIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wordmarkColor =
        lightText ? const Color(0xFFF8FAFC) : theme.colorScheme.onSurface;

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(iconSize * 0.24),
              child: Image.asset(
                'assets/icon/app_icon.png',
                width: iconSize,
                height: iconSize,
                fit: BoxFit.cover,
              ),
            ),
            SizedBox(width: iconSize * 0.32),
          ],
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
              children: [
                TextSpan(
                  text: 'X',
                  style: TextStyle(color: theme.colorScheme.primary),
                ),
                TextSpan(
                  text: 'Rempit',
                  style: TextStyle(color: wordmarkColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
