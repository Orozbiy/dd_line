// ══════════════════════════════════════════════════════
// ЧАЛУУ РЕЖИМИ — сатуучу кардарлар ага кандай чалышын тандайт
//
//  • direct  — кардар чат экранындагы баскыч менен түз чалат (демейки)
//  • request — кардар өтүнүч (запрос) жиберет, сатуучу кабыл алганда чалуу болот
//
// Тандоо profiles.call_mode талаасына сакталат.
// ══════════════════════════════════════════════════════
import 'package:flutter/material.dart';
import '../../../config/theme/app_colors.dart';
import '../../../config/theme/app_text_styles.dart';
import '../../../core/app_localizations.dart';
import '../../../core/supabase_client.dart';

class CallModeSheet extends StatefulWidget {
  final String sellerUid;
  final String initialMode; // 'direct' | 'request'

  const CallModeSheet({
    super.key,
    required this.sellerUid,
    required this.initialMode,
  });

  /// Режимдин тексттери (меню сабтитри үчүн да колдонулат)
  static String modeTitle(String mode, bool ru) {
    if (mode == 'request') {
      return ru ? 'По запросу' : 'Өтүнүч менен';
    }
    return ru ? 'Прямой звонок' : 'Түз чалуу';
  }

  @override
  State<CallModeSheet> createState() => _CallModeSheetState();
}

class _CallModeSheetState extends State<CallModeSheet> {
  late String _mode;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode == 'request' ? 'request' : 'direct';
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final ru = AppLocalizations.of(context).locale.languageCode == 'ru';
    try {
      await supabase
          .from('profiles')
          .update({'call_mode': _mode}).eq('id', widget.sellerUid);
      if (mounted) Navigator.pop(context, _mode);
    } catch (e) {
      debugPrint('❌ call_mode сактоо ката: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ru
            ? 'Не удалось сохранить. Попробуйте ещё раз'
            : 'Сактоо мүмкүн болбоду. Кайра аракет кылыңыз'),
        backgroundColor: AppColors.error,
      ));
    }
  }

  Widget _option({
    required String value,
    required String icon,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    final selected = _mode == value;
    final titleColor = isDark ? Colors.white : AppColors.black;
    return GestureDetector(
      onTap: () => setState(() => _mode = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.12)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.primary
                : (isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : Colors.black.withValues(alpha: 0.08)),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(children: [
          Text(icon, style: const TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style:
                        AppTextStyles.labelLarge.copyWith(color: titleColor)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: AppTextStyles.labelSmall
                        .copyWith(color: AppColors.grey500, fontSize: 12)),
              ],
            ),
          ),
          Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            color: selected ? AppColors.primary : AppColors.grey400,
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final ru = loc.locale.languageCode == 'ru';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final titleColor = isDark ? Colors.white : AppColors.black;

    return Container(
      padding: EdgeInsets.fromLTRB(
          20, 16, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.grey400.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(ru ? 'Режим звонков' : 'Чалуу режими',
                style:
                    AppTextStyles.headingSmall.copyWith(color: titleColor)),
            const SizedBox(height: 6),
            Text(
              ru
                  ? 'Как покупатели смогут вам позвонить'
                  : 'Кардарлар сизге кантип чала алат',
              style: AppTextStyles.bodyMedium
                  .copyWith(color: AppColors.grey500),
            ),
            const SizedBox(height: 16),
            _option(
              value: 'direct',
              icon: '📞',
              isDark: isDark,
              title: ru ? 'Прямой звонок' : 'Түз чалуу',
              subtitle: ru
                  ? 'Покупатель звонит сразу, без запроса (по умолчанию)'
                  : 'Кардар өтүнүчсүз түз чалат (демейки)',
            ),
            _option(
              value: 'request',
              icon: '🙋',
              isDark: isDark,
              title: ru ? 'По запросу' : 'Өтүнүч менен',
              subtitle: ru
                  ? 'Покупатель отправляет запрос — вы решаете, принять ли звонок'
                  : 'Кардар өтүнүч жиберет, чалууну кабыл алуу — сиздин чечим',
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white),
                      )
                    : Text(ru ? 'Сохранить' : 'Сактоо',
                        style: AppTextStyles.headingSmall
                            .copyWith(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
