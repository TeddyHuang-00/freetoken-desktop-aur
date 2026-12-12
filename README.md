# freetoken-desktop-aur

Keeps the AUR package
[freetoken-desktop-bin](https://aur.archlinux.org/packages/freetoken-desktop-bin)
in step with the latest release of
[FlashML-org/FreeToken-Web](https://github.com/FlashML-org/FreeToken-Web),
the desktop panel of
[FreeToken](https://github.com/FlashML-org/FreeToken).

The package repackages upstream's own `freetoken-desktop-x86_64.pkg.tar.zst`
(Arch archive, extracted wholesale with bsdtar; the panel's own metadata
files are dropped in `package()`).

## How it works

`.github/workflows/update.yml` runs once a day. `scripts/render.sh` reads
the newest **non-prerelease** release of FreeToken-Web (asset name and
SHA-256 digest from the GitHub API), compares it with the package's current
`.SRCINFO` on the AUR, and when upstream has moved on renders `PKGBUILD.in`
into a package directory, which
[github-actions-deploy-aur](https://github.com/KSXGitHub/github-actions-deploy-aur)
test-builds and pushes.

Two version quirks:

- the panel is versioned independently of the FreeToken engine: its releases
  live in the FreeToken-Web repo, tagged `v0.2.0-beta.N`;
- the package's `pkgver` is `0.2.0_beta.N` (dots instead of dashes, no
  leading `v`), which is what the AUR `.SRCINFO` has always used.

FreeToken-Web's `/releases/latest` endpoint points at a prerelease, so
`render.sh` picks the newest stable tag explicitly.

pkgrel: a new upstream version resets it to 1; a re-uploaded asset of the
same version, or a forced run, bumps it by one.

## Manual runs

```sh
gh workflow run update.yml                  # check now
gh workflow run update.yml -f force=true    # republish after editing PKGBUILD.in
```

Locally: `scripts/render.sh /tmp/out`.

Needs the `AUR_PRIVATE_KEY` secret: an SSH key registered on the AUR account
that maintains the package.
