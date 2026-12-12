#!/usr/bin/env bash
# Renders the AUR repository for freetoken-desktop-bin, if upstream has moved
# on.
#
#   scripts/render.sh OUTDIR
#
# It reads the latest GitHub release of FlashML-org/FreeToken-Web (the desktop
# panel, versioned separately from the FreeToken engine), compares it with
# what the AUR package has now, and, when they differ, writes PKGBUILD and
# .gitignore into OUTDIR. The .SRCINFO is left to whoever publishes OUTDIR
# (makepkg --printsrcinfo).
#
# The pkgrel follows these rules:
#   - a new upstream version starts again at 1;
#   - the same version with a re-uploaded asset (checksum changed) bumps
#     pkgrel by one;
#   - FORCE=true bumps pkgrel by one even when upstream is unchanged, to
#     publish a change to the template.
#
# Version mapping: the package's pkgver is "0.2.0_beta.N" while the upstream
# tag is "v0.2.0-beta.N" (dots<->dashes, no leading v). Every FreeToken-Web
# release is marked prerelease and its "/releases/latest" endpoint 404s, so
# the newest release is picked by published_at from the list.
#
# Needs gh (authenticated, e.g. GH_TOKEN in Actions), jq, curl and git.
# When run in GitHub Actions it writes changed=true|false and
# version=PKGVER-PKGREL to $GITHUB_OUTPUT.
set -euo pipefail

out=${1:?outdir}
pkgname=freetoken-desktop-bin
upstream_repo=FlashML-org/FreeToken-Web
force=${FORCE:-false}
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

output() { [[ -n "${GITHUB_OUTPUT:-}" ]] && echo "$1=$2" >>"$GITHUB_OUTPUT"; return 0; }

# Newest release. Every FreeToken-Web release is marked prerelease (the
# whole 0.2.0-beta line is), and its "/releases/latest" endpoint 404s, so
# take the newest by published_at from the list instead.
gh api "repos/$upstream_repo/releases?per_page=20" >"$work/releases.json"
tag=$(jq -r 'sort_by(.published_at) | last | .tag_name' "$work/releases.json")
[[ "$tag" =~ ^v[0-9]+(\.[0-9]+)*-beta\.[0-9]+$ ]] || {
	echo "::error::unexpected upstream tag '$tag'" >&2
	exit 1
}
digest=$(jq -r --arg t "$tag" '
	.[] | select(.tag_name == $t)
	| [.assets[] | select(.name == "freetoken-desktop-x86_64.pkg.tar.zst")]
	| if length == 1 then .[0].digest // "" else empty end
' "$work/releases.json")

# pkgver: tag "v0.2.0-beta.29" -> "0.2.0_beta.29"
upver=${tag#v}
upver=${upver/-/_}

if [[ "$digest" == sha256:* ]]; then
	sha=${digest#sha256:}
else
	# No digest from the API: download and hash it ourselves.
	curl -fsSL --retry 3 -o "$work/asset" \
		"https://github.com/$upstream_repo/releases/download/$tag/freetoken-desktop-x86_64.pkg.tar.zst"
	sha=$(sha256sum "$work/asset" | cut -d' ' -f1)
fi

# What the AUR has now.
cur_ver="" cur_rel=0 cur_sha=""
if git clone -q --depth 1 "https://aur.archlinux.org/$pkgname.git" "$work/aur" 2>/dev/null &&
	[[ -f "$work/aur/.SRCINFO" ]]; then
	srcinfo="$work/aur/.SRCINFO"
	cur_ver=$(sed -n 's/^\tpkgver = //p' "$srcinfo")
	cur_rel=$(sed -n 's/^\tpkgrel = //p' "$srcinfo")
	cur_sha=$(sed -n 's/^\tsha256sums = //p' "$srcinfo" | head -n1)
fi
echo "$pkgname: AUR has ${cur_ver:-nothing}-$cur_rel; upstream has $upver"

if [[ "$upver" != "$cur_ver" ]]; then
	pkgrel=1
elif [[ "$sha" != "$cur_sha" || "$force" == true ]]; then
	pkgrel=$((${cur_rel%%.*} + 1))
else
	echo "$pkgname is up to date"
	output changed false
	exit 0
fi

mkdir -p "$out"
sed -e "s|@PKGVER@|$upver|" \
	-e "s|@PKGREL@|$pkgrel|" \
	-e "s|@SHA@|$sha|" \
	"$here/PKGBUILD.in" >"$out/PKGBUILD"
cp "$here/aur.gitignore" "$out/.gitignore"

echo "$pkgname: rendered $upver-$pkgrel into $out"
output changed true
output version "$upver-$pkgrel"
