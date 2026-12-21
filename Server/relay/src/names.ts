// Player names (#71): free text that strangers can see in a search, so it is cleaned up,
// and the plainly offensive ones are refused.

export const MAX_NAME = 24;

/** Trimmed, single spaces, no control, invisible or direction-changing characters. */
export function cleanName(text: string): string {
  const visible = text.normalize("NFKC").replace(/[\p{C}\u115F\u1160\u3164]/gu, "").replace(/\s+/gu, " ").trim();
  return Array.from(visible).slice(0, MAX_NAME).join("").trim();
}

/** How names are compared: "José" and "jose" are the same. */
export function nameKey(name: string): string {
  return cleanName(name).normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase();
}

/** Never part of an ordinary word: refused anywhere in a word, or spelled out ("f u c k"). */
const ANYWHERE = ["fuck", "nigger", "nigga", "faggot", "bitch", "whore", "hitler", "pedophile", "paedophile", "asshole", "childporn", "hijodeputa", "arschloch", "hurensohn", "enculer", "bhenchod", "behenchod", "madarchod", "orospu", "vaffanculo"];
/** Part of ordinary words or names too (Scunthorpe, grape): refused only on their own. */
const WHOLE = ["cunt", "cunts", "shit", "slut", "sluts", "dick", "cock", "pussy", "rape", "rapist", "nazi", "nazis", "penis", "vagina", "porn", "fag", "kike", "spic", "chink", "paki", "tranny", "retard", "kkk", "puta", "puto", "maricon", "mierda", "merde", "putain", "salope", "connard", "fotze", "scheisse", "wichser", "caralho", "viado", "cazzo", "stronzo", "puttana", "chutiya", "harami", "gandu", "sharmuta", "kurwa", "сука", "блядь", "хуй", "пидор"];
const LEET: Record<string, string> = { "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", $: "s", "!": "i" };

export function isOffensive(name: string): boolean {
  const plain = nameKey(name);
  const leet = plain.replace(/[013457@$!]/g, (c) => LEET[c]);
  return [plain, leet].some((text) => {
    const words = text.split(/[^\p{L}]+/u).filter(Boolean);
    if (words.length > 2 && words.every((word) => word.length <= 2)) words.push(words.join(""));
    return words.some((word) => WHOLE.includes(word) || ANYWHERE.some((bad) => word.includes(bad)));
  });
}
