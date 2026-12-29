#!/bin/sh
# See LICENSE.txt for licensing terms.

usage()
{
	printf '%s\n' \
		'Usage: install_skill.sh PROJECT_ROOT SKILL...' \
		'       install_skill.sh -i PROJECT_ROOT' \
		'       install_skill.sh -l' \
		'       install_skill.sh' \
		'       install_skill.sh -h | -H | --help' \
		'' \
		'Install selected skills into PROJECT_ROOT/.agents/skills.' \
		'' \
		'Modes (mutually exclusive):' \
		'  PROJECT_ROOT SKILL...  Install one or more skills non-interactively.' \
		'  -i, --interactive      Choose skills interactively before installing.' \
		'  -l, --list             List available skills and exit (default when' \
		'                         invoked without parameters or options).' \
		'  -h, -H, --help         Show this help text and exit.' \
		'' \
		'Skills are identified as CATEGORY/SKILL (for example,' \
		'generic/document-standards or antigravity/export-conversation).' \
		'A bare SKILL name is accepted when it uniquely matches one' \
		'available skill.  Source skills under .agents/ are project-local' \
		'and are never listed or installable.' \
		'' \
		'PROJECT_ROOT must already exist as a directory; Git or other' \
		'project markers are not required.  Existing skills at the' \
		'destination are skipped unchanged with a warning.  Referenced' \
		'skills are reported after installation without being installed.' \
		'' \
		'Exit statuses:' \
		'  0  Success (including when existing destination skills are skipped).' \
		'  1  Operational failure or interactive cancellation.' \
		'  2  Invalid command line, destination, or skill selection.'
}

error()
{
	printf 'install_skill.sh: ERROR: %s\n' "$2" >&2
	exit "$1"
}

warn()
{
	printf 'install_skill.sh: WARNING: %s\n' "$1" >&2
}

shell_quote()
{
	case $1 in
	''|*[!A-Za-z0-9_./:-]*)
		printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
		;;
	*)
		printf '%s' "$1"
		;;
	esac
}

nl='
'

resolve_source_root()
{
	script_path=$0
	case $script_path in
	*/*) ;;
	*)
		resolved_script=$(command -v "$script_path" 2>/dev/null) ||
			resolved_script=$script_path
		script_path=$resolved_script
		;;
	esac
	script_dir=$(CDPATH='' cd -P "$(dirname "$script_path")" && pwd -P) ||
		error 1 'Cannot resolve the installer directory.'
	source_root=$(CDPATH='' cd -P "$script_dir/.." && pwd -P) ||
		error 1 'Cannot resolve the skill repository root.'
}

# Discover available skills in CATEGORY/SKILL layout, excluding .agents/
# and any dot-prefixed directories.
discover_skills()
{
	raw_skills=
	for category_dir in "$source_root"/*; do
		[ -d "$category_dir" ] || continue
		category=${category_dir##*/}
		case $category in
		.*|.agents) continue ;;
		esac
		for skill_dir in "$category_dir"/*; do
			[ -d "$skill_dir" ] || continue
			skill_name=${skill_dir##*/}
			case $skill_name in
			.*) continue ;;
			esac
			[ -f "$skill_dir/SKILL.md" ] || continue
			if [ -z "$raw_skills" ]; then
				raw_skills=$category/$skill_name
			else
				raw_skills=$raw_skills$nl$category/$skill_name
			fi
		done
	done
	if [ -n "$raw_skills" ]; then
		available_skills=$(printf '%s\n' "$raw_skills" | LC_ALL=C sort) ||
			error 1 'Cannot sort available skills.'
	else
		available_skills=
	fi
}

list_skills()
{
	[ -n "$available_skills" ] || return 0
	printf '%s\n' "$available_skills"
}

# Check whether a skill exists only under source .agents/ (for diagnostics).
is_source_local_skill()
{
	[ -f "$source_root/.agents/skills/$1/SKILL.md" ] ||
		[ -f "$source_root/.agents/$1/SKILL.md" ]
}

