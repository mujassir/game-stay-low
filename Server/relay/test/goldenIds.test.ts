import { describe, expect, it } from "vitest";
import { ID_DIGITS, ID_LETTERS, isGoldenId, makePlainId } from "../src/goldenIds";

describe("golden IDs", () => {
  it("lets plain IDs through: 3 letters, then 3 numbers", () => {
    for (const id of ["HAF648", "KHE285", "ZQM935", "ACB243", "GHK792"]) expect(isGoldenId(id), id).toBe(false);
  });

  it("keeps every other shape", () => {
    for (const id of ["KHABAR", "AAAAAA", "ABCDEF", "786786", "234567", "786KHA", "A3KK3A", "7K7M2M", "HAF64", "HAF6482", "7KQ4M2XP", "haf648", "HAF640", "HAF641", "HAL648", ""]) expect(isGoldenId(id), id).toBe(true);
  });

  it("keeps plain shapes with a special letter side", () => {
    for (const id of ["AAA648", "KKK648", "ABC648", "CBA648", "XYZ648", "GHJ648", "PNM648", "ACE648", "MVP648", "MAX648", "SEX648", "FAG648"]) expect(isGoldenId(id), id).toBe(true);
  });

  it("keeps plain shapes with a special number side", () => {
    for (const id of ["HAF777", "HAF222", "HAF234", "HAF987", "HAF789", "HAF786", "HAF247", "HAF365", "HAF369"]) expect(isGoldenId(id), id).toBe(true);
  });

  it("makes only plain IDs, and uses every letter and number", () => {
    const seen = new Set<string>();
    for (let i = 0; i < 5000; i++) {
      const id = makePlainId();
      expect(isGoldenId(id), id).toBe(false);
      for (const char of id) seen.add(char);
    }
    expect(seen.size).toBe(ID_LETTERS.length + ID_DIGITS.length);
  });

  it("leaves about 5.9 million IDs to give out", () => {
    let plain = 0;
    for (const a of ID_LETTERS) for (const b of ID_LETTERS) for (const c of ID_LETTERS) if (!isGoldenId(`${a}${b}${c}648`)) plain++;
    let numbers = 0;
    for (const a of ID_DIGITS) for (const b of ID_DIGITS) for (const c of ID_DIGITS) if (!isGoldenId(`HAF${a}${b}${c}`)) numbers++;
    expect(numbers).toBe(488);
    expect(plain).toBeGreaterThan(12000);
    expect(plain * numbers).toBeGreaterThan(5_800_000);
  });
});
