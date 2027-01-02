#!/usr/bin/env bash
# Create a local GHC package environment for scripts/verify_haskell_snippets.py.
# Requires GHC 9.10.x and cabal-install on PATH (ghcup recommended).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${GHC_VERIFY_ENV:-$ROOT/.ghc-verify-env}"
GHC_BIN="${GHC:-ghc}"

version="$("$GHC_BIN" --numeric-version)"
case "$version" in
  9.10.*) ;;
  *)
    echo "Expected GHC 9.10.x, found $version" >&2
    exit 2
    ;;
esac

PACKAGES=(
  transformers
  mtl
  stm
  async
  text
  containers
  unordered-containers
  hedgehog
  QuickCheck
  bytestring
  deepseq
  random
  parallel
  aeson
  effectful
  tasty-bench
  profunctors
)

echo "Updating cabal package index..."
cabal update

echo "Installing verifier libraries into $ENV_FILE ..."
# Recreate env so CI stays deterministic across runners.
rm -f "$ENV_FILE"
cabal install --lib --package-env="$ENV_FILE" "${PACKAGES[@]}"

echo "Wrote $ENV_FILE"
echo "Run: python3 scripts/verify_haskell_snippets.py --package-env=$ENV_FILE"
