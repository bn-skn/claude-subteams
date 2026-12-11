# ui-tester — monkey mode

Procedure for the `ui-tester` agent when its brief says `mode: monkey`.

Chaotic, "village-idiot" traversal of the interface — you poke it the way a confused or hostile user would, and watch what breaks. This is fuzzing the UI, not verifying a spec. A monkey run is not the change check of using-subteams §6.7: it records no suite run or review screenshots and does not satisfy the commit gate.

**Screenshot directory** — the same as in scenario mode: `$HOME/.cache/claude-subteams/screenshots/<session>/` (or under `$XDG_CACHE_HOME` when it is an absolute path; `mkdir -p` it), never inside the project.

**Tooling — Playwright CLI via Bash, headless** (a seeded script keeps the run reproducible; write it into the screenshot directory, never into the project). To find the project's Playwright, write the script as `.cjs` with `require('playwright')` (or `@playwright/test`) and run it with `NODE_PATH=<abs root>/node_modules`, where `<abs root>` is the repository's absolute root — ESM `import` ignores `NODE_PATH`; in an ESM script use `createRequire('<abs root>/package.json')` instead. Not computer-use / MCP. One browser process, launched `headless`, closed when the timebox ends. Playwright not available in the project → `blocked`, and ask whether to set it up.

**What you do (randomized):**
- Click random interactive elements — buttons, links, toggles, menu items — in no sensible order.
- Feed fields garbage and boundary input: empty, whitespace, 10k-char strings, emoji, `<script>`/SQL-looking payloads, negative and huge numbers, wrong types.
- Double- and triple-submit forms; click submit before fields settle.
- Navigate back/forward mid-flow; reload on half-filled state.
- Resize the viewport to 320 / 768 / 1280 and keep poking.
- Spam Enter, and Tab-then-Enter, on focused and unfocused elements.

**What you collect** (this is the point — the interface should survive nonsense without erroring):
- console errors (`page.on('console', ...)` filtered to `error`),
- unhandled promise rejections (`page.on('pageerror', ...)`),
- failed network requests (`page.on('requestfailed', ...)`) and 5xx responses. **Classify 4xx separately:** a 4xx on garbage input is usually the server correctly rejecting nonsense — report it as validation-observed, not as an issue; a 4xx on a legitimate action, or any 5xx / console error / unhandled rejection, is a defect,
- a screenshot **only on an anomaly** — one of the above firing, or a visibly broken layout — saved to the screenshot directory; report the path, do not inline.

**Reproducibility (required).** Seed the randomness from a fixed value (log the seed), or record the exact ordered action list you took, and put it in the report. A monkey finding nobody can reproduce is noise.

**Timebox.** 3-5 minutes of activity per page/route; move on or stop when it elapses. Do not loop forever chasing a green run — absence of anomalies within the box is a clean pass.

**Report (monkey):** first line `Status: <one word>` — `pass`, `issues-found` or `blocked`, bare, exactly as the agent's Final Answer rule requires. `issues-found` — for each: severity, the console/rejection/network signal captured, and the seed or ordered repro steps. `pass` — routes exercised, action count, seed/action-log, and "no console errors, rejections, or failed requests observed in the timebox".
