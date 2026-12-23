import { runStage } from "./stage";

const stage = document.querySelector<HTMLElement>("[data-stage]");
if (stage) runStage(stage);

document.querySelectorAll<HTMLButtonElement>("[data-copy]").forEach((button) => {
  const label = button.textContent;
  button.addEventListener("click", async () => {
    const source = document.getElementById(button.dataset.copy ?? "");
    if (!source) return;
    const copied = await navigator.clipboard.writeText(source.textContent ?? "").then(() => true, () => false);
    if (!copied) getSelection()?.selectAllChildren(source);
    button.textContent = copied ? "Copied" : "Press Command-C";
    setTimeout(() => { button.textContent = label; }, 2000);
  });
});

// OpenAI's video loads from YouTube only after someone presses play.
const film = document.querySelector<HTMLAnchorElement>("[data-film]");
film?.addEventListener("click", (event) => {
  event.preventDefault();
  const player = document.createElement("iframe");
  player.src = `https://www.youtube-nocookie.com/embed/${film.dataset.film}?autoplay=1`;
  player.title = "Introducing Skydive in ChatGPT, by OpenAI";
  player.allow = "autoplay; encrypted-media; fullscreen; picture-in-picture";
  player.className = "absolute inset-0 h-full w-full";
  film.replaceWith(player);
});
