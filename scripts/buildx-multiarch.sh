#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

BUILDER_NAME="${BUILDER_NAME:-multiarch-builder}"
PLATFORMS="${PLATFORMS:-linux/386,linux/amd64,linux/arm64}"
FROM_PREFIX="${FROM_PREFIX:-}"
TOOLBOX_IMAGE="${TOOLBOX_IMAGE:-webdevops/toolbox}"
PUSH=0
LOAD=0

IMAGE_NAME=""
IMAGE_TAG=""
CONTEXT_DIR=""
DOCKERFILE_PATH=""
EXTRA_TAGS=()

usage() {
    cat <<'EOF'
Usage:
  scripts/buildx-multiarch.sh --image IMAGE --tag TAG --context DIR [options]

Required:
  --image IMAGE           Full output image name, for example ghcr.io/acme/php
  --tag TAG               Image tag, for example 7.4
  --context DIR           Build context directory, for example docker/php/7.4

Options:
  --dockerfile PATH       Dockerfile path. Default: <context>/Dockerfile
  --platforms LIST        Default: linux/386,linux/amd64,linux/arm64
  --builder NAME          Default: multiarch-builder
  --from-prefix PREFIX    Rewrite "FROM webdevops/..." to "FROM <PREFIX>/..."
  --toolbox-image IMAGE   Rewrite "--from=webdevops/toolbox" to this image
  --extra-tag TAG         Add another output tag. May be repeated
  --push                  Push multi-arch image to registry
  --load                  Load single-platform result into local Docker
  --help                  Show this help

Examples:
  scripts/buildx-multiarch.sh \
    --image ghcr.io/acme/php \
    --tag 7.4 \
    --context docker/php/7.4 \
    --push

  scripts/buildx-multiarch.sh \
    --image ghcr.io/acme/php-nginx \
    --tag 7.4 \
    --context docker/php-nginx/7.4 \
    --from-prefix ghcr.io/acme \
    --push
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --image)
            IMAGE_NAME="$2"
            shift 2
            ;;
        --tag)
            IMAGE_TAG="$2"
            shift 2
            ;;
        --context)
            CONTEXT_DIR="$2"
            shift 2
            ;;
        --dockerfile)
            DOCKERFILE_PATH="$2"
            shift 2
            ;;
        --platforms)
            PLATFORMS="$2"
            shift 2
            ;;
        --builder)
            BUILDER_NAME="$2"
            shift 2
            ;;
        --from-prefix)
            FROM_PREFIX="$2"
            shift 2
            ;;
        --toolbox-image)
            TOOLBOX_IMAGE="$2"
            shift 2
            ;;
        --extra-tag)
            EXTRA_TAGS+=("$2")
            shift 2
            ;;
        --push)
            PUSH=1
            shift
            ;;
        --load)
            LOAD=1
            shift
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $1" >&2
            usage
            exit 1
            ;;
    esac
done

if [[ -z "$IMAGE_NAME" || -z "$IMAGE_TAG" || -z "$CONTEXT_DIR" ]]; then
    echo "Missing required arguments." >&2
    usage
    exit 1
fi

if [[ "$PUSH" -eq 1 && "$LOAD" -eq 1 ]]; then
    echo "Use only one of --push or --load." >&2
    exit 1
fi

if [[ -z "$DOCKERFILE_PATH" ]]; then
    DOCKERFILE_PATH="${CONTEXT_DIR}/Dockerfile"
fi

CONTEXT_DIR="${ROOT_DIR}/${CONTEXT_DIR#./}"
DOCKERFILE_PATH="${ROOT_DIR}/${DOCKERFILE_PATH#./}"

if [[ ! -d "$CONTEXT_DIR" ]]; then
    echo "Context directory not found: $CONTEXT_DIR" >&2
    exit 1
fi

if [[ ! -f "$DOCKERFILE_PATH" ]]; then
    echo "Dockerfile not found: $DOCKERFILE_PATH" >&2
    exit 1
fi

if [[ "$LOAD" -eq 1 && "$PLATFORMS" == *","* ]]; then
    echo "--load only supports a single platform. Set --platforms to one value." >&2
    exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
TMP_DOCKERFILE="$TMP_DIR/Dockerfile"
cp "$DOCKERFILE_PATH" "$TMP_DOCKERFILE"

if [[ -n "$FROM_PREFIX" ]]; then
    sed -E -i "s#^FROM webdevops/([^[:space:]]+)#FROM ${FROM_PREFIX}/\\1#g" "$TMP_DOCKERFILE"
fi

if [[ "$TOOLBOX_IMAGE" != "webdevops/toolbox" ]]; then
    sed -E -i "s#--from=webdevops/toolbox#--from=${TOOLBOX_IMAGE//\//\\/}#g" "$TMP_DOCKERFILE"
fi

if ! docker buildx inspect "$BUILDER_NAME" >/dev/null 2>&1; then
    docker buildx create --name "$BUILDER_NAME" --driver docker-container --use >/dev/null
else
    docker buildx use "$BUILDER_NAME" >/dev/null
fi

docker buildx inspect --bootstrap "$BUILDER_NAME" >/dev/null

BUILD_CMD=(
    docker buildx build
    --builder "$BUILDER_NAME"
    --platform "$PLATFORMS"
    --file "$TMP_DOCKERFILE"
    --tag "${IMAGE_NAME}:${IMAGE_TAG}"
)

for extra_tag in "${EXTRA_TAGS[@]}"; do
    BUILD_CMD+=(--tag "${IMAGE_NAME}:${extra_tag}")
done

if [[ "$PUSH" -eq 1 ]]; then
    BUILD_CMD+=(--push)
fi

if [[ "$LOAD" -eq 1 ]]; then
    BUILD_CMD+=(--load)
fi

BUILD_CMD+=("$CONTEXT_DIR")

echo "Building ${IMAGE_NAME}:${IMAGE_TAG}"
echo "Platforms: ${PLATFORMS}"
echo "Context: ${CONTEXT_DIR}"
echo "Dockerfile: ${DOCKERFILE_PATH}"
if [[ -n "$FROM_PREFIX" ]]; then
    echo "Rewriting FROM webdevops/... to ${FROM_PREFIX}/..."
fi
if [[ "$TOOLBOX_IMAGE" != "webdevops/toolbox" ]]; then
    echo "Rewriting toolbox stage to ${TOOLBOX_IMAGE}"
fi

"${BUILD_CMD[@]}"
