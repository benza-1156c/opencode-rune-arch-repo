#!/usr/bin/env bash
set -euo pipefail

readonly UPSTREAM_REPO="${UPSTREAM_REPO:-anomalyco/opencode-rune}"
readonly PACKAGE_NAME='opencode-rune-bin'
readonly REPOSITORY_NAME='opencode-rune'
readonly ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
readonly BUILD_DIR="$ROOT_DIR/.build"
readonly PUBLIC_DIR="$ROOT_DIR/public"
readonly REPO_DIR="$PUBLIC_DIR/x86_64"
readonly RESOLVE_ONLY="${RESOLVE_ONLY:-0}"
readonly FORCE_REBUILD="${FORCE_REBUILD:-0}"

log() {
  printf '==> %s\n' "$*"
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

emit_output() {
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf '%s=%s\n' "$1" "$2" >> "$GITHUB_OUTPUT"
  fi
}

for command_name in curl jq sed; do
  command -v "$command_name" >/dev/null 2>&1 \
    || die "required command not found: $command_name"
done

log "Resolving the latest release from $UPSTREAM_REPO"
release_json="$(
  curl --fail --silent --show-error --location \
    --retry 4 --retry-all-errors \
    --header 'Accept: application/vnd.github+json' \
    --header 'User-Agent: opencode-rune-arch-repo' \
    "https://api.github.com/repos/$UPSTREAM_REPO/releases/latest"
)"

[[ "$(jq -r '.draft' <<< "$release_json")" == 'false' ]] \
  || die 'the latest GitHub release is still a draft'

upstream_version="$(jq -er '.tag_name | sub("^v"; "")' <<< "$release_json")"
[[ "$upstream_version" =~ ^0\.0\.0-dev-[0-9]+$ ]] \
  || die "unexpected upstream version: $upstream_version"
pkgver="${upstream_version//-/_}"

asset_name="OpenCode-Rune-$upstream_version-linux-x64.AppImage"
expected_asset_url="https://github.com/$UPSTREAM_REPO/releases/download/v$upstream_version/$asset_name"
asset_url="$(
  jq -er --arg asset_name "$asset_name" \
    '[.assets[] | select(.name == $asset_name and .state == "uploaded")][0].browser_download_url' \
    <<< "$release_json"
)" || die "release asset is not ready: $asset_name"
[[ "$asset_url" == "$expected_asset_url" ]] \
  || die "unexpected asset URL: $asset_url"

digest="$(
  jq -er --arg asset_name "$asset_name" \
    '[.assets[] | select(.name == $asset_name and .state == "uploaded")][0].digest' \
    <<< "$release_json"
)" || die "GitHub did not provide a digest for $asset_name"
[[ "$digest" == sha256:* ]] || die "unsupported asset digest: $digest"
sha256="${digest#sha256:}"
[[ "$sha256" =~ ^[0-9a-f]{64}$ ]] || die 'invalid SHA-256 digest'

emit_output upstream_version "$upstream_version"
emit_output package_version "$pkgver"

# Scheduled runs skip the download and Pages deployment when nothing changed.
if [[ "$RESOLVE_ONLY" != '1' && "$FORCE_REBUILD" != '1' && -n "${PUBLIC_REPO_URL:-}" ]]; then
  published_json=''
  if published_json="$(
    curl --fail --silent --location --connect-timeout 5 --max-time 20 \
      "${PUBLIC_REPO_URL%/}/latest.json" 2>/dev/null
  )"; then
    published_version="$(jq -r '.upstream_version // empty' <<< "$published_json")"
    if [[ "$published_version" == "$upstream_version" ]]; then
      emit_output changed false
      log "$upstream_version is already published; nothing to do"
      exit 0
    fi
  fi
fi
emit_output changed true

mkdir -p "$BUILD_DIR"
sed \
  -e "s|@PKGVER@|$pkgver|g" \
  -e "s|@UPSTREAM_VERSION@|$upstream_version|g" \
  -e "s|@ASSET_NAME@|$asset_name|g" \
  -e "s|@ASSET_URL@|$asset_url|g" \
  -e "s|@SHA256@|$sha256|g" \
  "$ROOT_DIR/PKGBUILD.template" > "$BUILD_DIR/PKGBUILD"

jq -n \
  --arg upstream_version "$upstream_version" \
  --arg package_version "$pkgver" \
  --arg package_name "$PACKAGE_NAME" \
  --arg asset_name "$asset_name" \
  --arg asset_url "$asset_url" \
  --arg sha256 "$sha256" \
  '{
    upstream_version: $upstream_version,
    package_version: $package_version,
    package_name: $package_name,
    architecture: "x86_64",
    asset_name: $asset_name,
    asset_url: $asset_url,
    sha256: $sha256
  }' > "$BUILD_DIR/release.json"

