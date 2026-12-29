#!/bin/sh
# See LICENSE.txt for licensing terms.
# Exercise skill installation through the real script using disposable
# source and destination fixtures.

set -eu

fail()
{
	printf '%s\n' "ERROR: $*" >&2
	exit 1
}

root=$(CDPATH='' cd -P "$(dirname "$0")/../.." && pwd) || exit 1
program=${1:-$root/tools/install_skill.sh}
installer_shell=${INSTALL_SKILL_SHELL:-sh}
original_path=$PATH
[ "$#" -le 1 ] || fail "Usage: sh $0 [script]"
case $program in
/*) ;;
*) program=$PWD/$program ;;
esac
[ -f "$program" ] || fail "Script not found: $program"
command -v "$installer_shell" > /dev/null 2>&1 ||
	fail "Shell not found: $installer_shell"

[ -n "${TMPDIR:-}" ] || fail 'TMPDIR must name a disposable directory.'
umask 077
work=$TMPDIR/agent-skills-install.$$
mkdir "$work" || fail "Cannot create test directory: $work"
trap 'rm -rf "$work"' 0
trap 'exit 1' HUP INT TERM
work=$(CDPATH='' cd -P "$work" && pwd) || exit 1

LC_ALL=C
export LC_ALL

count=0
failed=0

# Build a disposable source repository fixture containing generic,
# agent-specific, referenced, ambiguous, and project-local .agents skills.
create_source_fixture()
{
	src=$1
	mkdir -p \
		"$src/tools" \
		"$src/.agents/skills/local-only" \
		"$src/.agents/skills/alpha" \
		"$src/generic/alpha" \
		"$src/generic/beta/references" \
		"$src/generic/gamma" \
		"$src/generic/shared" \
		"$src/antigravity/shared" \
		"$src/antigravity/tool-skill/scripts" \
		"$src/issues/open"

	cp -p "$program" "$src/tools/install_skill.sh"

	cat > "$src/.agents/skills/local-only/SKILL.md" <<'EOF'
---
name: local-only
description: Project-local skill that must never be installable.
---

Local-only source skill.
EOF

	cat > "$src/.agents/skills/alpha/SKILL.md" <<'EOF'
---
name: alpha
description: Repository-local alpha copy.
---

LOCAL ALPHA SENTINEL (must not be copied as a source skill).
EOF

	cat > "$src/generic/alpha/SKILL.md" <<'EOF'
---
name: alpha
description: Alpha reusable skill.
---

# Alpha

Load [beta][b] for companion guidance.

[b]: ../beta/SKILL.md
EOF

	cat > "$src/generic/beta/SKILL.md" <<'EOF'
---
name: beta
description: Beta reusable skill.
---

# Beta

See [guide](references/guide.md) and [gamma][g].

[g]: https://example.invalid/repo/generic/gamma/SKILL.md
EOF

	cat > "$src/generic/beta/references/guide.md" <<'EOF'
# Beta guide

See the [skill definition](../SKILL.md) for overview.
EOF

	cat > "$src/generic/gamma/SKILL.md" <<'EOF'
---
name: gamma
description: Standalone gamma skill.
---

# Gamma

Standalone skill with no external skill references.
EOF

	cat > "$src/generic/shared/SKILL.md" <<'EOF'
---
name: shared
description: Generic shared skill.
---

Generic shared content.
EOF

	cat > "$src/antigravity/shared/SKILL.md" <<'EOF'
---
name: shared
description: Antigravity shared skill.
---

Antigravity shared content.
EOF

	cat > "$src/antigravity/tool-skill/SKILL.md" <<'EOF'
---
name: tool-skill
description: Agent-specific skill with a script.
---

# Tool skill

Run `sh "<project_root>/.agents/skills/tool-skill/scripts/helper.sh"`.
See [local-only](../../.agents/skills/local-only/SKILL.md) and [gamma](../../generic/gamma/SKILL.md).
EOF

	cat > "$src/antigravity/tool-skill/scripts/helper.sh" <<'EOF'
#!/bin/sh
printf '%s\n' 'helper-ok'
EOF
	chmod +x "$src/antigravity/tool-skill/scripts/helper.sh"

	printf '%s\n' 'Not a skill.' > "$src/issues/open/20261228000000_note.md"
	printf '%s\n' 'Unrelated source note.' > "$src/README.md"
}

new_case()
{
	name=$1
	count=$((count + 1))
	case_home=$work/case.$count
	src_dir=$case_home/source
	dest_dir=$case_home/dest
	mkdir -p "$dest_dir" "$case_home/cwd"
	create_source_fixture "$src_dir"
	printf '%s\n' 'Unrelated project file.' > "$dest_dir/project.txt"
	: > "$case_home/input"
	cp -R "$dest_dir" "$case_home/expected_dest"
	cp -R "$src_dir" "$case_home/expected_src"
	run_prog=$src_dir/tools/install_skill.sh
	run_cwd=$case_home/cwd
	extra_path=
	ok=1
}

snapshot_dest()
{
	rm -rf "$case_home/expected_dest"
	cp -R "$dest_dir" "$case_home/expected_dest"
}

snapshot_src()
{
	rm -rf "$case_home/expected_src"
	cp -R "$src_dir" "$case_home/expected_src"
}

compare_trees()
{
	expected_tree=$1
	actual_tree=$2
	label=$3
	for pair in "expected:$expected_tree" "actual:$actual_tree"; do
		tag=${pair%%:*}
		dir=${pair#*:}
		(
			cd "$dir" || exit 1
			find . -type d -print | sort
			printf '%s\n' '-- Regular files --'
			find . -type f -print | sort
			printf '%s\n' '-- Other entries --'
			find . ! -type d ! -type f -print | sort
		) > "$case_home/$label.$tag.paths"
	done
	if ! cmp "$case_home/$label.expected.paths" \
		"$case_home/$label.actual.paths" >&2; then
		printf '  Unexpected %s tree entries.\n' "$label" >&2
		ok=0
		return
	fi
	if ! (
		cd "$expected_tree" || exit 1
		find . -type f -print |
		while IFS= read -r relpath; do
			cmp "$relpath" "$actual_tree/$relpath" || exit 1
		done
	) >&2; then
		printf '  Unexpected %s file contents.\n' "$label" >&2
		ok=0
	fi
}

check_dest()
{
	compare_trees "$case_home/expected_dest" "$dest_dir" dest
}

check_src()
{
	compare_trees "$case_home/expected_src" "$src_dir" src
}

run_expect()
{
	expected_status=$1
	shift
	status=0
	(
		cd "$run_cwd" || exit 1
		if [ -n "$extra_path" ]; then
			PATH=$extra_path:$original_path
		else
			PATH=$original_path
		fi
		export PATH
		sh -c 'printf "%s\n" "$$" > "$1"; shift; exec "$@"' sh \
			"$case_home/pid" "$installer_shell" "$run_prog" "$@"
	) < "$case_home/input" > "$case_home/stdout" \
		2> "$case_home/stderr" || status=$?
	if [ "$status" -ne "$expected_status" ]; then
		printf '  Expected status %s; got %s.\n' \
			"$expected_status" "$status" >&2
		printf '  stdout:\n' >&2
		cat "$case_home/stdout" >&2
		printf '  stderr:\n' >&2
		cat "$case_home/stderr" >&2
		ok=0
	fi
	if [ "$expected_status" -ne 0 ] && [ ! -s "$case_home/stderr" ]; then
		printf '%s\n' '  Expected an error or cancellation message on stderr.' >&2
		ok=0
	fi
}

assert_grep()
{
	pattern=$1
	file=$2
	msg=$3
	if ! grep -F -e "$pattern" "$file" > /dev/null; then
		printf '  %s (missing: %s)\n' "$msg" "$pattern" >&2
		ok=0
	fi
}

assert_not_grep()
{
	pattern=$1
	file=$2
	msg=$3
	if grep -F -e "$pattern" "$file" > /dev/null; then
		printf '  %s (unexpected: %s)\n' "$msg" "$pattern" >&2
		ok=0
	fi
}

finish_case()
{
	if [ "$ok" -eq 1 ]; then
		printf 'ok %s - %s\n' "$count" "$name"
	else
		printf 'not ok %s - %s\n' "$count" "$name"
		failed=$((failed + 1))
	fi
}

# --- Help options ---

for opt in -h -H --help; do
	new_case "$opt prints usage without modifying files"
	run_expect 0 "$opt"
	assert_grep 'Usage: install_skill.sh PROJECT_ROOT SKILL...' \
		"$case_home/stdout" 'Help must show usage.'
	if [ -s "$case_home/stderr" ]; then
		printf '%s\n' '  Help must not write to stderr.' >&2
		ok=0
	fi
	check_dest
	check_src
	finish_case
done

# --- Listing (-l, --list, and default no-argument invocation) ---

cat > "$work/expected-fixture-list" <<'EOF'
antigravity/shared
antigravity/tool-skill
generic/alpha
generic/beta
generic/gamma
generic/shared
EOF

for list_mode in none -l --list; do
	new_case "Listing with '$list_mode' prints available skills and excludes .agents"
	case $list_mode in
	none) run_expect 0 ;;
	*) run_expect 0 "$list_mode" ;;
	esac
	if ! cmp "$work/expected-fixture-list" "$case_home/stdout" >&2; then
		printf '%s\n' '  Listing output mismatch.' >&2
		ok=0
	fi
	if [ -s "$case_home/stderr" ]; then
		printf '%s\n' '  Listing must not write to stderr.' >&2
		ok=0
	fi
	assert_not_grep 'local-only' "$case_home/stdout" \
		'Listing must exclude .agents skills.'
	assert_not_grep '.agents' "$case_home/stdout" \
		'Listing must not mention .agents.'
	check_dest
	check_src
	finish_case
done

# --- Explicit non-interactive installation ---

new_case 'Explicit install copies single skill by qualified ID into non-Git directory'
run_expect 0 "$dest_dir" generic/gamma
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/gamma" "$case_home/expected_dest/.agents/skills/gamma"
check_dest
check_src
assert_grep 'Installed generic/gamma' "$case_home/stdout" \
	'Expected install confirmation.'
assert_not_grep 'Referenced skills' "$case_home/stdout" \
	'Standalone skill should not report referenced skills.'
if [ -s "$case_home/stderr" ]; then
	printf '%s\n' '  Unexpected stderr on clean install.' >&2
	ok=0
fi
finish_case

new_case 'Explicit install accepts unique bare skill name and copies documents and scripts'
run_expect 0 "$dest_dir" beta tool-skill
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/beta" "$case_home/expected_dest/.agents/skills/beta"
cp -R "$src_dir/antigravity/tool-skill" \
	"$case_home/expected_dest/.agents/skills/tool-skill"
check_dest
check_src
if [ ! -x "$dest_dir/.agents/skills/tool-skill/scripts/helper.sh" ]; then
	printf '%s\n' '  Installed script did not retain executable permission.' >&2
	ok=0
fi
assert_grep '<project_root>/.agents/skills/tool-skill/scripts/helper.sh' \
	"$dest_dir/.agents/skills/tool-skill/SKILL.md" \
	'Installer must not rewrite <project_root> placeholders.'
assert_grep 'generic/gamma (referenced by generic/beta)' "$case_home/stdout" \
	'Expected referenced-skill advice for beta -> gamma.'
assert_grep 'generic/gamma (referenced by antigravity/tool-skill)' \
	"$case_home/stdout" \
	'Expected referenced-skill advice for tool-skill -> gamma.'
assert_not_grep 'local-only' "$case_home/stdout" \
	'Must not advise project-local .agents skills.'
assert_not_grep 'generic/beta (referenced by generic/beta)' "$case_home/stdout" \
	'Skill-local ../SKILL.md must not trigger self-reference advice.'
finish_case

new_case 'Explicit install copies generic source skill, not source .agents copy'
run_expect 0 "$dest_dir" alpha
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/alpha" "$case_home/expected_dest/.agents/skills/alpha"
check_dest
check_src
assert_not_grep 'LOCAL ALPHA SENTINEL' \
	"$dest_dir/.agents/skills/alpha/SKILL.md" \
	'Must install from generic/, never from source .agents/.'
assert_grep 'generic/beta (referenced by generic/alpha)' "$case_home/stdout" \
	'Must advise about referenced skill beta without installing it.'
if [ -e "$dest_dir/.agents/skills/beta" ]; then
	printf '%s\n' '  Referenced skill beta must not be installed automatically.' >&2
	ok=0
fi
finish_case

new_case 'Installing referencing and referenced skill together suppresses redundant advice'
run_expect 0 "$dest_dir" generic/alpha generic/beta
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/alpha" "$case_home/expected_dest/.agents/skills/alpha"
cp -R "$src_dir/generic/beta" "$case_home/expected_dest/.agents/skills/beta"
check_dest
assert_not_grep 'generic/beta (referenced by generic/alpha)' \
	"$case_home/stdout" \
	'Must not advise about a referenced skill installed in the same run.'
assert_grep 'generic/gamma (referenced by generic/beta)' "$case_home/stdout" \
	'Must still advise about remaining uninstalled referenced skills.'
finish_case

new_case 'Duplicate skill operands in one invocation are deduplicated without warning'
run_expect 0 "$dest_dir" gamma generic/gamma
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/gamma" "$case_home/expected_dest/.agents/skills/gamma"
check_dest
if [ -s "$case_home/stderr" ]; then
	printf '%s\n' '  Duplicate operands should not emit skip warnings.' >&2
	ok=0
fi
finish_case

new_case 'Explicit install works with project root path containing spaces'
spaced_dest="$case_home/my project dir"
mkdir -p "$spaced_dest"
printf '%s\n' 'Keep me.' > "$spaced_dest/keep.txt"
dest_dir=$spaced_dest
snapshot_dest
run_expect 0 "$spaced_dest" generic/alpha
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/alpha" "$case_home/expected_dest/.agents/skills/alpha"
check_dest
assert_grep "'$spaced_dest'" "$case_home/stdout" \
	'Suggested command should quote project roots containing spaces.'
finish_case

# --- Existing destination skills (skip and warn) ---

new_case 'Existing destination skill is skipped unchanged with warning; new skill installs'
mkdir -p "$dest_dir/.agents/skills/alpha"
printf '%s\n' 'Custom existing alpha content.' \
	> "$dest_dir/.agents/skills/alpha/SKILL.md"
printf '%s\n' 'Extra local file.' \
	> "$dest_dir/.agents/skills/alpha/local.txt"
snapshot_dest
run_expect 0 "$dest_dir" generic/alpha generic/gamma
cp -R "$src_dir/generic/gamma" "$case_home/expected_dest/.agents/skills/gamma"
check_dest
assert_grep 'WARNING:' "$case_home/stderr" \
	'Skipped skill must produce a warning on stderr.'
assert_grep 'generic/alpha' "$case_home/stderr" \
	'Warning must name the skipped skill.'
assert_not_grep 'generic/beta' "$case_home/stdout" \
	'Skipped skill must not emit new referenced-skill advice.'
finish_case

new_case 'Existing regular file at skill destination is skipped unchanged with warning'
mkdir -p "$dest_dir/.agents/skills"
printf '%s\n' 'Existing regular file sentinel.' \
	> "$dest_dir/.agents/skills/gamma"
snapshot_dest
run_expect 0 "$dest_dir" generic/gamma
check_dest
assert_grep 'WARNING:' "$case_home/stderr" \
	'Existing file at skill target must produce a skip warning.'
finish_case

new_case 'Advice is omitted when referenced skill already exists at destination'
mkdir -p "$dest_dir/.agents/skills/beta"
printf '%s\n' 'Pre-existing beta.' > "$dest_dir/.agents/skills/beta/SKILL.md"
snapshot_dest
run_expect 0 "$dest_dir" generic/alpha
cp -R "$src_dir/generic/alpha" "$case_home/expected_dest/.agents/skills/alpha"
check_dest
assert_not_grep 'Referenced skills' "$case_home/stdout" \
	'Must not advise about a referenced skill already present at destination.'
finish_case

# --- Self-installation into disposable source repository's own root ---

new_case 'Source repository root is a valid destination and skips existing project-local skills'
run_cwd=$src_dir
run_expect 0 . generic/alpha generic/gamma
cp -R "$src_dir/generic/gamma" "$case_home/expected_src/.agents/skills/gamma"
check_src
assert_grep 'WARNING:' "$case_home/stderr" \
	'Self-install must warn when skipping existing .agents/skills/alpha.'
assert_grep 'LOCAL ALPHA SENTINEL' "$src_dir/.agents/skills/alpha/SKILL.md" \
	'Self-install must preserve existing project-local skill unchanged.'
assert_grep 'Installed generic/gamma' "$case_home/stdout" \
	'Self-install must install non-existing available skill.'
finish_case

# --- Source .agents/ exclusion in explicit mode ---

for bad_local in local-only .agents/skills/local-only .agents/local-only \
	.agents/skills/alpha .agents; do
	new_case "Explicit install rejects source .agents skill: $bad_local"
	run_expect 2 "$dest_dir" "$bad_local"
	check_dest
	check_src
	finish_case
done

# --- Interactive selection and cancellation ---

new_case 'Interactive mode installs multiple selected skills by numbers and names'
# Available list order:
# 1) antigravity/shared
# 2) antigravity/tool-skill
# 3) generic/alpha
# 4) generic/beta
# 5) generic/gamma
# 6) generic/shared
printf '%s\n' '3, 5' > "$case_home/input"
run_expect 0 -i "$dest_dir"
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/alpha" "$case_home/expected_dest/.agents/skills/alpha"
cp -R "$src_dir/generic/gamma" "$case_home/expected_dest/.agents/skills/gamma"
check_dest
assert_grep 'Available skills:' "$case_home/stderr" \
	'Interactive mode must list available skills.'
assert_not_grep 'local-only' "$case_home/stderr" \
	'Interactive mode must exclude source .agents skills.'
assert_grep 'generic/beta (referenced by generic/alpha)' "$case_home/stdout" \
	'Interactive install must emit referenced-skill advice.'
finish_case

new_case 'Interactive mode supports range selection and retries after invalid input'
printf '%s\n' '99' 'local-only' '2-3' > "$case_home/input"
run_expect 0 --interactive "$dest_dir"
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/antigravity/tool-skill" \
	"$case_home/expected_dest/.agents/skills/tool-skill"
cp -R "$src_dir/generic/alpha" "$case_home/expected_dest/.agents/skills/alpha"
check_dest
assert_grep 'Selection out of range: 99' "$case_home/stderr" \
	'Interactive mode should diagnose out-of-range selection.'
assert_grep 'local-only' "$case_home/stderr" \
	'Interactive mode should diagnose excluded .agents selection.'
finish_case

new_case 'Interactive mode select-all installs all available skills and rejects collisions'
rm -rf "$src_dir/antigravity/shared"
snapshot_src
printf '%s\n' 'a' > "$case_home/input"
run_expect 0 -i "$dest_dir"
mkdir -p "$case_home/expected_dest/.agents/skills"
for s in antigravity/tool-skill generic/alpha generic/beta generic/gamma generic/shared; do
	cp -R "$src_dir/$s" "$case_home/expected_dest/.agents/skills/${s#*/}"
