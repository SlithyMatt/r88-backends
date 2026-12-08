#!/bin/sh
# Get the other repositories at the commits scripts/forks.txt names, beside
# this repository (../binutils-gdb, ../gcc, ...).
#
#   scripts/get-forks.sh [NAME...]        clone those (default: all)
#   scripts/get-forks.sh --update [NAME...]
#
# A repository that isn't there is cloned with only its pinned commit
# (shallow), on a branch of the name forks.txt gives. misterocket gets its
# history too (but file contents only as needed), since the SDK conversion
# names the last commit that changed the SDK, and its rtl/rocket88
# submodule. One that is there is left alone: the
# script only says whether it is at the pinned commit.
#
# --update writes the commits the checkouts beside this repository are at
# into forks.txt, for a commit here that moves the pins. Push those commits
# first: the script warns about one that no remote branch has.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
WS=$(cd "$HERE/.." && pwd)
LIST=$HERE/scripts/forks.txt
UPDATE=
if [ "$1" = --update ]; then
	UPDATE=1
	shift
fi

NAMES=" $* "
wanted() {
	[ "$NAMES" = "  " ] && return 0
	case $NAMES in *" $1 "*) return 0 ;; esac
	return 1
}

if [ -n "$UPDATE" ]; then
	TMP=$(mktemp)
	trap 'rm -f "$TMP"' EXIT
	while IFS= read -r line; do
		case $line in
		'#'*|'') printf '%s\n' "$line"; continue ;;
		esac
		set -- $line
		name=$1 url=$2 branch=$3 commit=$4
		dir=$WS/$name
		if wanted "$name" && [ -d "$dir/.git" ]; then
			new=$(git -C "$dir" rev-parse HEAD)
			if [ -z "$(git -C "$dir" branch -r --contains "$new" 2>/dev/null)" ]; then
				echo "$name: $new isn't on a remote branch: push it" >&2
			fi
			[ "$new" != "$commit" ] && echo "$name: $commit -> $new" >&2
			commit=$new
		fi
		printf '%-15s %-48s %-7s %s\n' "$name" "$url" "$branch" "$commit"
	done < "$LIST" > "$TMP"
	cat "$TMP" > "$LIST"
	exit 0
fi

grep -v '^#' "$LIST" | grep -v '^$' | while read -r name url branch commit; do
	wanted "$name" || continue
	dir=$WS/$name
	if [ -d "$dir/.git" ] || [ -f "$dir/.git" ]; then
		have=$(git -C "$dir" rev-parse HEAD)
		if [ "$have" = "$commit" ]; then
			echo "$name: at $commit"
		else
			echo "$name: at $have, but forks.txt pins $commit (left as it is)"
		fi
		continue
	fi
	echo "$name: cloning $commit"
	git init -q "$dir"
	git -C "$dir" config core.autocrlf false
	git -C "$dir" remote add origin "$url"
	if [ "$name" = misterocket ]; then
		git -C "$dir" fetch -q --filter=blob:none origin "$commit"
	else
		git -C "$dir" fetch -q --depth 1 origin "$commit"
	fi
	git -C "$dir" checkout -q -B "$branch" FETCH_HEAD
	if [ "$name" = misterocket ]; then
		git -C "$dir" submodule update -q --init --depth 1 rtl/rocket88
	fi
done
