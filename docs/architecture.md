# Architecture

GenUI turns a sentence into a screen. The model never writes code and never decides how anything looks. It writes a **blueprint**: a small JSON description of what is on the screen. The app checks it, keeps its state and draws it with its own components.

```
 GenUIAgent  ─────────►  GenUICore  ─────────►  GenUI
 asks the model          the blueprint          the window
 prompt, providers,      format, checks,        devices, components,
 keys                    state, memory          speech, settings
```

`GenUICore` knows nothing about models or windows. `GenUIAgent` knows nothing about windows. Both can be built and tested without the app.

## From a sentence to a screen

1. **You speak, type or show a photo.** `Inputs/` turns speech into words on your Mac. `AppModel` is the one place where a request starts.
2. **The request is written.** `Prompt` combines your words, the screen in front of you, the workspace (below) and the current time. The description of the format is generated from the same table that checks it, so the two can't drift apart.
3. **The model answers.** It either touches the screen that is already there ("the second one"), changes it, or draws a new one.
4. **The answer is drawn while it is being written.** `BlueprintDraft` makes a valid screen out of every unfinished answer, so the first parts appear within a moment.
5. **The answer is checked.** `BlueprintDecoder` turns down anything that is not in the format or does not add up. The model then gets the reason and one more try.
6. **You use it.** `ScreenState` holds what you picked and moved. Numbers are formulas, so they follow at once without asking the model again. Paying, booking and sending open the app's own confirmation, which the model can't write or skip.

## A blueprint

```json
{
  "version": 1, "id": "stretch", "name": "Stretch", "locale": "en", "title": "Wind down",
  "understanding": [
    { "id": "length", "value": "10 minutes", "words": "10 minute" },
    { "id": "level", "value": "Beginner" }
  ],
  "components": [
    { "id": "go", "type": "timer", "region": "main", "props": { "phases": [{ "title": "Child's pose", "seconds": 120 }] } },
    { "id": "care", "type": "notice", "region": "side", "props": { "text": "Stop if anything hurts", "tone": "warning" } }
  ]
}
```

`understanding` is what the answer is built on. A fact with `words` was said by you. A fact without them is a guess, and the app shows it as one: the app checks your words, so the model can't pass off a guess as something you said.

There are 35 components, from a paragraph to a live map, listed in `Schema.swift`. They can be combined freely.

## What it remembers

The workspace is a folder of plain text on your Mac:

| File | What is in it |
| --- | --- |
| `SOUL.md` | How GenUI behaves. Tell it, or edit the file. |
| `MEMORY.md` | What it knows about you. Something it only noticed starts with "Maybe". |
| `goals/*.md` | One file for each big thing you are in the middle of, with its steps. |

It goes along with each request. The model can suggest a note in its answer. The app decides whether to keep it.

The first screen (`Home`) shows everything you did, one card each: what is coming up first, then what is unfinished, then the rest. No model is asked for it. Health and legal matters never appear there.

## Five devices, one state

A device is only a body and a layout. The screen, what you picked and what is still being drawn stay the same when you switch. The computer, tablet and phone show a whole page. The watch shows one thing at a time (`Glance`). The glasses fill the window with the room you would see, and the same cards float in it.

## Real and made up

There is no backend. Flights, prices, shops you order from and messages are invented by the model. Where you are, places nearby and the date are real, or left out if you say no. If you ask GenUI whether something is real, it tells you.

The three ideas on the first screen (`Starter`) are prepared answers that go through exactly the same path, so the demo works without a key.

## Where to add things

| To add | Change |
| --- | --- |
| **A component** | `Blueprint.swift` (its data), `Schema.swift` (its format, one entry), `BlueprintDecoder.swift`, a view in `Components/`. For the watch: `Glance.swift`. The compiler points out what is missing. |
| **Another model** | A `ModelProvider` with one function, `stream`. Then set `Service.current`. |
| **How it thinks and answers** | `Prompt.swift`. The examples it learns from are in `GenUIAgent/Resources/examples`. |
| **A device** | A case in `Device.swift` and a body in `Design/DeviceTokens.swift`. |
| **How it looks** | `Design/Tokens.swift` for colours, sizes and timing, `Theme.swift` and `Glass.swift` for materials. |
| **Something real** | Write it like `Compass.swift`: a small protocol, one version for the Mac and one for tests. |
