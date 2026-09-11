#!/bin/bash
#
# stamp_build_identity.sh - write WHERE THIS BUILD CAME FROM into the built app.
#
# PORTED FROM HAL 4 on 2026-09-11, unchanged except for the repo path below. Hal 3 could not
# say which build it was running, which made "are these the right two builds to compare?"
# unanswerable at the exact moment that question started to matter.
#
# A NOTE ON HOW THIS FILE MUST BE CREATED, because it cost a failed build. The Xcode script
# sandbox refuses to execute a script carrying the com.apple.macl extended attribute, which
# macOS attaches to files written by some sandboxed tools, and which cannot be removed with
# xattr -d or xattr -c. The failure reads "Operation not permitted" and looks nothing like an
# attribute problem. If this file is ever regenerated, write it somewhere outside the project
# and copy it in with "cp -X", which excludes extended attributes. Compare against Hal 4's copy:
# a healthy one carries com.apple.provenance and nothing else.
#
# WHY THIS EXISTS (2026-09-03)
# The app reported "version 1.0, build 1" and had reported exactly that since the
# first build, so no machine could say which build it was running. That made the
# question Mark actually asked - "are the phone and the Mac on the same build?" -
# an inference from file timestamps rather than a fact, right before a phase whose
# whole point is comparing one build against another.
#
# The App Store's own numbers (MARKETING_VERSION, CURRENT_PROJECT_VERSION) are left
# alone deliberately: they mean the release and build a customer sees, and they are
# supposed to read that way. This adds the development-cycle facts beside them.
#
# It runs on EVERY build by design (alwaysOutOfDate), because a stamp that is
# sometimes stale is worse than no stamp - it would be believed.
#
# If git cannot be read, the keys are still written, saying so. A build that does
# not know its own origin must SAY it does not know; silence would read as truth.

set -u

PLIST="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
if [ ! -f "$PLIST" ]; then
    echo "error: build identity cannot be stamped - no Info.plist at $PLIST"
    exit 1
fi

REPO="${SRCROOT}"   # Hal Universal's .xcodeproj sits AT the repo root (Hal 4's is one level down)
COMMIT="$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || true)"
if [ -n "$COMMIT" ]; then
    # Uncommitted changes mean the binary does not match the commit it names, which
    # is the one situation where a hash actively misleads. Say so in the value.
    #
    # THE TWO GENERATED FILES ARE DECLARED AS INPUTS TO THIS PHASE (see the Xcode project),
    # so the sandbox lets git READ them and this check gets a real answer. Before that,
    # Hal_Source.txt and HAL_GUIDE.md were unreadable here, git fell back on a stale
    # timestamp, and a clean tree was reported as modified right after every commit.
    # The readability guard below stays anyway - it is the safety net for the next file
    # nobody thought to declare, and a guard that only covers what we predicted is not one.
    #
    # THREE OUTCOMES, NOT TWO, and the third is why this is written out longhand.
    # The first version treated any non-zero exit as "dirty", so when the build
    # sandbox denied git the index write it needs to refresh, a genuinely clean tree
    # was reported as uncommitted. "I could not tell" must never be able to disguise
    # itself as an answer - the same rule the app applies to itself. GIT_OPTIONAL_LOCKS=0
    # asks git not to take the index lock, which is the write the sandbox refuses.
    DIRTY_OUT="$(GIT_OPTIONAL_LOCKS=0 git -C "$REPO" status --porcelain --untracked-files=no 2>/dev/null)"
    DIRTY_RC=$?
    echo "note: build identity tree rc=$DIRTY_RC, git says: [${DIRTY_OUT:-<clean>}]" | head -c 2000
    echo

    # A FILE WE CANNOT READ IS NOT A FILE WE KNOW IS MODIFIED.
    #
    # This build runs inside Xcode's script sandbox, which FORBIDS reading files that are
    # bundled resources owned by other build tasks - here Hal_Source.txt and HAL_GUIDE.md.
    # Git settles a stat mismatch by reading the file and comparing content; denied that, it
    # falls back on the timestamp and reports "modified". That produced "+uncommitted" on a
    # provably clean tree, intermittently, only ever right after a commit (which is when the
    # pre-commit hook has just rewritten those two files and left the stat cache stale).
    #
    # So each file git names is checked for readability. Files we could actually read and
    # that differ are genuine changes. Files we could NOT read are unverifiable, and
    # unverifiable is its own answer - never "modified", and never "clean" either.
    READABLE_DIRTY=""
    UNREADABLE_DIRTY=""
    if [ -n "$DIRTY_OUT" ]; then
        # Porcelain lines are "XY path"; the path starts at column 4.
        echo "$DIRTY_OUT" | while IFS= read -r _l; do :; done   # no-op, keeps shells happy
        OLDIFS="$IFS"; IFS='
'
        for LINE in $DIRTY_OUT; do
            F="$(printf '%s' "$LINE" | cut -c4-)"
            if head -c 1 "$REPO/$F" >/dev/null 2>&1; then
                READABLE_DIRTY="${READABLE_DIRTY}${F} "
            else
                UNREADABLE_DIRTY="${UNREADABLE_DIRTY}${F} "
            fi
        done
        IFS="$OLDIFS"
    fi

    if [ "$DIRTY_RC" -ne 0 ]; then
        COMMIT="${COMMIT} +unknown-tree-state"
    elif [ -n "$READABLE_DIRTY" ]; then
        COMMIT="${COMMIT} +uncommitted"
        echo "note: build identity changed files - $READABLE_DIRTY"
    elif [ -n "$UNREADABLE_DIRTY" ]; then
        COMMIT="${COMMIT} +unknown-tree-state"
        echo "note: build identity could not read, so cannot judge - $UNREADABLE_DIRTY"
    fi
    BRANCH="$(git -C "$REPO" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?')"
