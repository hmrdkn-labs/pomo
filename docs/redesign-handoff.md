# Redesign: parked on 2026-12-23

Parked by Dika because building both apps takes too much of the build Mac. **Start nothing until he says to resume.**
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

## Checked, and not

- **`c1737f5` has never been compiled, tested or drawn.** Only `checks/lib/tokens-write --check` passes on it. The round that would have checked it was taken out of the queue.
- The last full round ran just before `b14c587` was committed. Mac and iPhone apps built, `PomoKit` passed 19 tests, `apple/shared` passed 90 of 91.
  The failure: `textTypedDuringABlockBelongsToThatBlock` (`LabelDraftTests.swift:120`), the ended block kept its old label. No later full run shows whether it is fixed.
- The pictures in `docs/slices/01-shared/pictures/` are from that same round, so from before the renamed colours.
- The report and evidence of the shared slice are not written.

## Next step

1. In the worktree of `t3/02bcf0e3`, run one round: `swift test` in `apple/shared` and `apple/PomoKit`, `swift build` and `MenuBarGlyphTests` in
   `apple/PomoMac`, the unsigned iPhone build for a generic device, `make-icons.swift`, and new pictures. The script and the picture programs are saved in
   `docs/slices/01-shared/tools/`; `round.sh` expects them in `/tmp/pomo-shots/`.
2. Fix what fails, the label test first. Look at the Live Activity and the menu bar item: they force dark, and colours now follow the system by themselves.
3. Review the diff and the pictures against the sketches, fill in the report and evidence, merge into `redesign`.

## Open after that

- The Mac app (`docs/slices/02-mac/`) and the iPhone app (`docs/slices/03-iphone/`): designs and prompts are written, no work has started.
- One design review of both by someone who did not build them, then showing Dika.
- On the real screen: windows and keyboard on an unlocked Mac; on the phone, everything about the Lock Screen and island, which needs his Apple login.
- Two rules owed to the shared design base: how to draw time, and how to show that an agent did something. The week picture is the first evidence for both.
- Asking Dika before anything is pushed.
