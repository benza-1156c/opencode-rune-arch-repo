# OpenCode Rune Arch Repository

A personal pacman repository that rebuilds the latest upstream
[OpenCode Rune](https://github.com/anomalyco/opencode-rune) GitHub release
as a signed Arch Linux package for `x86_64`, so clients do not have to wait
for an AUR package update.

## How it works

1. GitHub Actions checks the upstream `releases/latest` endpoint hourly.
2. It selects the `linux-x64.AppImage` asset from that release.
3. SHA-256 from the GitHub API is used to verify the download.
4. `makepkg` builds `opencode-rune-bin` and signs the package.
5. `repo-add` creates and signs the pacman databases.
6. The signed packages and databases are published with GitHub Pages.
7. If the upstream version has not changed, the workflow exits without
   downloading or republishing anything.

## Use the repository

Replace `YOUR_GITHUB_USERNAME` with the repository owner's username.

1. Download and verify the repository key:

   ```bash
   REPO_URL='https://YOUR_GITHUB_USERNAME.github.io/opencode-rune-arch-repo'
   curl -fsSL "$REPO_URL/opencode-rune-repo.asc" -o /tmp/opencode-rune-repo.asc
   curl -fsSL "$REPO_URL/FINGERPRINT"
   gpg --show-keys --with-fingerprint /tmp/opencode-rune-repo.asc
   ```

   Compare the fingerprint with the one published by the maintainer.

2. Trust the key locally:

   ```bash
   sudo pacman-key --add /tmp/opencode-rune-repo.asc
   sudo pacman-key --lsign-key YOUR_KEY_FINGERPRINT
   ```

3. Add this section to `/etc/pacman.conf`, before any other repository that
   provides the same package name:

   ```ini
   [opencode-rune]
   SigLevel = Required
   Server = https://YOUR_GITHUB_USERNAME.github.io/opencode-rune-arch-repo/$arch
   ```

4. Install or update the package:

   ```bash
   sudo pacman -Syu opencode-rune-bin
   ```

The repository only prepares new versions. Run `pacman -Syu` (or
`paru -Syu`) on the client when you want to apply an update.

## Remove the repository

Delete the `[opencode-rune]` section from `/etc/pacman.conf`. If needed,
remove the package itself:

```bash
sudo pacman -R opencode-rune-bin
```

Removing the package does not delete user data under
`~/.config/opencode` or `~/.local/share/opencode`.

## Publish your own instance

1. Create a public repository from these files.
2. In **Settings → Pages**, select **GitHub Actions** as the source.
3. Create a dedicated GPG signing key for the repository.
4. Store the armored private key as an Actions secret named
   `ARCH_REPO_GPG_PRIVATE_KEY`.
5. Run the **Update OpenCode Rune repository** workflow manually once.

Never commit the private signing key to the repository.

## Local checks

Resolve the latest upstream release without downloading the AppImage:

```bash
RESOLVE_ONLY=1 scripts/update-repo.sh
makepkg --printsrcinfo --dir .build
```

## Files

- `PKGBUILD.template` — Arch package template
- `scripts/update-repo.sh` — resolves the release, builds, signs and
  publishes the pacman repository
- `scripts/install-on-this-machine.sh` — adds this repository to a client
  and installs `opencode-rune-bin` from it
- `.github/workflows/update-repository.yml` — scheduled build and GitHub
  Pages deployment

## License

The packaging code in this repository is provided under the MIT License.
OpenCode Rune itself is developed upstream under its own license.
