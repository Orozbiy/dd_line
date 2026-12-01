// lib/core/utils/auth_guard.dart
// ── Конок режими: кирүү талап кылынган аракеттерде Welcome экранын ачат ──

import 'package:flutter/material.dart';
import '../supabase_client.dart';
import '../../features/auth/screens/welcome_screen.dart';

/// Колдонуучу кирип алганбы?
bool get isLoggedIn => supabase.auth.currentUser != null;

/// Кирген болсо `true` кайтарат.
/// Конок болсо Welcome (кирүү) экранын ачат да `false` кайтарат.
Future<bool> requireLogin(BuildContext context) async {
  if (isLoggedIn) return true;
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const WelcomeScreen()),
  );
  return false;
}
