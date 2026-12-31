<p align="center">
  <img src="assets/logo/cvemu-text.svg" alt="cvemu" width="420">
</p>

A ColecoVision emulator core in Rust, part of [emuforge](https://emuforge.org), written from public
documents, tests and what games do. **It needs no file but the game:** the console's own program, OS7,
is cvemu's own.

It is new: `docs/status.md` says what works, and `ROADMAP.md` what comes next.

- **Documentation:** <https://emuforge.org/emulators/cvemu/docs/>
- **What games do on it:** <https://emuforge.org/emulators/cvemu/compatibility/>
- **All-in-one app:** [emuforge](https://emuforge.org/frontend/) runs cvemu and every other emuforge core on Linux, macOS, Windows, Android, and iOS.
- **Self-hosted library:** [emuserver](https://emuforge.org/server/) serves your games in any browser, streams from your server, and syncs saves with the emuforge app.
- **In the browser:** [wasmemu](https://emuforge.org/web/) embeds the cvemu WebAssembly core on websites and web apps via hosted `stable` and `nightly` channels.
- **To help,** with an agent or without, start from the
  [harness](https://github.com/emuforge/harness).

cvemu builds on the work of others, which `ATTRIBUTION.md` credits. You need your
own games. None are here, and please do not ask for any.

MPL-2.0 (`COPYING`).
