#!/usr/bin/env bash
# Builds and pushes the image from a clean, committed working tree.
# CI does this automatically (multi-arch, signed); this script is the manual
# fallback. Requires a prior `docker login` with an access token.
#
#   ./scripts/publish.sh             # tags <package.json version> and sha-<commit>
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker git

PUBLISH_REPO="${PUBLISH_REPO:-docker.io/soyinha/posts-api}"

[[ -z "$(git -C "$ROOT_DIR" status --porcelain)" ]] || die "working tree has uncommitted changes; commit first"

version=$(sed -n 's/^  "version": "\(.*\)",$/\1/p' "$ROOT_DIR/package.json")
revision=$(git -C "$ROOT_DIR" rev-parse HEAD)
sha_tag="sha-$(git -C "$ROOT_DIR" rev-parse --short HEAD)"

log "building $PUBLISH_REPO ($version, $sha_tag)"
docker build -q \
  --build-arg VERSION="$version" --build-arg REVISION="$revision" \
  -t "$PUBLISH_REPO:$version" -t "$PUBLISH_REPO:$sha_tag" \
  "$ROOT_DIR" >/dev/null

for tag in "$version" "$sha_tag"; do
  log "pushing $PUBLISH_REPO:$tag"
  docker push -q "$PUBLISH_REPO:$tag"
done
log "published; digest: $(docker inspect --format '{{index .RepoDigests 0}}' "$PUBLISH_REPO:$version")"