# Resolve one user-supplied skill specifier to a canonical CATEGORY/SKILL ID.
# Sets resolved_skill on success; sets resolve_err and returns 1 on failure.
resolve_skill()
{
	rs_spec=$1
	resolved_skill=
	resolve_err=

	case $rs_spec in
	'')
		resolve_err='Skill name must not be empty.'
		return 1
		;;
	.agents|.agents/*|*/.agents|*/.agents/*)
		resolve_err="Source skills under .agents/ are project-local and cannot be installed: $rs_spec"
		return 1
		;;
	/*|*/|..|../*|*/..|*/../*|*"$nl"*)
		resolve_err="Invalid skill identifier: $rs_spec"
		return 1
		;;
	*/*/*)
		resolve_err="Invalid skill identifier: $rs_spec"
		return 1
		;;
	*/*)
		rs_ifs=$IFS
		IFS=$nl
		for rs_cand in $available_skills; do
			if [ "$rs_cand" = "$rs_spec" ]; then
				resolved_skill=$rs_cand
				break
			fi
		done
		IFS=$rs_ifs
		if [ -z "$resolved_skill" ]; then
			resolve_err="Unknown skill: $rs_spec"
			return 1
		fi
		return 0
		;;
	*)
		rs_count=0
		rs_matches=
		rs_ifs=$IFS
		IFS=$nl
		for rs_cand in $available_skills; do
			rs_name=${rs_cand#*/}
			if [ "$rs_name" = "$rs_spec" ]; then
				rs_count=$((rs_count + 1))
				resolved_skill=$rs_cand
				if [ -z "$rs_matches" ]; then
					rs_matches=$rs_cand
				else
					rs_matches="$rs_matches, $rs_cand"
				fi
			fi
		done
		IFS=$rs_ifs
		if [ "$rs_count" -eq 1 ]; then
			return 0
		elif [ "$rs_count" -gt 1 ]; then
			resolved_skill=
			resolve_err="Ambiguous skill '$rs_spec'; specify one of: $rs_matches"
			return 1
		elif is_source_local_skill "$rs_spec"; then
			resolve_err="Skill '$rs_spec' exists only under source .agents/ and cannot be installed."
			return 1
		else
			resolve_err="Unknown skill: $rs_spec"
			return 1
		fi
		;;
	esac
}

# Add a canonical skill ID to selected_skills if not already present.
# Rejects destination basename collisions across different categories.
add_selected_skill()
{
	add_id=$1
	add_name=${add_id#*/}
	select_err=

	add_ifs=$IFS
	IFS=$nl
	for add_existing in $selected_skills; do
		if [ "$add_existing" = "$add_id" ]; then
			IFS=$add_ifs
			return 0
		fi
		add_existing_name=${add_existing#*/}
		if [ "$add_existing_name" = "$add_name" ]; then
			IFS=$add_ifs
			select_err="Conflicting destination name '$add_name' from '$add_existing' and '$add_id'."
			return 1
		fi
	done
	IFS=$add_ifs

	if [ -z "$selected_skills" ]; then
		selected_skills=$add_id
	else
		selected_skills=$selected_skills$nl$add_id
	fi
	return 0
}

# Look up the Nth (1-based) skill in available_skills.
skill_by_index()
{
	sbi_want=$1
	sbi_cur=0
	indexed_skill=
	sbi_ifs=$IFS
	IFS=$nl
	for sbi_cand in $available_skills; do
		sbi_cur=$((sbi_cur + 1))
		if [ "$sbi_cur" -eq "$sbi_want" ]; then
			indexed_skill=$sbi_cand
			break
		fi
	done
	IFS=$sbi_ifs
	[ -n "$indexed_skill" ]
}

# Positive decimal integer without leading zeroes (avoids octal arithmetic).
is_positive_int()
{
	case $1 in
	''|0*|*[!0123456789]*) return 1 ;;
	esac
	return 0
}

# Validate PROJECT_ROOT and resolve its physical path.
validate_project_root()
{
	project_root_arg=$1
	[ -n "$project_root_arg" ] ||
		error 2 'PROJECT_ROOT must not be empty.'
	if [ ! -e "$project_root_arg" ]; then
		error 2 "Project root does not exist: $project_root_arg"
	fi
	if [ ! -d "$project_root_arg" ]; then
		error 2 "Project root is not a directory: $project_root_arg"
	fi
	dest_root=$(CDPATH='' cd -P "$project_root_arg" && pwd -P) ||
		error 1 "Cannot access project root: $project_root_arg"
	case $dest_root in
	/) dest_agents=/.agents ;;
	*) dest_agents=$dest_root/.agents ;;
	esac
	dest_skills=$dest_agents/skills
}

