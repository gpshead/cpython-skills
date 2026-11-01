#!/bin/bash
# Existing-advisory route: push this branch to the private advisory's temporary
# fork and open a draft PR there.  Nothing public is created or pushed - no
# issue, no push to your public fork - and nothing is written to the advisory
# itself; you paste advisory-comment.md there by hand.  Run from anywhere; it
# works on the worktree this file lives in.  Safe to rerun.
#
# No public issue exists, so the commit keeps its gh-XXXXXX placeholder and the
# PR body drops its "Fixes" line.  The fork starts from main as it was when the
# fork was created, often weeks before this branch's base; fast-forwarding its
# main is harmless to PRs already open there.
set -euo pipefail

BRANCH=__BRANCH__
UPSTREAM=__UPSTREAM__              # remote tracking python/cpython, e.g. 'origin'
GHSA=__GHSA__                      # the existing advisory, 'GHSA-xxxx-xxxx-xxxx'
PR_TITLE=__PR_TITLE__              # without a "gh-NNNNNN: " prefix

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$HERE/.."
P=XXXXXX

die() { echo "error: $*" >&2; exit 1; }
[[ $GHSA == GHSA-* ]] || die "GHSA is not set to an advisory id"
[[ $(git branch --show-current) == "$BRANCH" ]] || die "not on $BRANCH"
git diff --quiet && git diff --cached --quiet || die "uncommitted changes"
[[ $(git rev-list --count "$UPSTREAM/main..HEAD") == 1 ]] \
    || die "expected exactly one commit on top of $UPSTREAM/main"

FORK=python/cpython-${GHSA,,}
url=git@github.com:$FORK.git
# git ls-remote uses your own SSH access; the API's view of fork permissions can lag.
fork_main=$(git ls-remote "$url" refs/heads/main | cut -f1) \
    || die "cannot reach $FORK (fork not created yet, or you lack access to it)"
[[ $fork_main == $(git rev-parse HEAD^) ]] || die "the fork's main ${fork_main:0:11} is not this branch's base.
  Fast-forward it:  git push $url $UPSTREAM/main:refs/heads/main   (then rebase on $UPSTREAM/main), or rebase onto it"
git push "$url" "HEAD:refs/heads/$BRANCH"
[[ -n $(gh pr list -R "$FORK" --head "$BRANCH" --state open --json url --jq '.[0].url // ""') ]] \
    || gh pr create -R "$FORK" --draft --base main --head "$BRANCH" --title "$PR_TITLE" \
           --body "$(grep -v "^Fixes #$P\$" "$HERE/pr.md")"
