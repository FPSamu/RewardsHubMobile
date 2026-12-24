import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../data/home_card.dart';

/// The admin panel previews this exact layout (CardForm.jsx in the website).
/// Change both together.
class HomeCardView extends StatelessWidget {
  const HomeCardView({super.key, required this.card});

  final HomeCard card;

  Future<void> _open(BuildContext context) async {
    var opened = false;
    try {
      opened = await launchUrl(card.buttonUrl!,
          mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el enlace.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (card.imageUrl != null)
            CachedNetworkImage(
              imageUrl: card.imageUrl.toString(),
              imageBuilder: (_, image) => AspectRatio(
                aspectRatio: 2,
                child: Image(image: image, fit: BoxFit.cover),
              ),
              placeholder: (_, _) => const AspectRatio(
                aspectRatio: 2,
                child: ColoredBox(color: AppColors.border),
              ),
              // Without its image the card still makes sense.
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  card.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (card.text != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    card.text!,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF6B5B2E),
                    ),
                  ),
                ],
                if (card.buttonLabel != null) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => _open(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textPrimary,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(card.buttonLabel!, textAlign: TextAlign.center),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