done
check_dest
assert_not_grep 'Referenced skills' "$case_home/stdout" \
	'Installing all skills should leave no uninstalled references.'
finish_case

new_case 'Interactive mode select-all rejects colliding skill basenames without changes'
printf '%s\n' 'a' > "$case_home/input"
run_expect 1 -i "$dest_dir"
assert_grep 'Conflicting destination name' "$case_home/stderr" \
	'Select-all with colliding basenames must report the conflict.'
check_dest
finish_case

new_case 'Interactive mode skips existing destination skill with warning'
mkdir -p "$dest_dir/.agents/skills/gamma"
printf '%s\n' 'Keep gamma.' > "$dest_dir/.agents/skills/gamma/SKILL.md"
snapshot_dest
printf '%s\n' 'gamma generic/alpha' > "$case_home/input"
run_expect 0 -i "$dest_dir"
cp -R "$src_dir/generic/alpha" "$case_home/expected_dest/.agents/skills/alpha"
check_dest
assert_grep '[already exists]' "$case_home/stderr" \
	'Interactive menu should indicate already-existing skills.'
assert_grep 'WARNING:' "$case_home/stderr" \
	'Interactive install must warn when skipping existing skill.'
finish_case

new_case 'Interactive mode cancellation with q leaves destination unchanged'
printf '%s\n' 'q' > "$case_home/input"
run_expect 1 -i "$dest_dir"
check_dest
check_src
finish_case

