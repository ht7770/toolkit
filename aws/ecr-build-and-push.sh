#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

# Build a Docker image and push it to ECR.
# Example:
#   ./ecr-build-and-push.sh -r my-service -t $(git rev-parse --short HEAD) -c .
#
# Options:
#   -r, --repo         ECR repository name (required)
#   -t, --tag          Image tag (default: latest)
#   -c, --context      Build context (default: .)
#   -f, --file         Dockerfile (default: Dockerfile)
#   --create-repo      Create ECR repo if it does not exist
#   -h, --help

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../lib/utils.sh"

require aws
require docker

REPO=""; TAG="latest"; CONTEXT="."; DOCKERFILE="Dockerfile"; CREATE=0

usage() {
  cat <<EOF
Usage: $0 -r REPO [options]

Build and push a Docker image to AWS ECR.

Options:
  -r, --repo         ECR repository name (required)
  -t, --tag          Image tag (default: latest)
  -c, --context      Build context (default: .)
  -f, --file         Dockerfile path (default: Dockerfile)
  --create-repo      Create ECR repo if missing
  -h, --help         Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -r|--repo)         REPO="$2"; shift 2;;
    -t|--tag)          TAG="$2"; shift 2;;
    -c|--context)      CONTEXT="$2"; shift 2;;
    -f|--file)         DOCKERFILE="$2"; shift 2;;
    --create-repo)     CREATE=1; shift 1;;
    -h|--help)         usage; exit 0;;
    *) error "Unknown arg: $1"; usage; exit 1;;
  esac
done

[ -n "$REPO" ] || { error "Missing --repo"; usage; exit 1; }

REGION="$(aws_region)"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
ECR="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"

if [ $CREATE -eq 1 ]; then
  if ! aws ecr describe-repositories --repository-names "$REPO" >/dev/null 2>&1; then
    info "Creating ECR repository: $REPO"
    aws ecr create-repository --repository-name "$REPO" >/dev/null
  fi
fi

info "Logging in to ECR..."
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$ECR"

IMAGE_LOCAL="${REPO}:${TAG}"
IMAGE_REMOTE="${ECR}/${REPO}:${TAG}"

info "Building ${IMAGE_LOCAL}"
docker build -f "$DOCKERFILE" -t "$IMAGE_LOCAL" "$CONTEXT"

info "Tagging -> ${IMAGE_REMOTE}"
docker tag "$IMAGE_LOCAL" "$IMAGE_REMOTE"

info "Pushing -> ${IMAGE_REMOTE}"
docker push "$IMAGE_REMOTE"

info "Done."
echo "$IMAGE_REMOTE"
