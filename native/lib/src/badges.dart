import 'package:flutter/material.dart';
import 'core.dart';

/// The badge the server says this account carries: 'gold' for the platform
/// owner, 'blue' for a verified teacher, null for none. The decision is made
/// in Postgres (badge_for) so the app only renders it.
Future<String?> myBadge() async {
  try {
    final r = await sb.rpc('my_badge');
    final s = r?.toString();
    return (s == 'gold' || s == 'blue') ? s : null;
  } catch (_) {
    return null;
  }
}

const Color kBadgeBlue = Color(0xFF1D9BF0);
const Color kBadgeGold = Color(0xFFD9A31A);

class VerifiedBadge extends StatelessWidget {
  final String kind;
  final double size;
  const VerifiedBadge({super.key, required this.kind, this.size = 18});

  @override
  Widget build(BuildContext context) {
    final gold = kind == 'gold';
    final c = gold ? kBadgeGold : kBadgeBlue;
    return Semantics(
      label: gold ? 'صاحب المنصة، موثّق' : 'مدرس موثّق',
      child: Icon(
        Icons.verified_rounded,
        size: size,
        color: c,
        shadows: [Shadow(color: c.withOpacity(0.35), blurRadius: 6)],
      ),
    );
  }
}
