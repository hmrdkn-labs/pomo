# Redesign: where it stands

Resumed by Dika on 2026-12-25. Builds on the build Mac wait until another project's launch is done; editing goes on.
Remove this file before the redesign goes to `main`.

## Chosen

Dika, 2026-12-23: **"1 with the Statistics of 3"**.

- Timer, Mac panel, Lock Screen and island follow direction 1, "The signed page": the number first, paper and ink, one
  red, and every block signed under its label (*started by **claude***, *started by **you***).
- Statistics follows direction 3: the last seven days as true time, solid blocks for you, striped blocks with the name for an agent.

Rules, sketches, slice designs and orchestrator prompts are on the build Mac only, kept out of git: `DESIGN.md`, `docs/design/`, `docs/slices/`.

## Where the code is

Branch `t3/02bcf0e3`, in its own worktree, on top of `a391628`. Not merged, not pushed, not reviewed. `redesign` holds only this file.

| Commit | What it has |
|---|---|
| `822fce1` | Only our own type sizes as tokens; ordinary text uses Apple's text styles |
| `b14c587` | Signature line, list of signed blocks, week picture, totals by who started a block, a typed label that survives an agent's block |
| `c1737f5` | `Tokens.swift` made from `spec/tokens.json` by `checks/lib/tokens-write`; six colours renamed in both apps |
| `8896c7a` | Fixed colours no longer hang off the main thread |

## Checked, and not

At `8896c7a`: `apple/shared` passes 86 tests and the Mac app builds. Not yet run at this commit: `MenuBarGlyphTests`, `PomoKit`, the unsigned iPhone
build, `make-icons.swift`, the proof that each new test can fail, and new pictures.

## Next step

1. Copy `docs/slices/01-shared/tools/` to `/tmp/pomo-shots/` (sources under `PomoMac/Sources/`) and run
   `round.sh menubar kit ios shots popover icons mut` in one go, with a time limit.
2. Look at the pictures, finish `docs/slices/01-shared/evidence.md`, merge into `redesign`.
3. Start the Mac and iPhone orchestrators side by side (`docs/slices/02-mac/prompt.md`, `docs/slices/03-iphone/prompt.md`).

## Open after that

- The Mac app (`docs/slices/02-mac/`) and the iPhone app (`docs/slices/03-iphone/`): designs and prompts are written, no work has started.
- One design review of both by someone who did not build them, then showing Dika.
- On the real screen: windows and keyboard on an unlocked Mac; on the phone, everything about the Lock Screen and island, which needs his Apple login.
- Two rules owed to the shared design base: how to draw time, and how to show that an agent did something. The week picture is the first evidence for both.
- Asking Dika before anything is pushed.
