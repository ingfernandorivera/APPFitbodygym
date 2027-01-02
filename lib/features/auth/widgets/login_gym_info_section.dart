import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/presentation/atomic_design/atoms/glass_panel.dart';

class LoginGymInfoSection extends StatelessWidget {
  const LoginGymInfoSection({super.key});

  static const instagramUrl = 'https://www.instagram.com/fitbodygym.bernal/?hl=es';
  static const instagramHandle = '@fitbodygym.bernal';

  Future<void> _openInstagram(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(instagramUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (opened) return;
    await Clipboard.setData(const ClipboardData(text: instagramUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Enlace de Instagram copiado.')),
    );
  }

  Widget _iconBox(IconData icon) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Icon(icon, size: 18, color: const Color(0xFFFF6B80)),
    );
  }

  Widget _priceCard({
    required String title,
    required String subtitle,
    required String price,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            price,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: AppColors.brand,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(color: Colors.white.withValues(alpha: 0.12), height: 1),
        const SizedBox(height: 16),
        const Text(
          'INFORMACIÓN DEL GIMNASIO · BERNAL',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
            color: Color(0xFFFF6B80),
          ),
        ),
        const SizedBox(height: 12),
        GlassPanel(
          borderRadius: 20,
          blur: 14,
          padding: const EdgeInsets.all(16),
          gradientColors: const [Color(0x8A1A0A0D), Color(0x960D0A0B)],
          borderColor: Colors.white.withValues(alpha: 0.12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _iconBox(Icons.schedule_rounded),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Horarios',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Lunes a viernes: 5:00 a.m. a 9:00 p.m.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: AppColors.textMuted,
                          ),
                        ),
                        Text(
                          'Sábado: 6:00 a.m. a 5:00 p.m.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Divider(height: 24, color: Colors.white.withValues(alpha: 0.09)),
              Row(
                children: [
                  _iconBox(Icons.sell_outlined),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Precios y membresías',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _priceCard(
                title: 'Pase diario',
                subtitle: 'Sin inscripción ni reserva',
                price: r'$2',
              ),
              const SizedBox(height: 8),
              _priceCard(
                title: 'Membresía mensual',
                subtitle: r'Inscripción de $10 una sola vez',
                price: r'$20',
              ),
              const SizedBox(height: 12),
              const Text(
                'Ambos incluyen las tres áreas y orientación de los instructores. La membresía es válida en Bernal.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Para inscribirte, acercate a recepción. Podés pagar en efectivo o por transferencia.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassPanel(
          borderRadius: 18,
          blur: 14,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          gradientColors: const [Color(0x8A1A0A0D), Color(0x960D0A0B)],
          borderColor: Colors.white.withValues(alpha: 0.12),
          onTap: () => _openInstagram(context),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [
                      const Color(0xFFF77737).withValues(alpha: 0.85),
                      const Color(0xFFFF1838).withValues(alpha: 0.90),
                      const Color(0xFFC13584).withValues(alpha: 0.90),
                    ],
                  ),
                ),
                child: const CustomPaint(
                  painter: _InstagramGlyphPainter(),
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Instagram oficial',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      instagramHandle,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFFF6B80),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: Colors.white54,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InstagramGlyphPainter extends CustomPainter {
  const _InstagramGlyphPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.068;
    final fill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final inset = size.width * 0.22;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset),
      Radius.circular(size.width * 0.16),
    );
    canvas.drawRRect(rect, stroke);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width * 0.135,
      stroke,
    );
    canvas.drawCircle(
      Offset(size.width * 0.65, size.height * 0.35),
      size.width * 0.04,
      fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
