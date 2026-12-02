// Sprache der Spieltexte: Deutsch oder Englisch (Einstellungen → Sprache).
// Texte stehen paarweise direkt im Code: L("Deutsch", "English"). Ein Sprachwechsel lädt das Spiel neu
// (vorher wird gespeichert), deshalb dürfen Texte auch schon beim Laden der Module ausgewertet werden.
// Statisches HTML (index.html): Elemente mit data-en="…" bekommen auf Englisch diesen Inhalt.
// Kommentare, Konsolenausgaben und Entwicklertexte bleiben Deutsch.
const KEY = "schattentann.lang";

export const LANG = (() => {
  try { return localStorage.getItem(KEY) === "en" ? "en" : "de"; } catch { return "de"; }
})();
export const EN = LANG === "en";

/** Text in der eingestellten Sprache */
export const L = (de, en) => (EN ? en : de);

/** Sprache speichern (wirkt nach dem Neuladen) */
export function setLang(lang) {
  try { localStorage.setItem(KEY, lang === "en" ? "en" : "de"); } catch { /* egal */ }
}

/** index.html übersetzen: data-en ersetzt den Inhalt, data-en-title den Tooltip */
export function applyHtml(root = document) {
  if (!EN) return;
  document.documentElement.lang = "en";
  root.querySelectorAll("[data-en]").forEach((e) => (e.innerHTML = e.dataset.en));
  root.querySelectorAll("[data-en-title]").forEach((e) => (e.title = e.dataset.enTitle));
}
