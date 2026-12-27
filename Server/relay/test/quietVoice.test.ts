import { describe, expect, it } from "vitest";
import { quietWhenSilent } from "../src/quietVoice";

const sdp = (...lines: string[]) => lines.join("\r\n") + "\r\n";

describe("quiet when silent", () => {
  it("asks for it next to what's there", () => {
    const from = sdp("v=0", "m=audio 9 UDP/TLS/RTP/SAVPF 111 0", "a=rtpmap:111 opus/48000/2", "a=fmtp:111 minptime=10;useinbandfec=1", "a=rtpmap:0 PCMU/8000", "a=mid:0");
    expect(quietWhenSilent(from)).toBe(from.replace("useinbandfec=1", "useinbandfec=1;usedtx=1"));
  });

  it("adds the line when there is none, in every section", () => {
    const from = sdp("v=0", "m=audio 9 X 111", "a=rtpmap:111 opus/48000/2", "a=mid:0", "m=audio 9 X 96", "a=rtpmap:96 opus/48000/2", "a=mid:1");
    expect(quietWhenSilent(from)).toBe(
      sdp("v=0", "m=audio 9 X 111", "a=rtpmap:111 opus/48000/2", "a=fmtp:111 usedtx=1", "a=mid:0", "m=audio 9 X 96", "a=rtpmap:96 opus/48000/2", "a=fmtp:96 usedtx=1", "a=mid:1"),
    );
  });

  it("asks once, also when it was off", () => {
    const from = sdp("m=audio 9 X 111", "a=rtpmap:111 opus/48000/2", "a=fmtp:111 usedtx=0; minptime=10");
    const once = quietWhenSilent(from);
    expect(once).toBe(sdp("m=audio 9 X 111", "a=rtpmap:111 opus/48000/2", "a=fmtp:111 minptime=10;usedtx=1"));
    expect(quietWhenSilent(once)).toBe(once);
  });

  it("leaves everything else alone", () => {
    const from = sdp("m=video 9 X 111", "a=rtpmap:111 H264/90000", "a=fmtp:111 packetization-mode=1", "m=audio 9 X 0", "a=rtpmap:0 PCMU/8000");
    expect(quietWhenSilent(from)).toBe(from);
    expect(quietWhenSilent("answer-sdp")).toBe("answer-sdp");
  });
});
