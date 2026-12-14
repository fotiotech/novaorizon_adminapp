// Small runtime for the shared EN/FR message bundles.
import "messages_generated.dart";

String normalizeLocale(String? value) {
  final locale = (value ?? "").trim().toLowerCase();
  final short = locale.length >= 2 ? locale.substring(0, 2) : "en";
  return kSupportedLocales.contains(short) ? short : "en";
}

String tr(String locale, String key, {String? fallback}) {
  return kMessages[locale]?[key] ?? kMessages["en"]?[key] ?? fallback ?? key;
}