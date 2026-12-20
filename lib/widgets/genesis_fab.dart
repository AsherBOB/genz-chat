import 'package:flutter/material.dart';
import '../screens/genesis_web_screen.dart';

class GenesisFab extends StatefulWidget {
  const GenesisFab({super.key});

  @override
  State<GenesisFab> createState() => _GenesisFabState();
}

class _GenesisFabState extends State<GenesisFab> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _glowBlur;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _glowBlur = Tween<double>(begin: 6.0, end: 20.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'GENESIS AI',
      button: true,
      child: GestureDetector(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const GenesisWebScreen()),
          );
        },
        child: AnimatedBuilder(
          animation: _glowBlur,
          builder: (context, _) {
            return Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const SweepGradient(
                  colors: [
                    Color(0xFF38BDF8), // cyan
                    Color(0xFF6366F1), // indigo
                    Color(0xFFA855F7), // purple
                    Color(0xFF22D3EE), // aqua
                    Color(0xFF38BDF8),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF38BDF8).withOpacity(0.45),
                    blurRadius: _glowBlur.value,
                    spreadRadius: 1.0,
                  ),
                ],
              ),
              padding: const EdgeInsets.all(3),
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF0B1020),
                ),
                child: const Center(
                  child: Icon(
                    Icons.auto_awesome,
                    color: Color(0xFF38BDF8),
                    size: 22,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