new_case 'Interactive mode cancellation on EOF leaves destination unchanged'
: > "$case_home/input"
run_expect 1 -i "$dest_dir"
check_dest
check_src
finish_case

new_case 'Interactive mode invalid selection followed by EOF leaves destination unchanged'
printf '%s\n' '0' 'bad-skill' > "$case_home/input"
run_expect 1 -i "$dest_dir"
check_dest
check_src
finish_case

new_case 'Interactive mode SIGINT cancellation leaves destination unchanged'
rm "$case_home/input"
mkfifo "$case_home/input"
(
	exec 3> "$case_home/input"
	attempt=0
	while [ "$attempt" -lt 10 ]; do
		if [ -s "$case_home/pid" ] && [ -s "$case_home/stderr" ] &&
			grep -F -e 'Select skills' "$case_home/stderr" > /dev/null; then
			IFS= read -r target_pid < "$case_home/pid"
			kill -s INT "$target_pid"
			exec 3>&-
			exit 0
		fi
		attempt=$((attempt + 1))
		sleep 1
	done
	printf '%s\n' 'Did not observe interactive prompt.' >&2
	exec 3>&-
	exit 1
) > "$case_home/sender.stdout" 2> "$case_home/sender.stderr" &
sender=$!
run_expect 1 -i "$dest_dir"
if ! wait "$sender"; then
	cat "$case_home/sender.stderr" >&2
	ok=0
