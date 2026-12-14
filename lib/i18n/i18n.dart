// Small runtime for the shared EN/FR message bundles.
import "messages_generated.dart";

/// The active admin-app language. Updated when the signed-in user or the
/// profile/onboarding language selection changes, so pushed screens can use
/// [t] without threading a BuildContext through every widget.
String currentAdminLocale = "en";

String normalizeLocale(String? value) {
  final locale = (value ?? "").trim().toLowerCase();
  final short = locale.length >= 2 ? locale.substring(0, 2) : "en";
  return kSupportedLocales.contains(short) ? short : "en";
}

String tr(String locale, String key, {String? fallback}) {
  return kMessages[locale]?[key] ?? kMessages["en"]?[key] ?? fallback ?? key;
}

String t(String key, [String? fallback]) =>
    tr(currentAdminLocale, key, fallback: fallback);