# Interactive numbered multi-select menu on stderr/stdin.
select_interactively()
{
	[ -n "$available_skills" ] ||
		error 1 'No installable skills were found.'

	total_skills=0
	printf '%s\n' 'Available skills:' >&2
	si_ifs=$IFS
	IFS=$nl
	for si_cand in $available_skills; do
		total_skills=$((total_skills + 1))
		si_name=${si_cand#*/}
		si_marker=
		if [ -e "$dest_skills/$si_name" ] ||
			[ -L "$dest_skills/$si_name" ]; then
			si_marker=' [already exists]'
		fi
		printf '  %d) %s%s\n' "$total_skills" "$si_cand" "$si_marker" >&2
	done
	IFS=$si_ifs

	while :; do
		printf '%s' \
			"Select skills by number or name (comma/space-separated, 'a' for all, 'q' to cancel): " >&2
		IFS= read -r si_reply || error 1 'Skill installation cancelled.'

		si_trimmed=$(printf '%s\n' "$si_reply" |
			sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
		case $si_trimmed in
		'')
			printf '%s\n' \
				"Please enter at least one skill, or 'q' to cancel." >&2
			continue
			;;
		q|Q|quit|QUIT|Quit)
			error 1 'Skill installation cancelled.'
			;;
		esac

		selected_skills=
		si_ok=1
		si_tokens=$(printf '%s\n' "$si_trimmed" | tr ',' ' ')

		# Globbing is disabled globally after discover_skills.
		# shellcheck disable=SC2086
		set -- $si_tokens

		if [ "$#" -eq 0 ]; then
			printf '%s\n' \
				"Please enter at least one skill, or 'q' to cancel." >&2
			continue
		fi

		for si_token in "$@"; do
			case $si_token in
			a|A|all|ALL|All)
				si_ifs=$IFS
				IFS=$nl
				for si_all_cand in $available_skills; do
					if ! add_selected_skill "$si_all_cand"; then
						printf 'install_skill.sh: ERROR: %s\n' \
							"$select_err" >&2
						si_ok=0
						break
					fi
				done
				IFS=$si_ifs
				[ "$si_ok" -eq 1 ] || break
				;;
			*-*)
				si_start=${si_token%%-*}
				si_end=${si_token#*-}
				if is_positive_int "$si_start" &&
					is_positive_int "$si_end"; then
					if [ "$si_start" -gt "$si_end" ] ||
						[ "$si_end" -gt "$total_skills" ]; then
						printf 'install_skill.sh: ERROR: Invalid selection range: %s\n' \
							"$si_token" >&2
						si_ok=0
						break
					fi
					si_idx=$si_start
					while [ "$si_idx" -le "$si_end" ]; do
						skill_by_index "$si_idx"
						if ! add_selected_skill "$indexed_skill"; then
							printf 'install_skill.sh: ERROR: %s\n' \
								"$select_err" >&2
							si_ok=0
							break
						fi
						si_idx=$((si_idx + 1))
					done
					[ "$si_ok" -eq 1 ] || break
				else
					if ! resolve_skill "$si_token"; then
						printf 'install_skill.sh: ERROR: %s\n' \
							"$resolve_err" >&2
						si_ok=0
						break
					fi
					if ! add_selected_skill "$resolved_skill"; then
						printf 'install_skill.sh: ERROR: %s\n' \
							"$select_err" >&2
						si_ok=0
						break
					fi
				fi
				;;
			*)
				if is_positive_int "$si_token"; then
					if [ "$si_token" -gt "$total_skills" ]; then
						printf 'install_skill.sh: ERROR: Selection out of range: %s\n' \
							"$si_token" >&2
						si_ok=0
						break
					fi
					skill_by_index "$si_token"
					if ! add_selected_skill "$indexed_skill"; then
						printf 'install_skill.sh: ERROR: %s\n' \
							"$select_err" >&2
						si_ok=0
						break
					fi
				else
					if ! resolve_skill "$si_token"; then
						printf 'install_skill.sh: ERROR: %s\n' \
							"$resolve_err" >&2
						si_ok=0
						break
					fi
					if ! add_selected_skill "$resolved_skill"; then
						printf 'install_skill.sh: ERROR: %s\n' \
							"$select_err" >&2
						si_ok=0
						break
					fi
				fi
				;;
			esac
		done

		if [ "$si_ok" -eq 1 ] && [ -n "$selected_skills" ]; then
			break
		fi
	done
}

