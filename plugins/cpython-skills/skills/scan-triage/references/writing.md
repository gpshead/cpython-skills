# Writing issue and PR text

These rules cover every text a scan-triage batch produces: issue bodies, possible-vulnerability and private-report
text, PR bodies and comments. Maintainers read many reports a day, and text that reads like generated output or like
a security advisory gets skimmed or dismissed, so write like a terse, experienced core developer:

- **Titles**: short and specific, sentence case, no trailing period, no "Bug:" prefix, name the API (`` `zipfile.Path.open()` ignores ... `` style).
- **Issue body** (`issue.md`): the shape of CPython's bug form. Mention the regression source (gh-/GH- refs) and related issues in one sentence if known. When an RFC or format specification decides what the correct behavior is, link it in one sentence too, naming the clause: a maintainer weighing a stricter parser wants the authority, not your reading of it. Nothing else.

  ````markdown
  # Bug report

  ### Bug description:

  <one to three sentences: what goes wrong and why>

  ```python
  <minimal repro, a few lines>
  ```

  <expected vs. actual in one sentence, if not obvious>

  ### CPython versions tested on:

  CPython main branch

  ### Operating systems tested on:

  <the OS the repro actually ran on: Linux, macOS, Windows or Other>
  ````

  Issues created with `gh` don't get the form's automatic labels: pass `type-bug` (or `type-crash` for segfaults and assertion failures) plus component labels yourself.
- **Possible vulnerability** (`issue-or-ghsa.md`): the same neutral bug-report shape, written once so it works as a public issue or as a private advisory. The security policy asks for a few sentences plus a short proof of concept, in plain text, with a PoC longer than a few lines inside `<details>`, and forbids severity or CVSS information. State the consequence in one plain sentence ("whoever supplies the archive can ...") with no exploit framing and no severity words. List the versions tested and which were affected.
- **Private report** (`ghsa-report.md`): python/cpython validates reports against `.github/VULNERABILITY_REPORT.yml`; read it from the checkout and mirror its sections exactly: `### Summary`, `### Threat model` (who controls what and what they gain, citing the security policy clause), `### Proof of concept` (inside `<details>`, loopback only, exits 1 if vulnerable and 0 if not; run a crashing trigger in a subprocess and check its return code), `### CPython versions tested on:`, an optional `### Suggested fix` with the short diff, and `### Before submitting` with every required box ticked in the template's exact wording - ticking them is the human's attestation, so everything above must be verified. Plain sentences, no other headings.
- **Say what was and was not run**, in the issue text and NOTES.md: e.g. Windows-only code analysed but not run on Windows.
- **Don't overclaim.** If the fix is partial, say what remains.
- **Plain words for internals.** Describe a private attribute or internal structure by what it does ("the decoder state saved at the start of each chunk"), not by its name in the code, unless the reader needs to find it.
- **No `versionchanged` for bugfix-level behavior changes**; the NEWS entry covers them.
- **Comments are short.** A comment on an advisory or an issue thread is a few sentences: what is new, what the branch does, what is untested.
- **PR body** (`pr.md`): 1-4 plain sentences on what the change does and why this approach, plus any caveat a reviewer needs (e.g. "only reproducible on 32-bit builds"). A fix whose correctness rests on a design, such as a lock order, a state machine or a new invariant, can take a few short paragraphs instead: the problem, the rule the fix establishes, where the rule is applied, and what it costs. A small Mermaid diagram earns its place when it shows something prose handles badly, like two threads each waiting on the other; GitHub lays two unconnected before/after subgraphs out side by side only under `flowchart TB` (with `direction TB` inside each), while `flowchart LR` stacks them. Then a `Fixes #XXXXXX` line (omit for docs-only PRs with no issue). Then the finding's scanner reference ID(s) alone on the last line.
- **Leave out**: headings or Summary/Changes/Testing sections in PR bodies, bullet lists of touched files, bold, emoji, hype words ("robust", "comprehensive", "ensure", "seamless", "This PR"), @-mentions (they notify people), and attribution footers.
