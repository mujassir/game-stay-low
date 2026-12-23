/**
 * Asks the phone to send next to nothing while its player isn't talking or is muted (Opus DTX).
 * A phone does what the other end's SDP asks for, so this goes into the SFU's before we pass it on:
 * its answer, and every later offer too, as each replaces what was asked before.
 */
export function quietWhenSilent(sdp: string): string {
  const end = sdp.includes("\r\n") ? "\r\n" : "\n";
  const lines = sdp.split(end);
  const opus = (line: string) => /^a=rtpmap:(\d+) opus\//i.exec(line)?.[1];
  // Payload numbers are only the same within one m= section.
  const sections: string[][] = [[]];
  for (const line of lines) {
    if (line.startsWith("m=")) sections.push([]);
    sections.at(-1)!.push(line);
  }
  return sections
    .flatMap((section) =>
      section.flatMap((line) => {
        const own = opus(line);
        if (own && !section.some((other) => other.startsWith(`a=fmtp:${own} `))) return [line, `a=fmtp:${own} usedtx=1`];
        const set = /^a=fmtp:(\d+) (.*)$/.exec(line);
        if (!set || !section.some((other) => opus(other) === set[1])) return [line];
        const rest = set[2]!.split(";").map((part) => part.trim()).filter((part) => part && !part.startsWith("usedtx="));
        return [`a=fmtp:${set[1]} ${[...rest, "usedtx=1"].join(";")}`];
      }),
    )
    .join(end);
}
