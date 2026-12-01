import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// ---------------------------------------------------------------------------
/// Card designs (shared by wallets and savings goals)
/// ---------------------------------------------------------------------------
class CardDesign {
  final String key;
  final String label;
  final Color base;
  final Color accent;
  final Color textColor;
  final Color swatch; // colour used for small chips elsewhere in the app

  const CardDesign(
      this.key, this.label, this.base, this.accent, this.textColor, this.swatch);
}

const List<CardDesign> cardDesigns = [
  CardDesign('obsidian', 'Obsidian', Color(0xFF161618), Color(0xFF161618),
      Colors.white, Color(0xFF424242)),
  CardDesign('rose', 'Rose', Color(0xFF161618), Color(0xFFE79AB0),
      Colors.white, Color(0xFFE79AB0)),
  CardDesign('silver', 'Silver', Color(0xFFF4F4F6), Color(0xFFC4C4CC),
      Color(0xFF1C1C1E), Color(0xFF9E9EA6)),
  CardDesign('ocean', 'Ocean', Color(0xFF161618), Color(0xFF2F6BFF),
      Colors.white, Color(0xFF2F6BFF)),
  CardDesign('forest', 'Forest', Color(0xFF161618), Color(0xFF1B9E62),
      Colors.white, Color(0xFF1B9E62)),
  CardDesign('brand', 'SmartCermat', Color(0xFF00796B), Color(0xFF004D40),
      Colors.white, Color(0xFF00796B)),
];

CardDesign designByKey(String? key) => cardDesigns.firstWhere(
      (d) => d.key == key,
      orElse: () => cardDesigns.first,
    );

/// ---------------------------------------------------------------------------
/// Malaysian banks and e-wallets. Brand colours are approximate and the badge
/// shows initials, not the real logo.
/// ---------------------------------------------------------------------------
class BankInfo {
  final String key;
  final String name;
  final String initials;
  final String type; // 'bank' or 'ewallet'
  final Color color;
  final Color fg;
  const BankInfo(this.key, this.name, this.initials, this.type, this.color, this.fg);
}

const List<BankInfo> bankList = [
  BankInfo('maybank', 'Maybank', 'M', 'bank', Color(0xFFFFC72C), Color(0xFF1C1C1E)),
  BankInfo('cimb', 'CIMB', 'C', 'bank', Color(0xFFC8102E), Colors.white),
  BankInfo('public', 'Public Bank', 'PB', 'bank', Color(0xFFE31837), Colors.white),
  BankInfo('rhb', 'RHB', 'R', 'bank', Color(0xFF0072BC), Colors.white),
  BankInfo('bankislam', 'Bank Islam', 'BI', 'bank', Color(0xFF0B5FA5), Colors.white),
  BankInfo('bsn', 'BSN', 'B', 'bank', Color(0xFF00529B), Colors.white),
  BankInfo('ambank', 'AmBank', 'Am', 'bank', Color(0xFFB71C1C), Colors.white),
  BankInfo('hlb', 'Hong Leong', 'HL', 'bank', Color(0xFF00338D), Colors.white),
  BankInfo('tng', "Touch 'n Go", 'TNG', 'ewallet', Color(0xFF005ABB), Colors.white),
  BankInfo('grabpay', 'GrabPay', 'G', 'ewallet', Color(0xFF00B14F), Colors.white),
  BankInfo('shopeepay', 'ShopeePay', 'S', 'ewallet', Color(0xFFEE4D2D), Colors.white),
  BankInfo('boost', 'Boost', 'Bo', 'ewallet', Color(0xFFE5173F), Colors.white),
  BankInfo('bigpay', 'BigPay', 'Bi', 'ewallet', Color(0xFF1F2937), Colors.white),
];

BankInfo? bankByKey(String? key) {
  if (key == null) return null;
  for (final b in bankList) {
    if (b.key == key) return b;
  }
  return null;
}

/// Pick an image from the gallery and copy it into the app's own storage so it
/// still works if the original photo is deleted. Returns the saved path.
Future<String?> pickCardImage() async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1600,
    imageQuality: 85,
  );
  if (picked == null) return null;
  final dir = await getApplicationDocumentsDirectory();
  final cardsDir = Directory(p.join(dir.path, 'card_images'));
  if (!await cardsDir.exists()) {
    await cardsDir.create(recursive: true);
  }
  final dest = p.join(
    cardsDir.path,
    'card_${DateTime.now().millisecondsSinceEpoch}${p.extension(picked.path)}',
  );
  await File(picked.path).copy(dest);
  return dest;
}

