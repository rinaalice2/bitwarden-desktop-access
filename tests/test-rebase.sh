#!/usr/bin/env bash
# Run the release-selection and publishing path against local Git repositories only.
set -euo pipefail
here=$(cd "$(dirname "$0")/../access" && pwd)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export HOME=$temp GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
unset GH_TOKEN GITHUB_TOKEN
cd "$temp"
export GITHUB_REPOSITORY=fixture/fork GITHUB_EVENT_NAME=schedule
export GITHUB_SHA=1111111111111111111111111111111111111111
export PIPELINE_ID=${GITHUB_SHA:0:12}
export GITHUB_STEP_SUMMARY=$temp/summary GITHUB_OUTPUT=$temp/output
git config --global user.email test@example.org
git config --global user.name fixture
git config --global url."file://$temp/repos/".insteadOf https://github.com/
git config --global uploadpack.allowFilter true
git config --global uploadpack.allowAnySHA1InWant true
git init -q -b main upstream
cd upstream
mkdir -p .github/workflows
echo inherited > .github/workflows/deploy.yml
echo baseline > file
git add . && git commit -qm base && git tag desktop-v2026.11.2
anchor=$(git rev-parse HEAD)
git switch -qc access-patches
echo downstream > file
git commit -qam feature
git clone -q --bare . ../repos/fixture/fork.git
git switch -q main
echo v2 > new
git add new && git commit -qm v2 && git tag desktop-v2027.1.0
git clone -q --bare . ../repos/bitwarden/clients.git
cd ..
sed -e "s/^ANCHOR=.*/ANCHOR=$anchor/" "$here/prepare.sh" > check
cat > gh <<'FAKE'
#!/usr/bin/env bash
set -eu
if [[ $1 == api && $2 == repos/fixture/fork/* ]]; then
  if [[ -s "$HOME/releases" ]]; then cat "$HOME/releases"; else echo '[]'; fi
elif [[ $1 == api ]]; then
  printf '[{"tag_name":"browser-v2030.1.0","prerelease":false,"draft":false},{"tag_name":"desktop-v2027.3.0","prerelease":true,"draft":false},{"tag_name":"desktop-v2027.2.0","prerelease":false,"draft":true},{"tag_name":"%s","prerelease":false,"draft":false},{"tag_name":"desktop-v2026.11.2","prerelease":false,"draft":false}]' "$fixture"
else
  [[ $1 == auth && $2 == setup-git ]]
fi
FAKE
chmod +x gh
export PATH="$temp:$PATH" fixture=desktop-v2027.1.0
mkdir first publish skipped conflict
(cd first && bash ../check)
grep -qx "tag=$fixture" output
test "$(cat first/source/file)" = downstream
test "$(cat first/source/new)" = v2
test ! -e first/source/.github/workflows/deploy.yml
git -C first/source merge-base --is-ancestor "$fixture" HEAD
export TAG=$fixture BASE=$(sed -n 's/^base=//p' output)
export PATCH_SHA=$(sed -n 's/^patch=//p' output) TREE=$(sed -n 's/^tree=//p' output)
(cd publish && bash ../check record)
export SOURCE_SHA=$(sed -n 's/^source=//p' output)
test "$(git -C repos/fixture/fork.git rev-parse "$SOURCE_SHA^{tree}")" = "$TREE"
mkdir retry incomplete stale
(cd retry && bash ../check)
test -s retry/source/new
if (cd stale && TREE=bad bash ../check record) > stale.log 2>&1; then exit 1; fi
grep -q 'does not match' stale.log
marker="<!-- built access-builds/$TAG/${PATCH_SHA:0:12}-${GITHUB_SHA:0:12} -->"
release() {
  jq -n --arg marker "$marker" --args '[{draft:false,body:$marker,assets:[$ARGS.positional[] | {name:.,state:"uploaded",size:100}]}]' "$@" > releases
}
release test.exe test.deb SHA256SUMS
(cd incomplete && bash ../check)
test -s incomplete/source/new
release test.exe test.deb test.AppImage SHA256SUMS
(cd skipped && bash ../check)
grep -q 'Already built' summary
test ! -d skipped/source
git -C upstream switch -q main
echo conflicting > upstream/file
git -C upstream commit -qam conflict
export fixture=desktop-v2027.2.1
git -C upstream tag "$fixture"
git -C upstream push -q ../repos/bitwarden/clients.git "refs/tags/$fixture"
if (cd conflict && bash ../check) > conflict.log 2>&1; then exit 1; fi
grep -q 'Conflict on' conflict.log
test "$(git -C repos/fixture/fork.git rev-parse access-patches)" = "$PATCH_SHA"
echo 'PASS: release filtering, rebase, workflow isolation, verified release, retry, skip and conflict safety.'
