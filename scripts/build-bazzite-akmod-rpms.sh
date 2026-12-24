#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Build the released OpenGC570D Fedora/AKMOD RPMs in a disposable container.

set -eu

die()
{
	echo "build-bazzite-akmod-rpms: $*" >&2
	exit 1
}

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PROJECT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
KMOD_SPEC="$PROJECT_DIR/packaging/fedora/gc570d-kmod.spec"
COMMON_SPEC="$PROJECT_DIR/packaging/fedora/gc570d.spec"
OUTPUT_DIR=${1:-"$PROJECT_DIR/dist/akmod"}

command -v podman >/dev/null 2>&1 || die "podman is required"
command -v rpm >/dev/null 2>&1 || die "rpm is required"

VERSION=$(sed -n 's/^Version:[[:space:]]*//p' "$KMOD_SPEC" | sed -n '1p')
COMMON_VERSION=$(sed -n 's/^Version:[[:space:]]*//p' "$COMMON_SPEC" | sed -n '1p')
FEDORA_RELEASE=${FEDORA_RELEASE:-$(rpm -E '%{fedora}')}
CONTAINER_IMAGE=${GC570D_RPM_BUILD_IMAGE:-"registry.fedoraproject.org/fedora:$FEDORA_RELEASE"}

[ -n "$VERSION" ] || die "could not read the kmod spec version"
[ "$VERSION" = "$COMMON_VERSION" ] ||
	die "spec versions differ: kmod=$VERSION common=$COMMON_VERSION"
case "$FEDORA_RELEASE" in
	*[!0-9]*|'') die "invalid Fedora release: $FEDORA_RELEASE" ;;
esac

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR=$(CDPATH= cd -- "$OUTPUT_DIR" && pwd)

echo "Building OpenGC570D $VERSION RPMs for Fedora $FEDORA_RELEASE"
echo "Container: $CONTAINER_IMAGE"
echo "Output: $OUTPUT_DIR"

podman run --rm --security-opt label=disable \
	-e GC570D_VERSION="$VERSION" \
	-v "$PROJECT_DIR:/src:ro" \
	-v "$OUTPUT_DIR:/out" \
	"$CONTAINER_IMAGE" sh -exc '
		dnf -y install rpm-build rpmdevtools kmodtool curl
		rpmdev-setuptree
		cp /src/packaging/fedora/gc570d-kmod.spec \
			/src/packaging/fedora/gc570d.spec /root/rpmbuild/SPECS/
		curl -fL \
			"https://github.com/neoyagami/OpenGC570D/archive/refs/tags/v${GC570D_VERSION}/OpenGC570D-${GC570D_VERSION}.tar.gz" \
			-o "/root/rpmbuild/SOURCES/OpenGC570D-${GC570D_VERSION}.tar.gz"
		rpmbuild -ba /root/rpmbuild/SPECS/gc570d-kmod.spec
		rpmbuild -ba /root/rpmbuild/SPECS/gc570d.spec
		cp -v /root/rpmbuild/RPMS/x86_64/*.rpm \
			/root/rpmbuild/RPMS/noarch/*.rpm \
			/root/rpmbuild/SRPMS/*.rpm /out/
	'

AKMOD_RPM=$(find "$OUTPUT_DIR" -maxdepth 1 -type f \
	-name "akmod-gc570d-${VERSION}-*.x86_64.rpm" -print | sed -n '1p')
COMMON_RPM=$(find "$OUTPUT_DIR" -maxdepth 1 -type f \
	-name "gc570d-${VERSION}-*.noarch.rpm" -print | sed -n '1p')

[ -n "$AKMOD_RPM" ] || die "akmod RPM was not produced"
[ -n "$COMMON_RPM" ] || die "common RPM was not produced"
# These locally built RPMs are intentionally unsigned. Verify their payload
# digests here without treating the absent package signature as a build error.
rpm -K --nosignature "$AKMOD_RPM" "$COMMON_RPM"

echo "Built RPMs:"
find "$OUTPUT_DIR" -maxdepth 1 -type f -name '*.rpm' -printf '%f\n' | sort
echo
echo "Layer the AKMOD on Bazzite with:"
printf '  sudo rpm-ostree install akmods %s %s\n' \
	"$AKMOD_RPM" "$COMMON_RPM"