fi
check_dest
check_src
finish_case

# --- Conflicting operations and invalid CLI invocations ---

reject_cli()
{
	case_desc=$1
	shift
	new_case "$case_desc"
	printf '%s\n' '1' > "$case_home/input"
	# Replace literal DEST token with the freshly created case destination.
	set -- "$@"
	arg_count=$#
	i=0
	while [ "$i" -lt "$arg_count" ]; do
		arg=$1
		shift
		if [ "$arg" = DEST ]; then
			set -- "$@" "$dest_dir"
		else
			set -- "$@" "$arg"
		fi
		i=$((i + 1))
	done
	run_expect 2 "$@"
	if [ -s "$case_home/stdout" ]; then
		printf '%s\n' '  Rejected invocation must not write to stdout.' >&2
		ok=0
	fi
	assert_not_grep 'Available skills:' "$case_home/stderr" \
		'Rejected invocation must not start interactive selection.'
	check_dest
	check_src
	finish_case
}

reject_cli 'Reject -i combined with -l' -i -l
reject_cli 'Reject -l combined with -i' -l -i
reject_cli 'Reject --interactive combined with --list' --interactive --list
reject_cli 'Reject -l with project root operand' -l DEST
reject_cli 'Reject -l with project root and skill operands' -l DEST alpha
reject_cli 'Reject -i without project root' -i
reject_cli 'Reject -i with explicit skill operand' -i DEST alpha
reject_cli 'Reject project root without skills in non-interactive mode' DEST
reject_cli 'Reject bare -- without operands' --
reject_cli 'Reject -h combined with -i' -h -i
reject_cli 'Reject -h combined with -l' -h -l
reject_cli 'Reject -h with operands' -h DEST
reject_cli 'Reject unknown short option' -z
reject_cli 'Reject unknown long option' --unknown
reject_cli 'Reject option with value' --help=yes

