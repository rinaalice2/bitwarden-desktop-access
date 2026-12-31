#!/usr/bin/env bash
set -euo pipefail
[[ $SOURCE_SHA =~ ^[0-9a-f]{40}$ && $TAG =~ ^desktop-v[0-9]{4}\.[0-9]{1,2}\.[0-9]+$ ]]
cd artifacts
app="VaultAccess-$TAG-x64.AppImage"
deb="VaultAccess-$TAG-x64.deb"
win="VaultAccess-$TAG-Setup-x64.exe"
for f in "$app" "$deb" "$win"; do
  [[ -f $f && ! -L $f && $(stat -c%s "$f") -gt 10000000 ]]
done
file "$app" "$deb" "$win"
file "$app" | grep -q 'ELF 64-bit'
file "$win" | grep -q 'PE32'
[[ $(dpkg-deb -f "$deb" Architecture) == amd64 ]]
[[ $(dpkg-deb -f "$deb" Version) == "${TAG#desktop-v}" ]]
sha256sum "$app" "$deb" "$win" | tee SHA256SUMS
repo="https://github.com/$GITHUB_REPOSITORY"
branch="access-builds/$TAG/${PATCH_SHA:0:12}-${GITHUB_SHA:0:12}"
release="access-${TAG#desktop-v}-$GITHUB_RUN_NUMBER.$GITHUB_RUN_ATTEMPT"
cat > ../notes.md <<EOF
Cloudflare Access 対応の非公式ビルドです。Windows x64 はセットアップ EXE、Linux x64 は AppImage または Debian パッケージです。
コード署名はありません。実行前に SHA256SUMS とソースをご確認ください。

[使い方]($repo#readme) · [公式版 $TAG](https://github.com/bitwarden/clients/releases/tag/$TAG) · [ソース]($repo/tree/$SOURCE_SHA) · [ビルド]($repo/actions/runs/$GITHUB_RUN_ID)
<!-- built $branch -->
EOF
gh release create "$release" --repo "$GITHUB_REPOSITORY" --target "$SOURCE_SHA" \
  --title "Vault Access Desktop ${TAG#desktop-v} · x64 #$GITHUB_RUN_NUMBER" \
  --notes-file ../notes.md "$app" "$deb" "$win" SHA256SUMS
echo "[Release]($repo/releases/tag/$release)" >> "$GITHUB_STEP_SUMMARY"
