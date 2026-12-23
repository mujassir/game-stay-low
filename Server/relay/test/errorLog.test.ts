import { describe, expect, it } from "vitest";
import { ErrorLog } from "../src/errorLog";

const MINUTE = 60_000;

function log() {
  const lines: string[] = [];
  return { lines, log: new ErrorLog((what, message) => lines.push(`${what}: ${message}`)) };
}

describe("error log", () => {
  it("saves the same error from a player once a minute", () => {
    const { lines, log: errors } = log();
    errors.add("a", "relay error", new Error("no database"), 0);
    errors.add("a", "relay error", new Error("no database"), MINUTE - 1);
    expect(lines).toEqual(["relay error: no database"]);
    errors.add("a", "relay error", new Error("no database"), MINUTE);
    expect(lines.length).toBe(2);
  });

  it("stops after five, until the next day", () => {
    const { lines, log: errors } = log();
    for (let i = 0; i < 60; i++) errors.add("a", "relay error", new Error("no database"), i * MINUTE);
    expect(lines.length).toBe(5);
    errors.add("a", "relay error", new Error("no database"), 24 * 60 * MINUTE);
    expect(lines.length).toBe(6);
  });

  it("keeps other players and other errors apart", () => {
    const { lines, log: errors } = log();
    errors.add("a", "relay error", new Error("no database"), 0);
    errors.add("b", "relay error", new Error("no database"), 0);
    errors.add("a", "sfu error", new Error("no database"), 0);
    errors.add("a", "relay error", new Error("too slow"), 0);
    expect(lines.length).toBe(4);
  });

  it("counts an error with another number in it as the same, and never writes the player", () => {
    const { lines, log: errors } = log();
    errors.add("player-7", "relay error", new Error("timed out after 1201 ms"), 0);
    errors.add("player-7", "relay error", new Error("timed out after 1340 ms"), 1);
    expect(lines).toEqual(["relay error: timed out after 1201 ms"]);
  });

  it("doesn't grow without end", () => {
    const { lines, log: errors } = log();
    for (let i = 0; i < 6_000; i++) errors.add(`d${i}`, "relay error", new Error("x"), 0);
    expect(lines.length).toBe(6_000);
    expect((errors as unknown as { seen: Map<string, unknown> }).seen.size).toBe(5_000);
  });
});
