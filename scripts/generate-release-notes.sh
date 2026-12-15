#!/usr/bin/env bash
set -euo pipefail

TAG="${1:-${GITHUB_REF_NAME:-}}"
REPO="${2:-${GITHUB_REPOSITORY:-magalab/meow}}"
ARTIFACTS_DIR="${3:-artifacts}"

if [ -z "$TAG" ]; then
  echo "Usage: $0 <tag> [owner/repo] [artifacts_dir]" >&2
  exit 1
fi

VERSION="${TAG#v}"

# Find the previous reachable v* tag before TAG.
PREV_TAG="$(git tag --merged "$TAG" --sort=-v:refname 'v*' | grep -Fxv "$TAG" | head -n 1 || true)"

if [ -n "$PREV_TAG" ]; then
  RANGE="${PREV_TAG}..${TAG}"
else
  RANGE="$TAG"
fi

# Extract annotated tag message if present (ignore lightweight tags).
TAG_OBJ_TYPE="$(git cat-file -t "refs/tags/${TAG}" 2>/dev/null || true)"
TAG_MESSAGE=""
if [ "$TAG_OBJ_TYPE" = "tag" ]; then
  TAG_MESSAGE="$(git for-each-ref --format='%(contents)' "refs/tags/${TAG}" | sed '/^[[:space:]]*$/d' || true)"
fi

FEATURES=""
FIXES=""
IMPROVEMENTS=""
OTHERS=""

while IFS=$'\t' read -r short_hash subject || [ -n "$short_hash" ]; do
  [ -z "$short_hash" ] && continue
  line="- ${subject} (${short_hash})"
  case "$subject" in
    feat:*|feat\(*\):*)
      clean="${subject#*: }"
      FEATURES+="- ${clean} (${short_hash})"$'\n'
      ;;
    fix:*|fix\(*\):*)
      clean="${subject#*: }"
      FIXES+="- ${clean} (${short_hash})"$'\n'
      ;;
    refactor:*|refactor\(*\):*|perf:*|perf\(*\):*|docs:*|docs\(*\):*|chore:*|chore\(*\):*|style:*|style\(*\):*|test:*|test\(*\):*)
      clean="${subject#*: }"
      IMPROVEMENTS+="- ${clean} (${short_hash})"$'\n'
      ;;
    *)
      OTHERS+="${line}"$'\n'
      ;;
  esac
done < <(git log --no-merges --pretty=format:'%h%x09%s' "$RANGE")

if [ -n "$TAG_MESSAGE" ]; then
  echo "## Highlights"
  echo ""
  echo "$TAG_MESSAGE"
  echo ""
fi

echo "## What's Changed"
echo ""

HAS_CHANGES=0
if [ -n "$FEATURES" ]; then
  echo "### ✨ Features"
  printf '%s\n' "$FEATURES"
  HAS_CHANGES=1
fi
if [ -n "$FIXES" ]; then
  echo "### 🐛 Bug Fixes"
  printf '%s\n' "$FIXES"
  HAS_CHANGES=1
fi
if [ -n "$IMPROVEMENTS" ]; then
  echo "### 🛠 Improvements"
  printf '%s\n' "$IMPROVEMENTS"
  HAS_CHANGES=1
fi
if [ -n "$OTHERS" ]; then
  echo "### 📝 Other Changes"
  printf '%s\n' "$OTHERS"
  HAS_CHANGES=1
fi
if [ "$HAS_CHANGES" -eq 0 ]; then
  echo "- Maintenance release."
  echo ""
fi

cat <<EOF
## Downloads

Requires **macOS 15.0+ (Sequoia)** on Apple Silicon (\`arm64\`).

| Edition | Asset | Notes |
| --- | --- | --- |
| **Meow** | \`Meow_${VERSION}_arm64.dmg\` | Standard edition — lightweight launcher, clipboard, screenshot, recording, whiteboard, AI chat & utilities |
| **Miao** | \`Miao_${VERSION}_arm64.dmg\` | Voice edition — includes everything in Meow plus offline SenseVoice speech recognition |

### Install or Upgrade via Homebrew

\`\`\`bash
# Standard edition
brew install --cask magalab/tap/meow
# or upgrade: brew upgrade --cask magalab/tap/meow

# Voice edition
brew install --cask magalab/tap/miao
# or upgrade: brew upgrade --cask magalab/tap/miao
\`\`\`
EOF

if [ -d "$ARTIFACTS_DIR" ] && ls "$ARTIFACTS_DIR"/*.dmg >/dev/null 2>&1; then
  echo ""
  echo "<details>"
  echo "<summary>SHA-256 Checksums</summary>"
  echo ""
  echo '```text'
  for dmg in "$ARTIFACTS_DIR"/*.dmg; do
    if command -v sha256sum >/dev/null 2>&1; then
      sha256sum "$dmg" | awk -v name="$(basename "$dmg")" '{print $1 "  " name}'
    else
      shasum -a 256 "$dmg" | awk -v name="$(basename "$dmg")" '{print $1 "  " name}'
    fi
  done
  echo '```'
  echo ""
  echo "</details>"
fi

if [ -n "$PREV_TAG" ]; then
  echo ""
  echo "**Full Changelog**: https://github.com/${REPO}/compare/${PREV_TAG}...${TAG}"
fi