# Extract referenced available skills from Markdown files in a skill.
# Outputs matching canonical CATEGORY/SKILL IDs, one per line.
find_referenced_skills()
{
	frs_src_id=$1
	frs_src_cat=${frs_src_id%%/*}
	frs_src_dir=$source_root/$frs_src_id

	frs_raw=$(
		find "$frs_src_dir" -type f -name '*.md' -print |
		while IFS= read -r frs_md; do
			awk '
			{
				rest = $0
				while (match(rest, /([A-Za-z0-9._-]+\/)?[A-Za-z0-9._-]+\/SKILL\.md/)) {
					tok = substr(rest, RSTART, RLENGTH)
					rest = substr(rest, RSTART + RLENGTH)
					sub(/\/SKILL\.md$/, "", tok)
					print tok
				}
			}
			' "$frs_md"
		done
	)
	[ -n "$frs_raw" ] || return 0

	frs_found=
	frs_ifs=$IFS
	IFS=$nl
	for frs_tok in $frs_raw; do
		case $frs_tok in
		.|..|*/.|*/..) continue ;;
		esac
		frs_matched=
		case $frs_tok in
		*/*)
			frs_parent=${frs_tok%%/*}
			frs_name=${frs_tok#*/}
			for frs_cand in $available_skills; do
				if [ "$frs_cand" = "$frs_tok" ]; then
					frs_matched=$frs_cand
					break
				fi
			done
			if [ -z "$frs_matched" ]; then
				frs_same=$frs_src_cat/$frs_name
				for frs_cand in $available_skills; do
					if [ "$frs_cand" = "$frs_same" ]; then
						frs_matched=$frs_cand
						break
					fi
				done
			fi
			if [ -z "$frs_matched" ] && [ "$frs_parent" != .agents ]; then
				for frs_cand in $available_skills; do
					if [ "${frs_cand#*/}" = "$frs_name" ]; then
						if [ -z "$frs_matched" ]; then
							frs_matched=$frs_cand
						else
							frs_matched=$frs_matched$nl$frs_cand
						fi
					fi
				done
			fi
			;;
		*)
			frs_same=$frs_src_cat/$frs_tok
			for frs_cand in $available_skills; do
				if [ "$frs_cand" = "$frs_same" ]; then
					frs_matched=$frs_cand
					break
				fi
			done
			if [ -z "$frs_matched" ]; then
				for frs_cand in $available_skills; do
					if [ "${frs_cand#*/}" = "$frs_tok" ]; then
						if [ -z "$frs_matched" ]; then
							frs_matched=$frs_cand
						else
							frs_matched=$frs_matched$nl$frs_cand
						fi
					fi
				done
			fi
			;;
		esac
		for frs_m in $frs_matched; do
			[ "$frs_m" != "$frs_src_id" ] || continue
			if [ -z "$frs_found" ]; then
				frs_found=$frs_m
			else
				frs_found=$frs_found$nl$frs_m
			fi
		done
	done
	IFS=$frs_ifs

	[ -n "$frs_found" ] || return 0
	printf '%s\n' "$frs_found" | LC_ALL=C sort -u
}

