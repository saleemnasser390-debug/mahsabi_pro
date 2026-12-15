import 'package:flutter/material.dart';

class AppTheme {
  // الهوية العامة: داكن أنيق + ذهبي
  static const Color bgDark = Color(0xFF0A0A0C);
  static const Color panelDark = Color(0xFF141417);
  static const Color cardDark = Color(0xFF1C1C21);
  static const Color goldPrimary = Color(0xFFE5C158);
  static const Color goldDeep = Color(0xFFB88A28);

  // ألوان الأقسام والعمليات لمنع اللبس البصري
  static const Color salesEmerald = Color(0xFF10B981);      // المبيعات: أخضر زمردي
  static const Color salesEmeraldDark = Color(0xFF065F46);
  static const Color purchasesBlue = Color(0xFF2563EB);     // المشتريات: أزرق ملكي
  static const Color purchasesBlueDark = Color(0xFF1E3A8A);
  static const Color receiptTeal = Color(0xFF059669);       // سند قبض: أخضر تحصيل
  static const Color paymentCrimson = Color(0xFFE11D48);    // سند صرف: قرمزي
  static const Color maintenanceAmber = Color(0xFFF59E0B);  // الصيانة: كهرماني دافئ
  static const Color accountsGold = Color(0xFFE5C158);      // الحسابات: ذهبي

  static ThemeData get darkTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: goldPrimary,
          brightness: Brightness.dark,
          primary: goldPrimary,
          secondary: salesEmerald,
          surface: bgDark,
        ),
        scaffoldBackgroundColor: bgDark,
        cardTheme: const CardThemeData(
          elevation: 0,
          color: cardDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(18)),
            side: BorderSide(color: Colors.white10),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bgDark,
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
          iconTheme: IconThemeData(color: Colors.white),
        ),
      );
}
