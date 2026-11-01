#!/bin/bash
# Public route: open the GitHub issue (unless ISSUE_TITLE is empty) and a
# draft PR for this branch.  Run from anywhere; it works on the worktree this
# file lives in.
#
# The branch carries one commit whose message and NEWS filename use the
# placeholder gh-XXXXXX.  After creating the issue this script rewrites the
# placeholder to the real number, amends the commit, force-pushes (with lease)
# to your fork and opens the draft PR.  Rerunning reuses the recorded issue.
#
# Docs-only PR with no issue: ISSUE_TITLE='', PR_LABELS='skip issue,skip news'
# and a PR_TITLE without a gh- prefix.
set -euo pipefail

BRANCH=__BRANCH__
UPSTREAM=__UPSTREAM__              # remote tracking python/cpython, e.g. 'origin'
FORK_REMOTE=__FORK_REMOTE__        # remote you push to
FORK_OWNER=__FORK_OWNER__          # GitHub owner of that fork
ASSIGNEE=__ASSIGNEE__              # GitHub user to assign
ISSUE_TITLE=__ISSUE_TITLE__        # '' for no issue (docs-only PR)
ISSUE_LABELS=__ISSUE_LABELS__      # comma-separated, may be ''
PR_TITLE=__PR_TITLE__              # without the "gh-NNNNNN: " prefix
PR_LABELS=__PR_LABELS__            # comma-separated, may be ''
ASK_BEFORE_PR=__ASK_BEFORE_PR__    # 'yes' if code-vs-docs is an owner decision, else ''

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$HERE/.."
P=XXXXXX

die() { echo "error: $*" >&2; exit 1; }
[[ $(git branch --show-current) == "$BRANCH" ]] || die "not on $BRANCH"
git diff --quiet && git diff --cached --quiet || die "uncommitted changes"
[[ $(git rev-list --count "$UPSTREAM/main..HEAD") == 1 ]] \
    || die "expected exactly one commit on top of $UPSTREAM/main"

if [[ -n $ISSUE_TITLE ]]; then
    if [[ -s $HERE/issue-number ]]; then
        n=$(<"$HERE/issue-number")
        echo "reusing issue gh-$n"
    else
        url=$(gh issue create -R python/cpython --assignee "$ASSIGNEE" --title "$ISSUE_TITLE" \
              --body-file "$HERE/issue.md" ${ISSUE_LABELS:+--label "$ISSUE_LABELS"})
        n=${url##*/}
        echo "$n" > "$HERE/issue-number"
        echo "created $url"
    fi
    for f in $(git diff --name-only "$UPSTREAM/main" HEAD | grep "gh-issue-$P" || true); do
        git mv "$f" "${f/gh-issue-$P/gh-issue-$n}"
    done
    msg=$(git log -1 --format=%B | sed "s/gh-$P/gh-$n/g")
    git -c commit.gpgsign=false commit --amend -q -m "$msg"
    title="gh-$n: $PR_TITLE"
    body=$(sed "s/gh-$P/gh-$n/g; s/#$P/#$n/g" "$HERE/pr.md")
else
    title=$PR_TITLE
    body=$(<"$HERE/pr.md")
fi

git push --force-with-lease "$FORK_REMOTE" "HEAD:$BRANCH"

# Fix approach undecided: the issue and the pushed branch exist; ask before the PR.
if [[ -n $ASK_BEFORE_PR && -n ${n:-} ]]; then
    read -r -p "Open the draft PR now? [y/N] " yn
    if [[ $yn != [yY]* ]]; then
        gh issue comment "$n" -R python/cpython --body "One possible fix is on the branch \
https://github.com/$FORK_OWNER/cpython/tree/$BRANCH. No PR opened: the approach is undecided."
        exit 0
    fi
fi

gh pr create -R python/cpython --draft --assignee "$ASSIGNEE" --base main --head "$FORK_OWNER:$BRANCH" \
    --title "$title" --body "$body" ${PR_LABELS:+--label "$PR_LABELS"}
