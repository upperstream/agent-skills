---
id: 20261228103302
subject: portable_skill_paths
status: closed
---

# Use project-root placeholders in skill paths

## Request

Refine skill definitions that hard-code `/workspaces` in paths to
installed skill files.  Use a documented placeholder referring to the
destination project root instead.  This is a skill-definition concern,
not a requirement for the installer to rewrite skill contents.

## Evidence

The usage examples in `antigravity/export-conversation/SKILL.md`
currently invoke the helper through this absolute path:

    /workspaces/.agents/skills/export-conversation/scripts/export_conversation.js

The examples assume a particular workspace location and do not describe
how to use the skill when installed in another project directory.

## Expected behaviour

* Replace the hard-coded workspace prefix in affected skill definitions
  with a placeholder for the destination project root, such as
  `<project_root>`, preserving the installed skill path beneath it.
* Explain that the placeholder denotes the user's actual project root
  and must be substituted before running an example.  Do not imply it
  is a shell variable or is automatically expanded by the installer.
* Keep example paths correctly quoted when the substituted project root
  contains spaces.
* Keep skill-local relative links and unrelated application-data paths
  unchanged unless they have the same project-root portability problem.
* Keep the installer responsible for placing skill files, not rewriting
  paths inside skill definitions.

## Acceptance criteria

* The export-conversation invocation examples no longer assume that the
  destination project root is `/workspaces`.
* A defined project-root placeholder is used consistently in affected
  examples, with clear substitution instructions.
* Review other skill definitions for the same hard-coded project-root
  assumption and refine any affected examples within this scope.
* Verify that substituting a project root outside `/workspaces`,
  including one containing spaces, resolves the documented helper path
  under `<project_root>/.agents/skills/export-conversation/scripts/`.
* Existing command options and helper-script behaviour are unchanged.

## Related issue

This separates skill-definition portability from installer proposal
20261228094220 in
`issues/open/20261228094220_skill_installer.md`.

## Open design choices

* The exact placeholder notation and where its substitution convention
  should be documented for reuse across skill definitions.

## Decisions

* Use `<project_root>` as the project-root placeholder in skill
  definitions, matching the destination-layout notation in
  `issues/open/20261228094220_skill_installer.md`.
* Document the `<project_root>` substitution rule directly inside each
  affected skill definition so installed copies remain self-contained,
  and record the reusable authoring convention in `AGENTS.md` under
  `## Skills`.

## Resolution

* Updated `antigravity/export-conversation/SKILL.md` (version `1.0.1`)
  to replace hard-coded `/workspaces` paths with quoted
  `"<project_root>/.agents/skills/export-conversation/scripts/export_conversation.js"`
  invocations and to explain that `<project_root>` is a literal
  placeholder that must be replaced before running a command (not a
  shell variable or installer-expanded token).  Preserved the
  skill-local relative script link and the `~/.gemini/antigravity-cli`
  application-data default.
* Audited all other skill definitions (`generic/document-standards`,
  `generic/pre-commit-documentation`,
  `generic/vcs-commit-message-attribution`,
  `generic/vcs-commit-message-standards`, and project-local skills under
  `.agents/skills/`) and confirmed none hard-code a project-root path.
* Left `antigravity/export-conversation/scripts/export_conversation.js`
  and its command options unchanged.
* Documented the `<project_root>` placeholder convention for future
  skills in `AGENTS.md`.
* Updated the relative link to this ticket in
  `issues/open/20261228094220_skill_installer.md` to point to
  `issues/closed/`.

## Verification

* Installed `antigravity/export-conversation` into disposable project
  roots outside `/workspaces`, including both a plain path and a path
  containing spaces, and ran the documented `node` invocations against
  a disposable transcript fixture (`--help`, `--list`, `--output`,
  `--id` with a spaced output filename, and `--no-tools`).  All
  invocations resolved the helper under
  `<project_root>/.agents/skills/export-conversation/scripts/` and
  produced the expected outputs.
* Confirmed no `/workspaces` references remain in any skill definition.
* Confirmed
  `antigravity/export-conversation/scripts/export_conversation.js` has
  no modifications.
