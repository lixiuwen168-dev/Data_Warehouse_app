import 'package:flutter/material.dart';

class HomeHeader extends StatelessWidget {
  final String user;
  final String role;

  const HomeHeader({super.key, required this.user, required this.role});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.asset(
                'assets/icons/warehouse_banner.png',
                fit: BoxFit.cover,
                semanticLabel: 'Warehouse Purchasing Management',
              ),
            ),
          ),
          const SizedBox(height: 16),
          _WelcomeCard(user: user, role: role),
        ],
      );
}

class _WelcomeCard extends StatelessWidget {
  final String user;
  final String role;

  const _WelcomeCard({required this.user, required this.role});

  @override
  Widget build(BuildContext context) {
    final firstName = user.trim().split(RegExp(r'\s+')).first;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF273A8A), Color(0xFF5969D8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3949AB).withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back, $firstName',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Here is what is happening in your warehouse today.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    role,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 58),
        ],
      ),
    );
  }
}
