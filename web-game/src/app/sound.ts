/* Sounds and music. A browser lets a page play only after a first touch or key. */
import type { Cue } from "../engine/types";

const FILES = { pickup: "sfx_pickup", burst: "sfx_burst", death: "sfx_death", deathBottom: "sfx_death_bottom", star1: "sfx_star1", star2: "sfx_star2", star3: "sfx_star3", win: "sfx_win" } as const;
type Clip = keyof typeof FILES;
const MUSIC_VOLUME = 0.22;

export class Sound {
  private audio: AudioContext | null = null;
  private music: HTMLAudioElement | null = null;
  private clips: Partial<Record<Clip, AudioBuffer>> = {};
  private lastPickup = 0;
  private settings = { sound: false, music: false };

  constructor() {
    const wake = (): void => this.start();
    addEventListener("pointerdown", wake, { once: true });
    addEventListener("keydown", wake, { once: true });
    document.addEventListener("visibilitychange", () => this.sync());
  }

  set(settings: { sound: boolean; music: boolean }): void {
    this.settings = { ...settings };
    this.sync();
  }

  private start(): void {
    if (this.audio || typeof AudioContext === "undefined") return;
    this.audio = new AudioContext();
    for (const name of Object.keys(FILES) as Clip[]) void this.load(name);
    this.sync();
  }
  private async load(name: Clip): Promise<void> {
    try {
      const file = await fetch(`/audio/${FILES[name]}.m4a`);
      this.clips[name] = await this.audio!.decodeAudioData(await file.arrayBuffer());
    } catch { /* this browser can't play it: stay silent */ }
  }

  private sync(): void {
    if (!this.audio) return;
    const plays = this.settings.music && !document.hidden;
    if (plays && !this.music) {
      this.music = new Audio("/audio/bgm_menu.m4a");
      this.music.loop = true;
      this.music.volume = MUSIC_VOLUME;
    }
    if (plays) this.music!.play().catch(() => {});
    else this.music?.pause();
  }

  play(cue: Cue | Clip): void {
    const clip = this.clips[cue === "lifeLost" ? "death" : cue];
    const { audio } = this;
    if (!this.settings.sound || !audio || !clip) return;
    void audio.resume();
    if (cue === "pickup") {
      if (audio.currentTime - this.lastPickup < 0.05) return;
      this.lastPickup = audio.currentTime;
    } else if (this.music && !cue.startsWith("star")) {
      // The music steps back for the loud ones.
      this.music.volume = 0.08;
      setTimeout(() => (this.music!.volume = MUSIC_VOLUME), 2000);
    }
    const source = audio.createBufferSource();
    const gain = audio.createGain();
    gain.gain.value = cue === "lifeLost" ? 0.7 : 1;
    source.buffer = clip;
    source.connect(gain).connect(audio.destination);
    source.start();
  }
}