# --- Invalid project roots and skill selections ---

new_case 'Reject nonexistent project root in non-interactive mode'
run_expect 2 "$case_home/no-such-dir" alpha
if [ -e "$case_home/no-such-dir" ]; then
	printf '%s\n' '  Installer must not create a missing project root.' >&2
	ok=0
fi
finish_case

new_case 'Reject nonexistent project root in interactive mode before prompting'
printf '%s\n' '1' > "$case_home/input"
run_expect 2 -i "$case_home/no-such-dir"
assert_not_grep 'Available skills:' "$case_home/stderr" \
	'Must reject invalid project root before interactive prompt.'
if [ -e "$case_home/no-such-dir" ]; then
	printf '%s\n' '  Installer must not create a missing project root.' >&2
	ok=0
fi
finish_case

new_case 'Reject non-directory project root in non-interactive and interactive modes'
printf '%s\n' 'File sentinel.' > "$case_home/not-a-dir"
run_expect 2 "$case_home/not-a-dir" alpha
printf '%s\n' '1' > "$case_home/input"
run_expect 2 -i "$case_home/not-a-dir"
assert_not_grep 'Available skills:' "$case_home/stderr" \
	'Must reject non-directory project root before interactive prompt.'
assert_grep 'File sentinel.' "$case_home/not-a-dir" \
	'Non-directory project root file must remain unchanged.'
