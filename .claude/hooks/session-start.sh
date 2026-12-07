#!/bin/bash
set -euo pipefail

cd "$CLAUDE_PROJECT_DIR"

# Reject commits carrying Claude attribution. Runs locally and in cloud sessions.
# An existing, unrelated commit-msg hook is left untouched.
hook="$(git rev-parse --git-path hooks)/commit-msg"
if [ ! -e "$hook" ] || grep -q "Claude attribution found" "$hook"; then
  mkdir -p "$(dirname "$hook")"
  cat > "$hook" <<'EOF'
#!/bin/sh
if grep -qiE '^(co-authored-by:.*(claude|anthropic)|claude-session:)' "$1" ||
   { git var GIT_AUTHOR_IDENT; git var GIT_COMMITTER_IDENT; } | grep -qiE 'claude|anthropic'
then
    echo "Commit rejected: Claude attribution found" >&2
    exit 1
fi
EOF
  chmod +x "$hook"
else
  echo "commit-msg hook already exists, attribution check not installed" >&2
fi

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

# Commit as yourself in cloud sessions. Fill in an email linked to your GitHub account.
git_email=""
if [ -n "$git_email" ]; then
  git config user.name "lobauer"
  git config user.email "$git_email"
fi

# .NET 10 SDK (matches net10.0), glslangValidator for GLSL checks, and
# Xvfb + Mesa llvmpipe for a real OpenGL context without a GPU.
if ! command -v dotnet >/dev/null 2>&1 || ! command -v glslangValidator >/dev/null 2>&1 \
  || ! command -v Xvfb >/dev/null 2>&1; then
  apt-get update -qq
  apt-get install -y -qq dotnet-sdk-10.0 glslang-tools \
    xvfb libgl1-mesa-dri libglx-mesa0 mesa-utils
fi

# Warm the NuGet cache so the first build is fast.
dotnet restore Centauri-Engine.sln

# Virtual display for headless rendering; skipped if already running.
if ! pgrep -f "Xvfb :99" >/dev/null 2>&1; then
  nohup Xvfb :99 -screen 0 1280x720x24 >/tmp/xvfb.log 2>&1 &
fi
mkdir -p /tmp/xdg-runtime && chmod 700 /tmp/xdg-runtime
{
  echo "export DISPLAY=:99"
  echo "export XDG_RUNTIME_DIR=/tmp/xdg-runtime"
} >> "$CLAUDE_ENV_FILE"