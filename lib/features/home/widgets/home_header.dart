import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/glass_widgets.dart';

class HomeHeader extends StatelessWidget {
  final String user;
  final String role;

  const HomeHeader({super.key, required this.user, required this.role});

  @override
  Widget build(BuildContext context) {
    final firstName = user.trim().split(RegExp(r'\s+')).first;
    final dark = AppTheme.isDark(context);

    return GlassCard(
      padding: const EdgeInsets.all(22),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 620;
          final greeting = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassChip(
                    label: role,
                    color: AppTheme.primaryAmber,
                    icon: Icons.verified_user_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Welcome back, $firstName',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 24,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Here is what is happening in your warehouse today.',
                style: TextStyle(
                  color: AppTheme.textSecondary(context),
                  height: 1.45,
                ),
              ),
            ],
          );

          final banner = ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.asset(
                    'assets/icons/warehouse_banner.png',
                    fit: BoxFit.cover,
                    semanticLabel: 'Warehouse Purchasing Management',
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Colors.white.withValues(alpha: dark ? 0.22 : 0.6),
                      ),
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.25),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

          if (wide) {
            return Row(
              children: [
                Expanded(flex: 6, child: greeting),
                const SizedBox(width: 20),
                Expanded(flex: 4, child: banner),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              banner,
              const SizedBox(height: 16),
              greeting,
            ],
          );
        },
      ),
    );
  }
}
