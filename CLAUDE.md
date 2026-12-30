# GenUI

**GenUI. AI answers in UI.** An AI-native operating system: no apps, you say what you want and the interface appears. This repository is a front-end demo of that idea for the Mac. Start with `README.md`, then `docs/architecture.md`.

## What stays

1. **Every answer is UI.** Never a chat bubble, never a question sent back.
2. **It is a demo and says so when asked.** Front end only. What a service would supply is made up; what the Mac itself knows, such as where you are, is real or left out.
3. **Nothing is paid, booked or sent without a yes.** Health and legal matters are kept only when the person said them.
4. **Keep it simple.** Before adding something, ask whether it can be left out. Show the idea, not a list of example features.

Everything else is open: how it looks, what it can draw, which devices, which model, how it remembers. If a new idea fits the first line of this file and an old rule or test is in its way, change the rule or the test.

## Working here

- Apple's own frameworks, no third-party dependencies.
- `./build.sh --open` builds and opens the app, `./build.sh --test` runs the tests. Both need macOS 26. If you changed code and could not compile it, say so.
- Tests use prepared answers. A real request to a model costs the owner money: ask first.
- Never read or change what GenUI remembers in `~/Library/Application Support`. Keys are entered in the app only, never in chat or in the repository.
- No logos, icons or product artwork of real companies. Only pictures, fonts and sounds we may publish.
- Documentation is in English, code comments are in Chinese. Answer people in the language they write.
