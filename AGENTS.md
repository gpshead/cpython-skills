This repository packages [Agent Skills](https://agentskills.io/) and slash commands for CPython development as a Claude Code plugin marketplace. Those are the product; there is no code to build or run here.

## Editing skills and commands

- **One domain per skill** (build, style, docs, dev, backport, scan-triage). Don't repeat content across skills; cross-reference instead.
- **The `description` frontmatter is the trigger.** It is the only part of a skill in context before the skill loads, so all "when to use" information goes there, not in the body. Name the situations and inputs that should trigger it; err slightly pushy, since skills tend to under-trigger. Spec limit: 1024 characters.
- **`name`** is lowercase letters, digits and hyphens, at most 64 characters, and matches its directory.
- **Keep `SKILL.md` under ~500 lines** by moving detail into bundled files the model reads only when needed:
  - `references/` for docs read during a particular step, `scripts/` for code run as-is, `assets/` for templates copied into the output.
  - Link each one from `SKILL.md` with when to read it, keep references one level deep, and give a reference over ~300 lines a table of contents.
  - Refer to them by path relative to the skill directory, as the Agent Skills spec does, so any client can resolve them. Name the directory once in prose as `${CLAUDE_SKILL_DIR}`: Claude Code turns that into the absolute path, and elsewhere it stays harmless text.
  - In shell commands write a `<skill-dir>` placeholder, not `${CLAUDE_SKILL_DIR}`: a client that doesn't substitute it leaves an unset variable that expands to an empty string. Use the variable directly only where Claude Code needs it mechanically: `allowed-tools` Bash rules and `` !`...` `` preprocessing commands.
- **No human-facing docs inside skill directories** (README, CHANGELOG, install guides): nothing loads them, and they drift. Human docs go in the top-level `README.md`.
- **Explain why rather than shout.** A reason lets the model handle cases the rule didn't anticipate; reserve all-caps MUST/NEVER for hard safety lines.
- **Avoid content that silently goes stale**, such as "the current release is 3.X". Point at the source of truth (the devguide versions page, `gh label list`) instead.
- **No `$0`, `$1`..`$9` or `$ARGUMENTS` in shell snippets in a `SKILL.md` or command body.** Claude Code substitutes them (and `${CLAUDE_...}` variables) with the invocation's arguments wherever they appear, code blocks included; write `${BASH_SOURCE[0]}`, `"$@"` or named variables instead. Bundled files aren't substituted, so a long script is better off in `scripts/` or `assets/` anyway.
- **When adding a skill or command**, register it in `plugins/cpython-skills/plugin.json` and update the corresponding section of `README.md`.

With Claude Code, use the `skill-creator` plugin (enabled in `.claude/settings.json`) when authoring or restructuring a skill: it covers structure, description tuning and evals.

## Versioning

`plugins/cpython-skills/plugin.json` and `.claude-plugin/marketplace.json` versions are kept **in lockstep**. Bump both to the same value for any user-visible change.

## Validation

No test suite. Before committing:

```bash
jq . plugins/cpython-skills/plugin.json .claude-plugin/marketplace.json
claude plugin validate --strict .
claude plugin validate --strict plugins/cpython-skills/plugin.json
find plugins -name '*.sh' -print0 | xargs -0 -n1 bash -n
```

## References

- [Agent Skills specification](https://agentskills.io/specification)
- [Skill authoring best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)
- [Claude Code skills](https://code.claude.com/docs/en/skills) - frontmatter fields and string substitutions
- [Claude Code plugins reference](https://code.claude.com/docs/en/plugins-reference) and [marketplaces](https://code.claude.com/docs/en/plugin-marketplaces)
