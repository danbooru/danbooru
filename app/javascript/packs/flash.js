import "@ruffle-rs/ruffle/ruffle.js";

// Emit whatever .wasm files ruffle ships next to this pack, where ruffle.js loads them from, instead of hardcoding
// their hashes here.
const ruffleWasm = require.context("@ruffle-rs/ruffle", false, /\.wasm$/);
ruffleWasm.keys().forEach(ruffleWasm);

// This runs inside a sandboxed iframe (see app/views/media_assets/_flash_player.html.erb). Also disable Ruffle's
// JS access, link opening, and networking, in case the sandbox is ever bypassed.
document.addEventListener("DOMContentLoaded", () => {
  const container = document.querySelector(".ruffle-container[data-swf]");
  const player = window.RufflePlayer.newest().createPlayer();

  container.appendChild(player);
  player.load({
    url: container.dataset.swf,
    allowScriptAccess: false,
    allowNetworking: "none",
    openUrlMode: "deny",
  });
});
