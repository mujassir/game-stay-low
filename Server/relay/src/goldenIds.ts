// Golden player IDs: the ones kept back for later (auctions), never given to a new player.
// A new player gets a plain ID only: 3 letters, then 3 numbers, with nothing special on
// either side (`HAF648`, shown as HAF-648). Every other ID is golden: all letters, all
// numbers, numbers first, mixed sides, and plain-shaped ones with a pattern, a word or a
// well-known number.

import { randomBytes } from "./bytes";
import { isOffensive } from "./names";

/** Player ID letters and numbers: no look-alikes (I, L, O, 0, 1). */
export const ID_LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ";
export const ID_DIGITS = "23456789";
const PLAIN_SHAPE = new RegExp(`^[${ID_LETTERS}]{3}[${ID_DIGITS}]{3}$`);

/** Letter sides nobody should be handed by chance. `isOffensive` catches more. */
const RUDE = ["ASS", "BCH", "BJS", "CUM", "DMN", "DYK", "FAG", "FAP", "FCK", "FKU", "FUC", "FUK", "FUX", "GAY", "HAG", "JAP", "JEW", "KUM", "KYS", "NAZ", "PEE", "PMS", "PUS", "SEX", "STD", "SUC", "SUK", "TTS", "VAG", "WTF", "XXX"];
/** Letter sides worth keeping. Add to the list at any time: IDs already given stay. */
const PREMIUM = ["ACE", "MVP", "MAX", "GEM", "FUN", "WAR", "SKY", "SUN", "CEO", "USA", "UAE"];
/** Numbers people look for. 007, 911 and the like can't be IDs while 0 and 1 are left out. */
const COMMUNITY_NUMBERS = ["786", "247", "365", "369"];

/** AAA, 777. */
const same = (side: string) => side[0] === side[1] && side[1] === side[2];

/** ABC, CBA, 234, 987, and GHJ or MNP, which run on only because I, L and O are left out. */
function sequence(side: string, chars: string): boolean {
  const [a, b, c] = Array.from(side, (char) => chars.indexOf(char));
  return b - a === c - b && Math.abs(b - a) === 1;
}

/** True for every ID a new player must not get. `id` is as stored: `HAF648`. */
export function isGoldenId(id: string): boolean {
  if (!PLAIN_SHAPE.test(id)) return true;
  const letters = id.slice(0, 3);
  const numbers = id.slice(3);
  if (same(letters) || sequence(letters, ID_LETTERS) || RUDE.includes(letters) || PREMIUM.includes(letters) || isOffensive(letters)) return true;
  return same(numbers) || sequence(numbers, ID_DIGITS) || COMMUNITY_NUMBERS.includes(numbers);
}

/** Three letters and three numbers, each as likely as the next. May be golden. */
function draw(): string {
  let letters = "";
  let numbers = "";
  while (letters.length < 3 || numbers.length < 3) {
    for (const byte of randomBytes(16)) {
      // Bytes past the last whole multiple of 23 would favour the first letters.
      if (letters.length < 3) {
        if (byte < 253) letters += ID_LETTERS[byte % ID_LETTERS.length];
      } else if (numbers.length < 3) numbers += ID_DIGITS[byte % ID_DIGITS.length];
    }
  }
  return letters + numbers;
}

/** A plain ID: about 5.9 million of them. */
export function makePlainId(): string {
  for (;;) {
    const id = draw();
    if (!isGoldenId(id)) return id;
  }
}
