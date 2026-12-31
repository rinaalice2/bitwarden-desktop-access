#!/usr/bin/env bash
set -euo pipefail
# No code from the upstream or patch checkout runs here, including in the write job.
UPSTREAM=bitwarden/clients
ANCHOR=07abacdd9dd21011647c7b679b7ce9a6a7b725a7
MINIMUM=desktop-v2026.11.2
MODE=${1:-prepare}
repo=https://github.com/$GITHUB_REPOSITORY.git
fail() { echo "::error::$*" >&2; exit 1; }
if [[ $MODE == prepare ]]; then
    TAG=$(gh api "repos/$UPSTREAM/releases?per_page=100" |
        jq -r '.[] | select(.draft == false and .prerelease == false) | .tag_name |
          select(test("^desktop-v[0-9]{4}\\.[0-9]{1,2}\\.[0-9]+$"))' | sort -V | tail -1)
    [[ -n $TAG && $(printf '%s\n' "$TAG" "$MINIMUM" | sort -V | head -1) == "$MINIMUM" ]] ||
        fail "No supported stable Desktop release"
    PATCH_SHA=$(git ls-remote --exit-code "$repo" refs/heads/access-patches | cut -f1)
fi
[[ $TAG =~ ^desktop-v[0-9]{4}\.[0-9]{1,2}\.[0-9]+$ && $PATCH_SHA =~ ^[a-f0-9]{40}$ ]] || fail "Bad ref"
# Documentation changes must not cause duplicate scheduled releases.
if [[ -z ${PIPELINE_ID:-} ]]; then
    PIPELINE_ID=$(git rev-parse HEAD:access HEAD:.github/workflows/desktop-access.yml | sha256sum | cut -c1-12)
fi
branch="access-builds/$TAG/${PATCH_SHA:0:12}-$PIPELINE_ID"
if [[ $MODE == prepare && $GITHUB_EVENT_NAME == schedule ]]; then
    releases=$(gh api "repos/$GITHUB_REPOSITORY/releases?per_page=100")
    if jq -e --arg marker "<!-- built $branch -->" '
        any(.[]; (.draft == false) and ((.body // "") | contains($marker)) and
            ([.assets[] | select(.state == "uploaded" and .size > 0) | .name] as $files |
              all([".exe", ".deb", ".AppImage", "SHA256SUMS"][]; . as $ext | any($files[]; endswith($ext)))))
        ' <<<"$releases" >/dev/null; then
        echo "Already built $TAG with $PATCH_SHA." >> "$GITHUB_STEP_SUMMARY"
        exit 0
    fi
fi

git init -q source
cd source
git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
git remote add origin "$repo"
git remote add upstream "https://github.com/$UPSTREAM.git"
git fetch --quiet --no-tags --filter=blob:none origin "$PATCH_SHA"
git merge-base --is-ancestor "$ANCHOR" "$PATCH_SHA" || fail "Patch stack must descend from $MINIMUM"
[[ $ANCHOR != "$PATCH_SHA" ]] || fail "Empty patch stack"
[[ -z $(git rev-list --merges "$ANCHOR..$PATCH_SHA") ]] || fail "Keep the patch branch linear"
git fetch --quiet --no-tags upstream "refs/tags/$TAG:refs/tags/$TAG"
release=$(git rev-parse "refs/tags/$TAG^{commit}")
[[ $TAG != "$MINIMUM" || $release == "$ANCHOR" ]] || fail "Anchor tag moved"
if [[ $MODE == record && $release != "$BASE" ]]; then fail "Tag moved while building"; fi
git switch --quiet --detach "$PATCH_SHA"
if [[ $release != "$ANCHOR" ]]; then
    git -c rebase.updateRefs=false rebase --onto "$release" "$ANCHOR" HEAD || {
        git diff --name-only --diff-filter=U
        git rebase --abort || true
        fail "Conflict on $TAG. Fix access-patches and run Access Desktop again."
    }
fi
# Never activate upstream workflows in the fork's generated branches.
git rm -qr --ignore-unmatch .github/workflows
git diff --cached --quiet || git commit -qm "Exclude upstream deployment workflows in fork builds"
tree=$(git rev-parse 'HEAD^{tree}')
if [[ $MODE == record ]]; then
    [[ $TREE == "$tree" ]] || fail "Recreated source does not match tested tree"
    gh auth setup-git
    recorded=$(git ls-remote origin "refs/heads/$branch" | cut -f1)
    if [[ -z $recorded ]]; then
        git push origin "HEAD:refs/heads/$branch"
        recorded=$(git rev-parse HEAD)
    else
        git fetch --quiet --no-tags origin "$recorded"
        [[ $(git rev-parse "$recorded^{tree}") == "$tree" ]] || fail "Recorded branch mismatch"
    fi
    echo "branch=$branch" >> "$GITHUB_OUTPUT"
    echo "source=$recorded" >> "$GITHUB_OUTPUT"
    echo "[Rebased source ($TAG)](https://github.com/$GITHUB_REPOSITORY/tree/$branch)" >> "$GITHUB_STEP_SUMMARY"
else
    printf 'tag=%s\nbase=%s\npatch=%s\ntree=%s\nready=true\n' "$TAG" "$release" "$PATCH_SHA" "$tree" >> "$GITHUB_OUTPUT"
    printf 'Upstream %s (%s) · patches %s · tree %s\n' "$TAG" "$release" "$PATCH_SHA" "$tree" >> "$GITHUB_STEP_SUMMARY"
fi
