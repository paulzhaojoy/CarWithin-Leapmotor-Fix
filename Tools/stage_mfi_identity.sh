#!/usr/bin/env bash
# Stage the MFi accessory identity into App/BundledIdentity/ before generate_project.py runs.
#
# AccessoryIdentityStore.loadFromBundle() looks for certificate.p7b, leaf.cer and
# private.x963 at the app bundle root, so generate_project.py copies everything in
# App/BundledIdentity/ into Copy Bundle Resources.
#
# The upstream project ships that identity inside its public v0.0.2 release IPA rather
# than committing it to Git (App/BundledIdentity/ is ignored on purpose). CI therefore
# fetches the three files from that release and refuses to continue unless every byte
# matches the pinned SHA-256 values.
#
# Usage:
#   bash Tools/stage_mfi_identity.sh              # use existing files, or fetch + verify
#   MFI_SOURCE_IPA_URL=... bash Tools/stage_mfi_identity.sh
set -euo pipefail

cd "$(dirname "$0")/.."

IPA_URL="${MFI_SOURCE_IPA_URL:-https://github.com/Ztsdut/CarWithin-Leapmotor-Edition/releases/download/v0.0.2/CarWithin-Leapmotor-Edition-v0.0.2-MFi-local-unsigned.ipa}"
DEST="App/BundledIdentity"
FILES=(certificate.p7b leaf.cer private.x963)
EXPECTED_CERTIFICATE_P7B="634a93dd6c4338080524025411752597ecb828591839cd062a8292fd7e9e844e"
EXPECTED_LEAF_CER="58d50d668e5fb0a249dfcec0997019b8d28db3afcc3b6dad31ae1cf41e895a16"
EXPECTED_PRIVATE_X963="6810b2e6b1b317a899efd44a7a6035c80aeca3d596a8b7d424201667718e04c8"

sha256_of() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    sha256sum "$1" | awk '{print $1}'
  fi
}

expected_for() {
  case "$1" in
    certificate.p7b) echo "$EXPECTED_CERTIFICATE_P7B" ;;
    leaf.cer)        echo "$EXPECTED_LEAF_CER" ;;
    private.x963)    echo "$EXPECTED_PRIVATE_X963" ;;
    *) echo "Unknown identity file: $1" >&2; exit 1 ;;
  esac
}

present=0
for f in "${FILES[@]}"; do
  if [ -s "$DEST/$f" ]; then present=$((present + 1)); fi
done

if [ "$present" -eq 3 ]; then
  echo "Using existing MFi identity staged in $DEST (not fetching upstream IPA)."
elif [ "$present" -eq 0 ]; then
  tmp=".local/mfi-ipa"
  rm -rf "$tmp"
  mkdir -p "$tmp/x" "$DEST"
  echo "Fetching upstream v0.0.2 MFi IPA: $IPA_URL"
  curl -fsSL --retry 3 --retry-delay 2 -o "$tmp/source.ipa" "$IPA_URL"
  for f in "${FILES[@]}"; do
    unzip -j -o -q "$tmp/source.ipa" "Payload/CarWithin.app/$f" -d "$tmp/x"
  done
  for f in "${FILES[@]}"; do
    actual="$(sha256_of "$tmp/x/$f")"
    expected="$(expected_for "$f")"
    if [ "$actual" != "$expected" ]; then
      echo "MFi identity checksum mismatch for $f: got $actual, expected $expected" >&2
      exit 1
    fi
  done
  for f in "${FILES[@]}"; do
    install -m 0644 "$tmp/x/$f" "$DEST/$f"
  done
  rm -rf "$tmp"
  echo "Staged verified MFi identity into $DEST."
else
  echo "Incomplete MFi identity in $DEST ($present/3 files). Remove the folder and rerun." >&2
  exit 1
fi

for f in "${FILES[@]}"; do
  printf '  %s  %s\n' "$(sha256_of "$DEST/$f")" "$DEST/$f"
done