/// ---------------------------------------------------------------------------
/// Bank badge
/// ---------------------------------------------------------------------------
class BankBadge extends StatelessWidget {
  final BankInfo bank;
  final double size;
  const BankBadge({super.key, required this.bank, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bank.color,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Text(
        bank.initials,
        style: TextStyle(
          color: bank.fg,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
        ),
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// The card itself (used for wallets, the setup preview and savings goals)
/// ---------------------------------------------------------------------------
class WalletCardView extends StatelessWidget {
  final String title;
  final String subtitle;
  final String bigText;
  final String? bankKey;
  final IconData icon;
  final String designKey;
  final String? imagePath;
  final Widget? trailing;
  final Widget? footer;
  final double height;

  const WalletCardView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.bigText,
    required this.icon,
    this.bankKey,
    this.designKey = 'obsidian',
    this.imagePath,
    this.trailing,
    this.footer,
    this.height = 180,
  });

  static bool _hasImage(String designKey, String? imagePath) =>
      designKey == 'custom' &&
      imagePath != null &&
      File(imagePath).existsSync();

  /// Text/icon colour that is readable on this card.
  static Color fgFor(String designKey, String? imagePath) =>
      _hasImage(designKey, imagePath)
          ? Colors.white
          : designByKey(designKey).textColor;

  @override
  Widget build(BuildContext context) {
    final useImage = _hasImage(designKey, imagePath);
    final d = designByKey(designKey);
    final fg = fgFor(designKey, imagePath);

    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: useImage
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [d.base, d.base, d.accent],
                stops: const [0.0, 0.55, 1.0],
              ),
        image: useImage
            ? DecorationImage(
                image: FileImage(File(imagePath!)),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  Colors.black.withValues(alpha: 0.35),
                  BlendMode.darken,
                ),
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _badge(fg),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg.withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              bigText,
              style: TextStyle(
                color: fg,
                fontSize: 34,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (footer != null) ...[
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );
  }

  Widget _badge(Color fg) {
    final bank = bankByKey(bankKey);
    if (bank != null) return BankBadge(bank: bank, size: 40);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: fg, size: 22),
    );
  }
}

/// ---------------------------------------------------------------------------
/// Row of design swatches plus an "upload from gallery" tile
/// ---------------------------------------------------------------------------
class CardDesignPicker extends StatelessWidget {
  final String designKey;
  final String? imagePath;
  final ValueChanged<String> onSelectDesign;
  final VoidCallback onPickImage;

  const CardDesignPicker({
    super.key,
    required this.designKey,
    required this.imagePath,
    required this.onSelectDesign,
    required this.onPickImage,
  });

  @override
  Widget build(BuildContext context) {
    final label =
        designKey == 'custom' ? 'Your photo' : designByKey(designKey).label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Card design', style: TextStyle(color: Colors.grey.shade600)),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final d in cardDesigns) _swatch(d),
              _galleryTile(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _check() => const Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: EdgeInsets.all(4),
          child: CircleAvatar(
            radius: 9,
            backgroundColor: Colors.black,
            child: Icon(Icons.check, size: 12, color: Colors.white),
          ),
        ),
      );

  Widget _swatch(CardDesign d) {
    final selected = designKey == d.key;
    return GestureDetector(
      onTap: () => onSelectDesign(d.key),
      child: Container(
        width: 84,
        height: 56,
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [d.base, d.base, d.accent],
            stops: const [0.0, 0.55, 1.0],
          ),
          border: Border.all(
            color: selected ? Colors.black : Colors.grey.shade300,
            width: selected ? 2 : 1,
          ),
        ),
        child: selected ? _check() : null,
      ),
    );
  }

  Widget _galleryTile() {
    final hasImg = designKey == 'custom' &&
        imagePath != null &&
        File(imagePath!).existsSync();
    return GestureDetector(
      onTap: onPickImage,
      child: Container(
        width: 84,
        height: 56,
        decoration: BoxDecoration(
          color: const Color(0xFFF3F3F3),
          borderRadius: BorderRadius.circular(12),
          image: hasImg
              ? DecorationImage(
                  image: FileImage(File(imagePath!)),
                  fit: BoxFit.cover,
                )
              : null,
          border: Border.all(
            color: hasImg ? Colors.black : Colors.grey.shade300,
            width: hasImg ? 2 : 1,
          ),
        ),
        child: hasImg
            ? _check()
            : const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate_outlined, size: 20),
                  SizedBox(height: 2),
                  Text('Gallery', style: TextStyle(fontSize: 10)),
                ],
              ),
      ),
    );
  }
}