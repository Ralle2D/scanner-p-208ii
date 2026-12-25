import Foundation

/// Sprache der Oberfläche: Deutsch auf deutschen Macs, sonst Englisch.
let isGerman = Bundle.main.preferredLocalizations.first?.hasPrefix("de") ?? false

/// Text in der Sprache der Oberfläche
func t(_ de: String, _ en: String) -> String { isGerman ? de : en }

func pageCount(_ n: Int) -> String { n == 1 ? t("1 Seite", "1 page") : t("\(n) Seiten", "\(n) pages") }
