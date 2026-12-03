#!/bin/bash
set -euo pipefail

TOOLCACHE="${RUNNER_TOOL_CACHE:-/opt/hostedtoolcache}"
MANIFEST_URL="https://raw.githubusercontent.com/actions/python-versions/main/versions-manifest.json"
MANIFEST=$(curl -fsSL "$MANIFEST_URL")

for MINOR in "$@"; do
  FULL=$(echo "$MANIFEST" | jq -r \
    "[.[] | select(.version | startswith(\"${MINOR}.\")) | select(.stable)] | sort_by(.version | split(\".\") | map(tonumber)) | last | .version")

  if [ -z "$FULL" ] || [ "$FULL" = "null" ]; then
    echo "ERROR: no stable version found for Python ${MINOR}" >&2
    exit 1
  fi

  # Find download URL for linux-24.04 x64 (matches actions-runner base image)
  DL_URL=$(echo "$MANIFEST" | jq -r \
    "[.[] | select(.version == \"${FULL}\")] | .[0].files[] | select(.platform == \"linux\" and .arch == \"x64\" and (.filename | contains(\"24.04\"))) | .download_url")

  # Fallback to 22.04 if 24.04 not available
  if [ -z "$DL_URL" ] || [ "$DL_URL" = "null" ]; then
    DL_URL=$(echo "$MANIFEST" | jq -r \
      "[.[] | select(.version == \"${FULL}\")] | .[0].files | map(select(.platform == \"linux\" and .arch == \"x64\")) | .[0].download_url // empty")
  fi

  if [ -z "$DL_URL" ] || [ "$DL_URL" = "null" ]; then
    echo "ERROR: no linux-x64 download for Python ${FULL}" >&2
    exit 1
  fi

  echo "Installing Python ${FULL} from ${DL_URL}"
  WORK=$(mktemp -d)
  curl -fsSL "${DL_URL}" -o "${WORK}/python.tar.gz"
  tar xz -C "${WORK}" -f "${WORK}/python.tar.gz"
  rm -f "${WORK}/python.tar.gz"
  ( cd "${WORK}" && RUNNER_TOOL_CACHE="$TOOLCACHE" bash ./setup.sh )
  rm -rf "${WORK}"

  # Assert the install succeeded
  if ! "$TOOLCACHE/Python/$FULL/x64/bin/python" --version; then
    echo "ERROR: python --version failed for ${FULL}" >&2
    exit 1
  fi
  if ! "$TOOLCACHE/Python/$FULL/x64/bin/pip" --version; then
    echo "ERROR: pip --version failed for ${FULL}" >&2
    exit 1
  fi
  if [ ! -f "$TOOLCACHE/Python/$FULL/x64.complete" ]; then
    echo "ERROR: x64.complete marker missing for ${FULL}" >&2
    exit 1
  fi
  echo "  done"
done
