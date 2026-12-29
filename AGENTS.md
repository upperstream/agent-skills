# Agent instructions

## Documentation

Follow the repository-specific guidance in
`.agents/skills/document-standards/SKILL.md` when creating or editing
documentation, including this file.

The reusable `document-standards` skill is maintained at
`generic/document-standards/SKILL.md`.  Keep that skill distinct from
the repository-specific agent instructions.

## Issue management

Track issues as Markdown tickets in this repository, not GitHub Issues.
Follow [CONTRIBUTING.md](CONTRIBUTING.md) for the ticket lifecycle and
[tools/README.md](tools/README.md) for the helper's command contract.

* Check `ISSUES.md` and `issues/closed/` before creating a duplicate.
* Keep open tickets in `issues/open/` and resolved tickets in
  `issues/closed/`.  Use the full 14-digit ID or pathname in references.
* Keep ticket metadata, filenames and the open-ticket list consistent.
  Record decisions, progress, resolution and verification in the ticket.
* Include related ticket changes with code or documentation changes.
  GitHub issue numbers, closing keywords and merges do not update
  tickets.
* Run the helper from the repository root, one instance at a time.
  Opening stages the new ticket and `ISSUES.md`; closing stages the
  rename and list but leaves closed metadata and dirty ticket edits
  unstaged.  Review those edits before staging them.  Neither command
  commits or pushes changes.

Ticket prose has the spelling and sentence-spacing exceptions defined
in the repository-specific document standards.  AI agents may apply the
project conventions automatically when assisting with tickets.

Run `sh tests/integration/issue.sh` after changing the helper.  Tests
require a writable `TMPDIR` and use disposable Git repositories; never
use this project's tickets as test fixtures.

## Skills

Maintain reusable, agent-independent skills in the `generic/`
directory, and agent-specific skills in directories designated for each
agent (such as `antigravity/`).

When a skill definition references installed skill files under a
destination project directory, use the `<project_root>` placeholder
rather than a hard-coded workspace path and preserve the installed skill
path beneath it (for example,
`<project_root>/.agents/skills/<skill>/...`).  Quote example paths so
project roots containing spaces work safely, and state in the skill
definition that `<project_root>` is a literal placeholder that must be
replaced with the actual project root before running a command, not a
shell variable or an installer-expanded token.  Keep skill-local
relative links and unrelated application-data paths unchanged.

## Before committing

When asked to commit changes, update relevant documentation so that it
is in line with the changes.  If the project has a changelog, such as
CHANGELOG.md, update it automatically for every commit, following its
existing format and conventions.  If no changelog exists, do not create
one unless explicitly instructed.

The reusable workflow is maintained at
`generic/pre-commit-documentation/SKILL.md`.
Keep commit-message attribution separate from documentation preparation.