finish_case

reject_cli 'Reject empty project root' '' alpha
reject_cli 'Reject unknown skill' DEST no-such-skill
reject_cli 'Reject unknown qualified skill' DEST generic/no-such-skill
reject_cli 'Reject empty skill operand' DEST ''
reject_cli 'Reject path traversal skill operand' DEST '../generic/alpha'
reject_cli 'Reject ambiguous bare skill name' DEST shared
reject_cli 'Reject destination basename collision in same invocation' \
	DEST generic/shared antigravity/shared
reject_cli 'Reject mixed valid and invalid skills without installing anything' \
	DEST generic/gamma no-such-skill

new_case 'Qualified IDs disambiguate skills sharing a basename'
run_expect 0 "$dest_dir" antigravity/shared
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/antigravity/shared" \
	"$case_home/expected_dest/.agents/skills/shared"
check_dest
assert_grep 'Antigravity shared content.' \
	"$dest_dir/.agents/skills/shared/SKILL.md" \
	'Expected antigravity/shared content.'
finish_case

# --- Operational and partial failure handling ---

new_case 'Obstructed .agents regular file fails cleanly without altering unrelated files'
printf '%s\n' 'Obstructed .agents file.' > "$dest_dir/.agents"
snapshot_dest
run_expect 1 "$dest_dir" generic/gamma
check_dest
finish_case

