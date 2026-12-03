#!/bin/bash
set -euo pipefail

TOOLCACHE="${RUNNER_TOOL_CACHE:-/opt/hostedtoolcache}"
INDEX_URL="https://nodejs.org/dist/index.json"

for ARG in "$@"; do
  if [[ "$ARG" =~ ^[0-9]+$ ]]; then
    # Resolve latest version for this major
    FULL=$(curl -fsSL "$INDEX_URL" | jq -r \
      "[.[] | select(.version | test(\"^v${ARG}\\\\.\"))] | map(.version | ltrimstr(\"v\") | split(\".\") | map(tonumber)) | sort_by(.[0],.[1],.[2]) | last | map(tostring) | join(\".\")")
    if [ -z "$FULL" ] || [ "$FULL" = "null" ]; then
      echo "ERROR: no version found for Node.js major ${ARG}" >&2
      exit 1
    fi
  elif [[ "$ARG" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    FULL="$ARG"
  else
    echo "ERROR: invalid version argument: ${ARG}" >&2
    exit 1
  fi

  FILENAME="node-v${FULL}-linux-x64.tar.xz"
  DIST_URL="https://nodejs.org/dist/v${FULL}"
  DEST="${TOOLCACHE}/node/${FULL}/x64"

  echo "Installing Node.js ${FULL} -> ${DEST}"

  TMPFILE=$(mktemp)
  curl -fsSL "${DIST_URL}/${FILENAME}" -o "$TMPFILE"

  # Verify sha256
  EXPECTED=$(curl -fsSL "${DIST_URL}/SHASUMS256.txt" | grep "  ${FILENAME}$" | awk '{print $1}')
  if [ -z "$EXPECTED" ]; then
    echo "ERROR: no sha256 found for ${FILENAME} in SHASUMS256.txt" >&2
    rm -f "$TMPFILE"
    exit 1
  fi
  ACTUAL=$(sha256sum "$TMPFILE" | awk '{print $1}')
  if [ "$ACTUAL" != "$EXPECTED" ]; then
    echo "ERROR: sha256 mismatch for ${FILENAME}: expected ${EXPECTED}, got ${ACTUAL}" >&2
    rm -f "$TMPFILE"
    exit 1
  fi

  mkdir -p "$DEST"
  tar xJf "$TMPFILE" --strip-components=1 -C "$DEST"
  touch "${DEST}.complete"
  rm -f "$TMPFILE"

  # Assert the install succeeded
  NODE_VERSION=$("$DEST/bin/node" --version)
  if [ "$NODE_VERSION" != "v${FULL}" ]; then
    echo "ERROR: node --version returned ${NODE_VERSION}, expected v${FULL}" >&2
    exit 1
  fi
  echo "  done"
done