else
    # THE SANDBOX, AND WHY THIS FALLBACK EXISTS RATHER THAN A WEAKER SANDBOX.
    #
    # Xcode's script sandbox denies every path under SRCROOT and PROJECT_DIR. In Hal 4 the
    # git repository sits one level ABOVE its SRCROOT, so git works there untouched. In this
    # app the repository IS the SRCROOT, so git can see nothing: no HEAD, no refs, no index,
    # and it exits as though there were no checkout at all.
    #
    # The sandbox offers a legitimate way in: a file DECLARED AS AN INPUT to the build phase
    # is readable, and nothing else changes. So the project declares exactly two files,
    # .git/HEAD and the loose ref it names, and this branch reads the commit out of them
    # directly. No git binary, no additional access, every other denial still standing.
    #
    # WHAT THIS DELIBERATELY CANNOT DO: judge whether the working tree is clean. That needs
    # git to compare the tree against the index, and the tree is denied. So the tree state is
    # reported as UNKNOWN rather than guessed in either direction, which is the same rule the
    # rest of this script follows: an unanswered question must never pass itself off as an
    # answer. A binary built here names its commit honestly and says it cannot vouch that the
    # source matched.
    #
    # LIMIT WORTH KNOWING: only the branch named in .git/HEAD is declared as an input, and
    # this project is always on main. On another branch the ref is unreadable and this reports
    # unknown, which is correct behaviour rather than a wrong answer.
    HEAD_FILE="${REPO}/.git/HEAD"
    if [ -r "$HEAD_FILE" ]; then
        HEAD_CONTENT="$(cat "$HEAD_FILE" 2>/dev/null || true)"
        case "$HEAD_CONTENT" in
            ref:*)
                REF_PATH="${HEAD_CONTENT#ref: }"
                BRANCH="${REF_PATH##*/}"
                REF_FILE="${REPO}/.git/${REF_PATH}"
                if [ -r "$REF_FILE" ]; then
                    FULL="$(cat "$REF_FILE" 2>/dev/null | tr -d '[:space:]')"
                    if [ -n "$FULL" ]; then
                        COMMIT="$(printf '%s' "$FULL" | cut -c1-7) +unknown-tree-state"
                        echo "note: build identity read the commit from .git directly; the working tree is denied by the script sandbox, so its state is unknown"
                    else
                        COMMIT="unknown (ref file empty)"
                    fi
                else
                    COMMIT="unknown (ref not readable: $REF_PATH)"
                fi
                ;;
            *)
                # Detached HEAD: the file holds the hash itself.
                COMMIT="$(printf '%s' "$HEAD_CONTENT" | tr -d '[:space:]' | cut -c1-7) +unknown-tree-state"
                BRANCH="detached"
                ;;
        esac
    else
        COMMIT="unknown (no git checkout)"
        BRANCH="unknown"
    fi
fi

BUILT_AT="$(date '+%Y-%m-%d %H:%M:%S %Z')"

PB=/usr/libexec/PlistBuddy
set_key() {
    "$PB" -c "Delete :$1" "$PLIST" >/dev/null 2>&1 || true
    "$PB" -c "Add :$1 string $2" "$PLIST"
}

set_key HalGitCommit "$COMMIT"
set_key HalGitBranch "$BRANCH"
set_key HalBuiltAt   "$BUILT_AT"

echo "note: build identity plist  - $PLIST"
echo "note: build identity dirs   - TARGET_BUILD_DIR=$TARGET_BUILD_DIR BUILT_PRODUCTS_DIR=${BUILT_PRODUCTS_DIR:-unset} CODESIGNING_FOLDER_PATH=${CODESIGNING_FOLDER_PATH:-unset}"
ls -l "$PLIST" || true
"$PB" -c "Print" "$PLIST" 2>&1 | head -5 || true

# Read back what we just wrote. A write that reports success and does not survive is
# the failure this script already had once: on 2026-09-03 it ran, printed success, and
# the finished app carried no keys, because something rewrote the plist afterwards.
READBACK="$("$PB" -c "Print :HalGitCommit" "$PLIST" 2>/dev/null || echo '')"
if [ "$READBACK" != "$COMMIT" ]; then
    echo "error: build identity did not survive its own write - wrote '$COMMIT', read back '$READBACK'"
    exit 1
fi

# The sentinel exists to satisfy the build system, and the reason is worth recording.
# A script phase whose only declared output is a file it MODIFIES rather than creates is
# rejected outright: "mutable output but no other virtual output node". Xcode wants one
# output it can treat as this task's own product. This is that file, and nothing reads it.
if [ -n "${DERIVED_FILE_DIR:-}" ]; then
    mkdir -p "$DERIVED_FILE_DIR"
    echo "$COMMIT $BUILT_AT" > "$DERIVED_FILE_DIR/build-identity-stamped"
fi

echo "note: build identity stamped - $COMMIT on $BRANCH, built $BUILT_AT"
