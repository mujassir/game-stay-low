import "@fontsource/fredoka/600.css";
import "@fontsource/fredoka/700.css";
import "@fontsource/nunito/400.css";
import "@fontsource/nunito/700.css";
import "./styles/game.css";
import { App } from "./app/app";
import { store } from "./app/store";

const link = document.querySelector<HTMLAnchorElement>("#store")!;
link.href = store.url;
link.textContent = store.long;

new App(document.querySelector<HTMLElement>("#game")!);
