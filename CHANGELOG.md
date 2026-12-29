# CHANGELOG

## [Unreleased][]

### Added

- Add POSIX shell skill installer `tools/install_skill.sh` with
  listing (`-l` and bare invocation), non-interactive installation,
  interactive multi-selection (`-i`), source `.agents/` exclusion,
  skip warnings and referenced-skill advice, along with integration
  tests and documentation, and close issue `20261228094220`.
- Add issue `20261228103302` for project-root placeholders in skill
  definitions, separately from skill installation.
- Adopt leadnum's repository-local issue management workflow, ticket
  helper and integration tests.  Add an open-ticket list, ticket
  directories and contributor guidance, including ticket prose style
  exceptions.
- Add reusable `vcs-commit-message-standards` skill version 1.0.0 for
  commit message standards.

### Changed

- Clarify issue `20261228094220` with project-root validation,
  installation layout, mutually exclusive operations, referenced-skill
  advice and skip warnings.  Exclude project-local source skills,
  permit self-installation and link the separate path-portability issue.
- Refine issue `20261228094220` with the suggested installer path,
  required destination argument, `-i` and `-l` operations, and proposed
  skill listing when invoked without arguments.
- Update `document-standards` skill to version 1.2.0 to cover
  commit-message prose formatting rules.
- Apply `vcs-commit-message-standards` skill and relevant skills to this
  project.

### Fixed

- Replace hard-coded `/workspaces` paths in `export-conversation` skill
  version 1.0.1 with the quoted `<project_root>` placeholder, document
  the project-root substitution convention in `AGENTS.md`, and close
  issue `20261228103302`.
- Reject indexed open-ticket destinations even when their worktree
  files are absent, preserving the previous Git index and worktree.
- Correct document standards paths in the agent instructions and README.
- Move `document-standards` skill definition from `.agents` directory to
  `.agents/skills` directory.

## [20261023][]

### Added

- Add a project adoption guide for `pre-commit-documentation`, covering
  direct rules in AGENTS.md and verification without installing a
  separate skill.
- Add reusable `pre-commit-documentation` skill version 0.1.0 and
  corresponding repository instructions in AGENTS.md for
  documentation preparation before committing.  Update an existing
  changelog automatically for every commit; do not create a missing
  changelog unless explicitly instructed.
- Add reusable `vcs-commit-message-attribution` skill for commit
  message attribution.
- Add `export-conversation` skill and companion helper script for
  Antigravity.

### Changed

- Move the following agent-independent skills into `generic` directory:
  - `document-standards`
  - `vcs-commit-message-attribution`
- Update `vcs-commit-message-attribution` skill to use `Co-Authored-By:`
  only for agents with an authorised email address and `Assisted-By:`
  otherwise.  Require Antigravity and Hermes Agent to use `Assisted-By:`
  to avoid unrelated GitHub user mappings, and increment the skill
  version to 1.0.0.

## [20260927][]

### Added

- Initial commit
- Add reusable `document-standards` skill and repository-specific agent
  instructions.
- Add README with project overview and licensing information.

[Unreleased]: https://github.com/upperstream/agent-skills/compare/20261023...HEAD
[20261023]: https://github.com/upperstream/agent-skills/compare/20260927...20261023
[20260927]: https://github.com/upperstream/agent-skills/releases/tag/20260927
