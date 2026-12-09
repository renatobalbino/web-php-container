#!/bin/sh
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
VARIANT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$VARIANT_DIR/.." && pwd)"

if [ ! -f "$VARIANT_DIR/.env" ]; then
    echo "❌ ERRO: Arquivo $VARIANT_DIR/.env não encontrado."
    exit 1
fi

set -a
if [ -f "$ROOT_DIR/.env" ]; then
    . "$ROOT_DIR/.env"
fi
. "$VARIANT_DIR/.env"
set +a
. "$ROOT_DIR/alpine-version.sh"

REPOSITORY="${REPOSITORY:-${DOCKERHUB_USERNAME:-}}"
IMAGE="${IMAGE:-php}"

if [ -z "$REPOSITORY" ] || [ -z "$IMAGE" ]; then
    echo "❌ ERRO: As variáveis REPOSITORY e IMAGE devem estar definidas no arquivo $ROOT_DIR/.env ou nas variáveis de ambiente (GitHub Secrets)."
    exit 1
fi

echo "==> Building base image $IMAGE:$TAG..."
docker build $(alpine_build_arg "$TAG") --platform=linux/amd64 --target base -t "$IMAGE:$TAG" "$VARIANT_DIR"

echo "==> Building headless image $IMAGE:$TAG-headless..."
docker build $(alpine_build_arg "$TAG") --platform=linux/amd64 --target headless -t "$IMAGE:$TAG-headless" "$VARIANT_DIR"

echo "==> Running automated tests for $IMAGE:$TAG before pushing..."
if ! "$ROOT_DIR/tests/test-images.sh" "php$TAG" "$IMAGE:$TAG"; then
    echo "❌ ERRO: Os testes falharam para a imagem $IMAGE:$TAG! O envio para o Docker Hub foi cancelado."
    exit 1
fi

echo "==> Running automated tests for $IMAGE:$TAG-headless before pushing..."
if ! "$ROOT_DIR/tests/test-images.sh" "php$TAG-headless" "$IMAGE:$TAG-headless"; then
    echo "❌ ERRO: Os testes falharam para a imagem $IMAGE:$TAG-headless! O envio para o Docker Hub foi cancelado."
    exit 1
fi

# 2. Build Multi-Arch e Push direto para o Docker Hub
echo "✅ Testes aprovados! Construindo e enviando imagens Multi-Arch (amd64 + arm64)..."

# Multi-platform builds need a docker-container builder (the default "docker" driver can't do it)
BUILDER="${BUILDX_BUILDER:-multiarch-builder}"
if ! docker buildx inspect "$BUILDER" >/dev/null 2>&1; then
    echo "==> Creating buildx builder '$BUILDER' (docker-container driver)..."
    docker buildx create --name "$BUILDER" --driver docker-container >/dev/null
fi

docker buildx build --builder "$BUILDER" $(alpine_build_arg "$TAG") \
  --platform linux/amd64,linux/arm64 \
  --target base \
  -t "$REPOSITORY/$IMAGE:$TAG" \
  --push "$VARIANT_DIR"

docker buildx build --builder "$BUILDER" $(alpine_build_arg "$TAG") \
  --platform linux/amd64,linux/arm64 \
  --target headless \
  -t "$REPOSITORY/$IMAGE:$TAG-headless" \
  --push "$VARIANT_DIR"