log "Resolved $upstream_version (package version $pkgver-1)"
if [[ "$RESOLVE_ONLY" == '1' ]]; then
  log "Resolve-only mode; PKGBUILD written to $BUILD_DIR/PKGBUILD"
  exit 0
fi

for command_name in makepkg repo-add gpg; do
  command -v "$command_name" >/dev/null 2>&1 \
    || die "required command not found: $command_name"
done
[[ "$(id -u)" -ne 0 ]] || die 'do not run the package build as root'

if [[ -n "${REPO_GPG_KEY:-}" ]]; then
  fingerprint="$REPO_GPG_KEY"
else
  fingerprint="$(
    gpg --batch --list-secret-keys --with-colons 2>/dev/null \
      | awk -F: '$1 == "fpr" { print $10; exit }'
  )"
fi
[[ "$fingerprint" =~ ^[0-9A-Fa-f]{40}$ ]] \
  || die 'a dedicated repository signing key is required'

rm -rf "$PUBLIC_DIR"
mkdir -p "$REPO_DIR"
gpg --batch --armor --export "$fingerprint" \
  > "$PUBLIC_DIR/opencode-rune-repo.asc"
printf '%s\n' "$fingerprint" > "$PUBLIC_DIR/FINGERPRINT"
: > "$PUBLIC_DIR/.nojekyll"

log "Building and signing $PACKAGE_NAME $pkgver-1"
(
  cd "$BUILD_DIR"
  PKGDEST="$REPO_DIR" GPGKEY="$fingerprint" \
    makepkg --nodeps --noconfirm --force --clean --sign
)

package_file="$REPO_DIR/$PACKAGE_NAME-$pkgver-1-x86_64.pkg.tar.zst"
[[ -f "$package_file" && -f "$package_file.sig" ]] \
  || die "signed package was not created: $package_file"

log "Creating and signing the pacman database"
(
  cd "$REPO_DIR"
  repo-add --sign --key "$fingerprint" \
    "$REPOSITORY_NAME.db.tar.gz" "$(basename "$package_file")"

  if [[ -f "$REPOSITORY_NAME.files.tar.gz" ]]; then
    gpg --batch --yes --no-armor --local-user "$fingerprint" \
      --detach-sign --output "$REPOSITORY_NAME.files.tar.gz.sig" \
      "$REPOSITORY_NAME.files.tar.gz"
  fi

  # Publish regular files instead of symlinks for static web hosts.
  for database_kind in db files; do
    if [[ -f "$REPOSITORY_NAME.$database_kind.tar.gz" ]]; then
      rm -f "$REPOSITORY_NAME.$database_kind" "$REPOSITORY_NAME.$database_kind.sig"
      cp "$REPOSITORY_NAME.$database_kind.tar.gz" "$REPOSITORY_NAME.$database_kind"
      cp "$REPOSITORY_NAME.$database_kind.tar.gz.sig" \
        "$REPOSITORY_NAME.$database_kind.sig"
    fi
  done
)

gpg --batch --verify "$package_file.sig" "$package_file"
gpg --batch --verify "$REPO_DIR/$REPOSITORY_NAME.db.tar.gz.sig" \
  "$REPO_DIR/$REPOSITORY_NAME.db.tar.gz"

published_at="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
site_url="${PUBLIC_REPO_URL:-https://OWNER.github.io/REPOSITORY}"
site_url="${site_url%/}"
jq \
  --arg published_at "$published_at" \
  --arg repository_url "$site_url" \
  --arg fingerprint "$fingerprint" \
  '. + {
    published_at: $published_at,
    repository_url: $repository_url,
    signing_key_fingerprint: $fingerprint
  }' "$BUILD_DIR/release.json" > "$PUBLIC_DIR/latest.json"

cat > "$PUBLIC_DIR/index.html" <<EOF
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>OpenCode Rune pacman repository</title>
</head>
<body>
  <h1>OpenCode Rune pacman repository</h1>
  <p>Latest upstream release: <strong>$upstream_version</strong></p>
  <p>Architecture: <strong>x86_64</strong></p>
  <h2>pacman.conf</h2>
  <pre>[opencode-rune]
SigLevel = Required
Server = $site_url/\$arch</pre>
  <p><a href="opencode-rune-repo.asc">Repository public key</a></p>
  <p>Signing key fingerprint: <code>$fingerprint</code></p>
  <p><a href="latest.json">Build metadata</a></p>
</body>
</html>
EOF

log "Repository ready in $PUBLIC_DIR"
log "Published upstream release: $upstream_version"