new_case 'Obstructed .agents/skills regular file fails cleanly without altering unrelated files'
mkdir -p "$dest_dir/.agents"
printf '%s\n' 'Obstructed skills file.' > "$dest_dir/.agents/skills"
snapshot_dest
run_expect 1 "$dest_dir" generic/gamma
check_dest
finish_case

new_case 'Copy failure on first skill cleans up newly created directories and staging'
mkdir -p "$case_home/bin"
cat > "$case_home/bin/cp" <<'EOF'
#!/bin/sh
printf '%s\n' 'simulated cp failure' >&2
exit 1
EOF
chmod +x "$case_home/bin/cp"
extra_path=$case_home/bin
run_expect 1 "$dest_dir" generic/gamma
check_dest
finish_case

new_case 'Partial failure on second skill leaves first installed and no partial second skill'
mkdir -p "$case_home/bin"
real_cp=$(command -v cp)
cat > "$case_home/bin/cp" <<EOF
#!/bin/sh
for arg in "\$@"; do
	case \$arg in
	*/alpha)
		printf '%s\n' 'simulated cp failure on alpha' >&2
		exit 1
		;;
	esac
done
exec "$real_cp" "\$@"
EOF
chmod +x "$case_home/bin/cp"
extra_path=$case_home/bin
run_expect 1 "$dest_dir" generic/gamma generic/alpha
mkdir -p "$case_home/expected_dest/.agents/skills"
cp -R "$src_dir/generic/gamma" "$case_home/expected_dest/.agents/skills/gamma"
check_dest
finish_case

# --- Real repository smoke test (read-only on real repo, disposable dest) ---

new_case 'Real repository listing excludes .agents and installs into disposable destination'
run_prog=$program
run_expect 0 -l
assert_grep 'antigravity/export-conversation' "$case_home/stdout" \
	'Real repo listing must include antigravity/export-conversation.'
assert_grep 'generic/document-standards' "$case_home/stdout" \
	'Real repo listing must include generic/document-standards.'
assert_not_grep '.agents' "$case_home/stdout" \
	'Real repo listing must exclude .agents.'
run_expect 0 "$dest_dir" generic/document-standards antigravity/export-conversation
if [ ! -f "$dest_dir/.agents/skills/document-standards/SKILL.md" ] ||
	[ ! -f "$dest_dir/.agents/skills/export-conversation/SKILL.md" ] ||
	[ ! -f "$dest_dir/.agents/skills/export-conversation/scripts/export_conversation.js" ]; then
	printf '%s\n' '  Expected real repo skills and companion script at destination.' >&2
	ok=0
fi
assert_grep 'generic/vcs-commit-message-standards (referenced by generic/document-standards)' \
	"$case_home/stdout" \
	'Real document-standards install must advise about vcs-commit-message-standards.'
if [ -e "$dest_dir/.agents/skills/vcs-commit-message-standards" ]; then
	printf '%s\n' '  Referenced skill must not be auto-installed.' >&2
	ok=0
fi
finish_case

printf '1..%s\n' "$count"
if [ "$failed" -ne 0 ]; then
	printf '%s of %s tests failed.\n' "$failed" "$count" >&2
	exit 1
fi
