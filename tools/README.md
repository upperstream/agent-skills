# Repository tools

## Issue tickets

Run the ticket tool from the directory containing `ISSUES.md` and the
`issues` directory.  It requires a POSIX shell, standard utilities and
Git.  Ticket creation makes these paths if they are absent within a Git
worktree.  Closing additionally requires a ticket tracked in its index.

Create an open ticket by supplying a short subject for the filename:

    tools/issue.sh open ticket_handling_tool

Enter the full issue title at the first prompt, then enter its details.
End the details with EOF (Ctrl-d on Unix-like terminals).  EOF at the
title prompt or Ctrl-c cancels creation with status `1`.

To write the ticket in an editor instead:

    EDITOR=vi tools/issue.sh open --editor ticket_handling_tool

The `-e` option is equivalent to `--editor`.  The `EDITOR` value must be
a single executable name or path, not a command with arguments.  Paths
containing spaces are supported.  An unset, empty or invalid value
fails with status `2` before ticket creation.

The editor opens a temporary Markdown template.  You may change its
`id` and `subject`; neither may be empty.  The ID must contain exactly
14 ASCII digits, and the short subject may contain only ASCII letters,
digits, underscores and hyphens.  The status must remain `open`, and
the body must start with a non-empty top-level title.  The final
filename and index entry use the edited ID and short subject.

New IDs use the UTC timestamp format `YYYYMMDDhhmmss`.  If an ID already
exists among open or closed ticket filenames, it is incremented
numerically until unique.  The ticket is saved as
`issues/open/ID_SHORT_SUBJECT.md`, and its link and full title are
appended to `ISSUES.md`.  Existing entries are left unchanged.  The new
ticket and updated list are staged, including any existing worktree
edits to the list.  Unrelated staged changes are preserved.  Opening
rejects a destination already in the Git index, even if its worktree
file is absent.

Close an open ticket by its full 14-digit ID or pathname:

    tools/issue.sh close ID
    tools/issue.sh close issues/open/ID_SHORT_SUBJECT.md

Replace `ID` and `SHORT_SUBJECT` with the ticket's actual values.

Pathnames may be absolute or relative to the current directory, but
must identify an open ticket in the current ticket root.  The command
sets its metadata to `status: closed`, moves it to `issues/closed/`
without changing its filename, and removes its bullet from `ISSUES.md`.
Other ticket contents and index entries are preserved.  An existing
destination is not overwritten.  If the issue list cannot be updated,
the command returns `1` and leaves the original ticket open.

Closing uses `git mv` through the script's `vcs_move` wrapper.
The rename and updated `ISSUES.md` are staged, including any existing
worktree edits to the list.  Previously staged ticket content follows
the ticket to its new path; closed metadata and other worktree-only
ticket edits remain unstaged.  Unrelated staged changes are preserved.

If updating or staging fails, either command rolls back its file changes
and restores the previous staging state.  Version-control operations
are isolated for future backend adaptation; configuration and other
backends are not currently supported.

Run one instance at a time; concurrent changes to the ticket root are
not coordinated.  Neither command commits or pushes changes.

Print short help with any of these commands:

    tools/issue.sh help
    tools/issue.sh -h
    tools/issue.sh -H
    tools/issue.sh --help

Global help flags precede the verb.  Successful operations return `0`;
invalid command lines and tickets not found in this project return `2`;
cancellation and operational failures return `1`.

## Skill installer

Install selected skills from this repository into a destination project
root with `tools/install_skill.sh`.  The script requires a POSIX shell
and standard utilities; neither Git nor interactive UI packages are
required.

Available skills are discovered from top-level skill directories in
`CATEGORY/SKILL` form (for example, `generic/document-standards` and
`antigravity/export-conversation`).  Source skills under `.agents/`
serve this repository itself; they are excluded from listing,
interactive selection and explicit installation.

List available skills without requiring a destination or modifying
files:

    tools/install_skill.sh -l
    tools/install_skill.sh

Invoking the script with no options or arguments lists available skills
and exits, matching `-l` (or `--list`).

Install one or more skills non-interactively (the default installation
mode):

    tools/install_skill.sh /path/to/project generic/document-standards
    tools/install_skill.sh /path/to/project document-standards \
        antigravity/export-conversation

A bare `SKILL` name is accepted when it uniquely identifies one
available skill.  Use the qualified `CATEGORY/SKILL` identifier when
multiple categories share a skill name or when explicit disambiguation
is preferred.

Select multiple skills interactively with `-i` (or `--interactive`):

    tools/install_skill.sh -i /path/to/project

The interactive prompt displays a numbered list of available skills on
standard error and reads space- or comma-separated numbers, ranges
(such as `1-3`), skill identifiers, `a` for all skills, or `q` to
cancel.  End of input (Ctrl-d) or Ctrl-c cancels installation without
changing the destination.

Both installation modes require `PROJECT_ROOT` on the command line.
The destination must already exist as a directory; Git metadata or
other project markers are not required.  This repository's own root is
also a valid destination:

    tools/install_skill.sh . generic/pre-commit-documentation

Listing (`-l`), non-interactive installation, interactive installation
(`-i`) and help (`-h`, `-H`, `--help`) are mutually exclusive.
Combined operations are rejected without modifying files or starting
interactive selection.

### Destination layout and conflict handling

Selected skills are copied into `<project_root>/.agents/skills/<skill>`,
preserving each skill's definition, documents, companion scripts and
file permissions without rewriting paths inside skill files.  Copying
keeps installed skills self-contained in the destination project.

If `<project_root>/.agents/skills/<skill>` already exists, the
installer skips that skill, leaves its contents unchanged and prints a
warning to standard error.  Unselected skills are not installed, and
unrelated project files are preserved.

Each skill is installed independently; referenced skills are not
installed automatically.  After a successful installation, the script
prints advice naming any referenced available skills that are not yet
present at the destination.

Installation stages each skill copy beside the destination before
moving it into place.  If copying fails, the incomplete staging
directory is removed, any newly created empty `.agents` directories are
cleaned up when nothing was installed, and already-completed skills are
left intact.

### Exit statuses

* `0`: Success, including listing, help and installations where
  existing destination skills were skipped with warnings.
* `1`: Operational failure or interactive cancellation.
* `2`: Invalid command line, conflicting operations, invalid project
  root or invalid, ambiguous or excluded skill selection.

## Verification

Run syntax checks and the integration suites from the repository root:

    sh -n tools/issue.sh
    sh -n tests/integration/issue.sh
    sh tests/integration/issue.sh
    sh -n tools/install_skill.sh
    sh -n tests/integration/install_skill.sh
    sh tests/integration/install_skill.sh

The tests require a writable `TMPDIR` and use disposable directories
and repositories, not this project's tickets, skills or Git index.
Set `ISSUE_SHELL` or `INSTALL_SKILL_SHELL` to select another shell for
the corresponding tool.

The tool and tests are adopted from
[leadnum][upstream] at revision
`d1958a3a794f5e9d708ed8f8efb9e8d59972aaf1`.  Their temporary file
prefixes retain the upstream name.  Licensing terms are in
[LICENSE.txt](../LICENSE.txt).

[upstream]: https://github.com/upperstream/leadnum