# Report referenced skills that were not installed and are absent from
# the destination.
advise_referenced_skills()
{
	[ -n "$installed_skills" ] || return 0
	adv_lines=
	adv_ids=

	adv_ifs=$IFS
	IFS=$nl
	for adv_inst in $installed_skills; do
		adv_refs=$(find_referenced_skills "$adv_inst")
		[ -n "$adv_refs" ] || continue
		for adv_ref in $adv_refs; do
			adv_ref_name=${adv_ref#*/}
			if [ -e "$dest_skills/$adv_ref_name" ] ||
				[ -L "$dest_skills/$adv_ref_name" ]; then
				continue
			fi
			adv_line="  $adv_ref (referenced by $adv_inst)"
			if [ -z "$adv_lines" ]; then
				adv_lines=$adv_line
			else
				adv_lines=$adv_lines$nl$adv_line
			fi
			if [ -z "$adv_ids" ]; then
				adv_ids=$adv_ref
			else
				adv_ids=$adv_ids$nl$adv_ref
			fi
		done
	done
	IFS=$adv_ifs

	[ -n "$adv_lines" ] || return 0
	adv_unique=$(printf '%s\n' "$adv_ids" | LC_ALL=C sort -u)
	adv_quoted_dest=$(shell_quote "$project_root_arg")
	printf '%s\n' 'Referenced skills (not installed automatically):'
	printf '%s\n' "$adv_lines"
	printf 'To install them, run: install_skill.sh %s' "$adv_quoted_dest"
	adv_ifs=$IFS
	IFS=$nl
	for adv_uid in $adv_unique; do
		printf ' %s' "$adv_uid"
	done
	IFS=$adv_ifs
	printf '\n'
}

stage_dir=
created_agents=0
created_skills=0
installed_count=0
cancelled=0

# Invoked indirectly by the exit trap.
# shellcheck disable=SC2329
cleanup()
{
	[ -z "$stage_dir" ] || rm -rf "$stage_dir"
	if [ "$installed_count" -eq 0 ]; then
		[ "$created_skills" -eq 0 ] || rmdir "$dest_skills" 2>/dev/null
		[ "$created_agents" -eq 0 ] || rmdir "$dest_agents" 2>/dev/null
	fi
}

install_selected_skills()
{
	if [ -e "$dest_agents" ] || [ -L "$dest_agents" ]; then
		[ -d "$dest_agents" ] ||
			error 1 "Destination path is not a directory: $dest_agents"
	fi
	if [ -e "$dest_skills" ] || [ -L "$dest_skills" ]; then
		[ -d "$dest_skills" ] ||
			error 1 "Destination path is not a directory: $dest_skills"
	fi

	trap 'cleanup' 0
	trap 'cancelled=1' HUP INT TERM

	installed_skills=
	inst_ifs=$IFS
	IFS=$nl
	for inst_id in $selected_skills; do
		[ "$cancelled" -eq 0 ] || error 1 'Skill installation cancelled.'
		inst_name=${inst_id#*/}
		inst_target=$dest_skills/$inst_name

		if [ -e "$inst_target" ] || [ -L "$inst_target" ]; then
			warn "Skipping '$inst_id'; destination already exists: $inst_target"
			continue
		fi

		if [ ! -d "$dest_agents" ]; then
			mkdir "$dest_agents" ||
				error 1 "Cannot create directory: $dest_agents"
			created_agents=1
		fi
		if [ ! -d "$dest_skills" ]; then
			mkdir "$dest_skills" ||
				error 1 "Cannot create directory: $dest_skills"
			created_skills=1
		fi

		stage_dir=$dest_skills/.install_skill.$$
		mkdir "$stage_dir" ||
			error 1 "Cannot create staging directory: $stage_dir"

		if ! cp -R -p "$source_root/$inst_id" "$stage_dir/$inst_name"; then
			error 1 "Cannot copy skill '$inst_id' to destination."
		fi

		[ "$cancelled" -eq 0 ] || error 1 'Skill installation cancelled.'

		if [ -e "$inst_target" ] || [ -L "$inst_target" ]; then
			rm -rf "$stage_dir"
			stage_dir=
			warn "Skipping '$inst_id'; destination already exists: $inst_target"
			continue
		fi

		if ! mv "$stage_dir/$inst_name" "$inst_target"; then
			error 1 "Cannot publish skill '$inst_id' to '$inst_target'."
		fi
		rmdir "$stage_dir" ||
			error 1 "Cannot remove staging directory: $stage_dir"
		stage_dir=

		installed_count=$((installed_count + 1))
		if [ -z "$installed_skills" ]; then
			installed_skills=$inst_id
		else
			installed_skills=$installed_skills$nl$inst_id
		fi
		printf 'Installed %s -> %s\n' "$inst_id" "$inst_target"
	done
	IFS=$inst_ifs

	[ "$cancelled" -eq 0 ] || error 1 'Skill installation cancelled.'
	advise_referenced_skills
}

LC_ALL=C
export LC_ALL

saw_args=$#
opt_list=0
opt_interactive=0
opt_help=0

OPTIND=1
while getopts ':ilhH-:' option; do
	case $option in
	i) opt_interactive=1 ;;
	l) opt_list=1 ;;
	h|H) opt_help=1 ;;
	-)
		case $OPTARG in
		help) opt_help=1 ;;
		interactive) opt_interactive=1 ;;
		list) opt_list=1 ;;
		*) error 2 "Unknown option: --$OPTARG" ;;
		esac
		;;
	\?|:) error 2 "Invalid option: -$OPTARG" ;;
	esac
