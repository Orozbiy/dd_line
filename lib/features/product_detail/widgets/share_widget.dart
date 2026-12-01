// ══════════════════════════════════════════════════════
// БӨЛҮШҮҮ — системанын чыныгы "Share" терезеси
//
// Жасалма (өзүбүз тарткан) тизме эмес — Android/iOS'тун өзүнүн бөлүшүү
// менюсу ачылат: WhatsApp, Telegram, Instagram, SMS ж.б. — телефонда
// орнотулган бардык тиркемелер. Товардын сүрөтү + аты + баасы + шилтеме.
// ══════════════════════════════════════════════════════
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/app_localizations.dart';
import '../../../data/models/product_model.dart';

class ShareWidget {
  static const String _webBase = 'https://dd-online-web.web.app/product';
  static const String _playStore =
      'https://play.google.com/store/apps/details?id=com.ddonline.app';
  static const String _appStore = 'https://apps.apple.com/kg/app/dd-online/id6830260768?l=ru';

  static Future<void> show(BuildContext context, ProductModel product) async {
    final webUrl = '$_webBase/${product.id}';
    final isRu = Localizations.localeOf(context).languageCode == 'ru';
    final text = '🛍 ${product.name}\n'
        '💰 ${product.priceFormatted}\n\n'
        '📲 ${isRu ? 'Скачать приложение DD Online:' : 'DD Online тиркемесин жүктөп алуу:'}\n'
        'Android: $_playStore\n'
        'iPhone: $_appStore\n\n'
        '👉 ${isRu ? 'Открыть товар в приложении:' : 'Товарды тиркемеден ачуу:'}\n'
        '$webUrl';

    // Бөлүшүү аймагы (iPad үчүн керек)
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box != null ? box.localToGlobal(Offset.zero) & box.size : null;

    // Веб: сүрөт файлы жок, текст гана
    if (kIsWeb) {
      await Share.share(text, subject: product.name);
      return;
    }

    final loc = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(
      content: Text(loc.locale.languageCode == 'ru'
          ? 'Подготовка изображения...'
          : 'Сүрөт даярдалып жатат...'),
      duration: const Duration(seconds: 2),
    ));

    final file = await _prepareImage(product);
    messenger?.hideCurrentSnackBar();

    if (file != null) {
      try {
        await Share.shareXFiles(
          [XFile(file.path, mimeType: 'image/jpeg', name: 'product.jpg')],
          text: text,
          subject: product.name,
          sharePositionOrigin: origin,
        );
        return;
      } catch (e) {
        debugPrint('SHARE image error: $e');
      }
    }

    // Сүрөт даярдалбаса — текст менен гана бөлүшөбүз
    await Share.share(text, subject: product.name, sharePositionOrigin: origin);
  }

  /// Товардын 1-сүрөтүн JPG файл катары даярдайт.
  static Future<File?> _prepareImage(ProductModel product) async {
    final raw = product.imageUrl.isNotEmpty
        ? product.imageUrl
        : (product.images.isNotEmpty ? product.images.first : '');
    if (raw.isEmpty) {
      debugPrint('SHARE: сүрөт URL бош');
      return null;
    }

    // Cloudinary болсо — так JPG, 1080px (webp/avif болуп калбасын)
    final url = (raw.contains('res.cloudinary.com') && raw.contains('/upload/'))
        ? raw.replaceFirst('/upload/', '/upload/w_1080,q_auto,f_jpg/')
        : raw;

    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/share_${product.id}.jpg');

    // 1) Түз жүктөө
    try {
      final res =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        await out.writeAsBytes(res.bodyBytes, flush: true);
        return out;
      }
      debugPrint('SHARE: http ${res.statusCode} → $url');
    } catch (e) {
      debugPrint('SHARE http error: $e');
    }

    // 2) Кэштен (тиркемеде көрсөтүлгөн сүрөт бар болсо)
    try {
      final cached = await DefaultCacheManager().getSingleFile(raw);
      await cached.copy(out.path);
      return out;
    } catch (e) {
      debugPrint('SHARE cache error: $e');
    }
    return null;
  }
}
