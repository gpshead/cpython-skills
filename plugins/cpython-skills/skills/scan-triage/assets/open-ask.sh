#!/bin/bash
# Ask route (possible vulnerability, no existing advisory): asks whether to file
# a public issue + draft PR, or a private vulnerability report.  Run from
# anywhere; it works on the worktree this file lives in.
#
# Public: as the public-route script - create the issue from issue-or-ghsa.md,
# rewrite the gh-XXXXXX placeholder to the real number, amend, force-push (with
# lease) to your fork and open a draft PR.
# Private: file ghsa-report.md as a private vulnerability report, then push the
# branch to the advisory's temporary private fork and open a draft PR there.
# The commit keeps its placeholder and the PR body drops its "Fixes" line.
#
# Rerunning reuses whatever was recorded; once a private report exists the
# script never takes the public route.
set -euo pipefail

BRANCH=__BRANCH__
UPSTREAM=__UPSTREAM__              # remote tracking python/cpython, e.g. 'origin'
FORK_REMOTE=__FORK_REMOTE__        # remote you push to
FORK_OWNER=__FORK_OWNER__          # GitHub owner of that fork
ASSIGNEE=__ASSIGNEE__              # GitHub user to assign
ISSUE_TITLE=__ISSUE_TITLE__        # also the private report's summary
ISSUE_LABELS=__ISSUE_LABELS__      # comma-separated, may be ''
PR_TITLE=__PR_TITLE__              # without the "gh-NNNNNN: " prefix
PR_LABELS=__PR_LABELS__            # comma-separated, may be ''
ASK_BEFORE_PR=__ASK_BEFORE_PR__    # 'yes' if code-vs-docs is an owner decision, else ''
VULNERABLE_RANGE=__VULNERABLE_RANGE__  # e.g. '>= 3.11.0'; private report only
# The report's ecosystem and package name below are only a starting point:
# python/cpython's advisories are not consistent, and PSRT edits them.

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$HERE/.."
P=XXXXXX

die() { echo "error: $*" >&2; exit 1; }
[[ $(git branch --show-current) == "$BRANCH" ]] || die "not on $BRANCH"
git diff --quiet && git diff --cached --quiet || die "uncommitted changes"
[[ $(git rev-list --count "$UPSTREAM/main..HEAD") == 1 ]] \
    || die "expected exactly one commit on top of $UPSTREAM/main"

ROUTE=${ROUTE:-}                   # 'issue' or 'ghsa'; set in the environment to skip the prompt
[[ -s $HERE/issue-number ]] && ROUTE=issue
[[ -s $HERE/ghsa-id ]] && ROUTE=ghsa       # checked last: a privately filed report never goes public
[[ -n $ROUTE ]] || read -r -p "File as a public issue + draft PR [issue], or as a private report [ghsa]? " ROUTE
case $ROUTE in
issue) ;;                          # continue with the public flow below
ghsa)
    if [[ -s $HERE/ghsa-id ]]; then
        GHSA=$(<"$HERE/ghsa-id")
    else
        # Private vulnerability reporting works for any account; creating a draft advisory
        # directly (POST .../security-advisories) needs admin or security-manager rights.
        GHSA=$(jq -n --arg s "$ISSUE_TITLE" --rawfile d "$HERE/ghsa-report.md" --arg r "$VULNERABLE_RANGE" \
              '{summary: $s, description: $d, vulnerabilities: [{package: {ecosystem: "pip", name: "cpython"},
                vulnerable_version_range: $r, patched_versions: "", vulnerable_functions: []}]}' \
             | gh api -X POST repos/python/cpython/security-advisories/reports --input - --jq .ghsa_id)
        [[ $GHSA == GHSA-* ]] || die "unexpected response: $GHSA"
        echo "$GHSA" > "$HERE/ghsa-id"
        echo "created https://github.com/python/cpython/security/advisories/$GHSA"
    fi

    # Push to the advisory's temporary private fork and open a draft PR there.
    # The fork starts from main as it was when the fork was created, often weeks
    # before this branch's base; fast-forwarding its main is harmless to PRs
    # already open there.  A report still in triage may not give its reporter
    # access to the fork until PSRT accepts it.
    FORK=python/cpython-${GHSA,,}
    url=git@github.com:$FORK.git
    # git ls-remote uses your own SSH access; the API's view of fork permissions can lag.
    fork_main=$(git ls-remote "$url" refs/heads/main | cut -f1) \
        || die "cannot reach $FORK yet (fork still being created, or the report not yet accepted); rerun later"
    [[ $fork_main == $(git rev-parse HEAD^) ]] || die "the fork's main ${fork_main:0:11} is not this branch's base.
  Fast-forward it:  git push $url $UPSTREAM/main:refs/heads/main   (then rebase on $UPSTREAM/main), or rebase onto it"
    git push "$url" "HEAD:refs/heads/$BRANCH"
    [[ -n $(gh pr list -R "$FORK" --head "$BRANCH" --state open --json url --jq '.[0].url // ""') ]] \
        || gh pr create -R "$FORK" --draft --base main --head "$BRANCH" --title "$PR_TITLE" \
               --body "$(grep -v "^Fixes #$P\$" "$HERE/pr.md")"
    exit 0 ;;
*) die "ROUTE must be 'issue' or 'ghsa'" ;;
esac

if [[ -s $HERE/issue-number ]]; then
    n=$(<"$HERE/issue-number")
    echo "reusing issue gh-$n"
else
    url=$(gh issue create -R python/cpython --assignee "$ASSIGNEE" --title "$ISSUE_TITLE" \
          --body-file "$HERE/issue-or-ghsa.md" ${ISSUE_LABELS:+--label "$ISSUE_LABELS"})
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

git push --force-with-lease "$FORK_REMOTE" "HEAD:$BRANCH"

# Fix approach undecided: the issue and the pushed branch exist; ask before the PR.
if [[ -n $ASK_BEFORE_PR ]]; then
    read -r -p "Open the draft PR now? [y/N] " yn
    if [[ $yn != [yY]* ]]; then
        gh issue comment "$n" -R python/cpython --body "One possible fix is on the branch \
https://github.com/$FORK_OWNER/cpython/tree/$BRANCH. No PR opened: the approach is undecided."
        exit 0
    fi
fi

gh pr create -R python/cpython --draft --assignee "$ASSIGNEE" --base main --head "$FORK_OWNER:$BRANCH" \
    --title "$title" --body "$body" ${PR_LABELS:+--label "$PR_LABELS"}