done
shift "$((OPTIND - 1))"

if [ "$opt_help" -eq 1 ]; then
	if [ "$opt_list" -eq 1 ] || [ "$opt_interactive" -eq 1 ]; then
		error 2 'Help cannot be combined with other operations.'
	fi
	if [ "$#" -ne 0 ]; then
		error 2 'Help does not accept operands.'
	fi
	usage
	exit 0
fi

if [ "$opt_list" -eq 1 ] && [ "$opt_interactive" -eq 1 ]; then
	error 2 'Options -i and -l cannot be combined.'
fi

resolve_source_root
discover_skills
set -f

if [ "$opt_list" -eq 1 ] || [ "$saw_args" -eq 0 ]; then
	if [ "$#" -ne 0 ]; then
		error 2 'Option -l does not accept operands.'
	fi
	list_skills
	exit 0
fi

if [ "$opt_interactive" -eq 1 ]; then
	if [ "$#" -eq 0 ]; then
		error 2 'Interactive installation requires PROJECT_ROOT.'
	fi
	if [ "$#" -gt 1 ]; then
		error 2 'Interactive mode does not accept explicit skill operands.'
	fi
	validate_project_root "$1"
	trap 'error 1 "Skill installation cancelled."' HUP INT TERM
	select_interactively
	install_selected_skills
	exit 0
fi

if [ "$#" -eq 0 ]; then
	error 2 'Expected PROJECT_ROOT and at least one SKILL.'
fi
project_root_operand=$1
shift
if [ "$#" -eq 0 ]; then
	error 2 'Expected at least one SKILL for non-interactive installation.'
fi

validate_project_root "$project_root_operand"

selected_skills=
for skill_operand in "$@"; do
	resolve_skill "$skill_operand" || error 2 "$resolve_err"
	add_selected_skill "$resolved_skill" || error 2 "$select_err"
done

install_selected_skills
exit 0
