#!/usr/bin/env bash
# ==============================================================================
# Infinity Core Memory — Hook & Profile Installer (Bash)
# ==============================================================================
# Installs:
#   1. Git hooks (post-merge, post-checkout) for auto-regeneration after pull/merge
#   2. Shell profile fragment for login-time memory status and aliases
#
# Usage:
#   bash scripts/install-hooks.sh                 # install git hooks only
#   bash scripts/install-hooks.sh --profile        # install git hooks + shell profile
#   bash scripts/install-hooks.sh --profile-only   # install shell profile only
#   bash scripts/install-hooks.sh --uninstall       # remove all installed hooks
#
# Requirements: bash 4+, git, Python 3.9+
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
GIT_HOOKS_DIR="${REPO_ROOT}/.git/hooks"
PROFILE_FRAGMENT="${SCRIPT_DIR}/profile-fragment.sh"
PROFILE_MARKER="# >>> infinity-core-memory >>>"
PROFILE_MARKER_END="# <<< infinity-core-memory <<<"

INSTALL_HOOKS=true
INSTALL_PROFILE=false
UNINSTALL=false

for arg in "$@"; do
    case "$arg" in
        --profile)      INSTALL_PROFILE=true ;;
        --profile-only) INSTALL_HOOKS=false; INSTALL_PROFILE=true ;;
        --uninstall)    UNINSTALL=true ;;
        --help|-h)
            sed -n '2,15p' "$0" | sed 's/^# //'
            exit 0
            ;;
        *) echo "[install-hooks] Unknown argument: $arg"; exit 1 ;;
    esac
done

# --------------------------------------------------------------------------
# Uninstall
# --------------------------------------------------------------------------
if [[ "${UNINSTALL}" == "true" ]]; then
    echo "[install-hooks] Uninstalling..."

    for hook in post-merge post-checkout; do
        HOOK_PATH="${GIT_HOOKS_DIR}/${hook}"
        if [[ -f "${HOOK_PATH}" ]] && grep -q "infinity-core-memory" "${HOOK_PATH}" 2>/dev/null; then
            rm -f "${HOOK_PATH}"
            echo "[install-hooks] Removed git hook: ${hook}"
        fi
    done

    # Remove from shell profiles
    for profile_file in "${HOME}/.bashrc" "${HOME}/.zshrc" "${HOME}/.bash_profile"; do
        if [[ -f "${profile_file}" ]] && grep -q "${PROFILE_MARKER}" "${profile_file}" 2>/dev/null; then
            # Remove the block between markers
            python3 -c "
import re, sys
with open('${profile_file}') as f:
    content = f.read()
pattern = r'\n?${PROFILE_MARKER}.*?${PROFILE_MARKER_END}\n?'
new_content = re.sub(pattern, '\n', content, flags=re.DOTALL)
with open('${profile_file}', 'w') as f:
    f.write(new_content)
print('Cleaned ${profile_file}')
"
        fi
    done

    echo "[install-hooks] Uninstall complete."
    exit 0
fi

echo "[install-hooks] Infinity Core Memory — Hook & Profile Installer"
echo "[install-hooks] Repo root: ${REPO_ROOT}"

# --------------------------------------------------------------------------
# Git Hooks
# --------------------------------------------------------------------------
if [[ "${INSTALL_HOOKS}" == "true" ]]; then
    if [[ ! -d "${GIT_HOOKS_DIR}" ]]; then
        echo "[install-hooks] ERROR: Not a git repository (no .git/hooks directory)."
        exit 1
    fi

    # post-merge: runs after `git pull` and `git merge`
    cat > "${GIT_HOOKS_DIR}/post-merge" << HOOK
#!/usr/bin/env bash
# infinity-core-memory: auto-regenerate memory after merge/pull
set -euo pipefail
REPO_ROOT="\$(git rev-parse --show-toplevel)"
if [[ -f "\${REPO_ROOT}/scripts/memory_generate.sh" ]]; then
    echo "[memory] Regenerating memory after merge..."
    bash "\${REPO_ROOT}/scripts/memory_generate.sh" 2>&1 | tail -3
fi
HOOK
    chmod +x "${GIT_HOOKS_DIR}/post-merge"
    echo "[install-hooks] ✓ Installed post-merge hook (auto-regenerate after git pull/merge)"

    # post-checkout: shows memory status when switching branches
    cat > "${GIT_HOOKS_DIR}/post-checkout" << HOOK
#!/usr/bin/env bash
# infinity-core-memory: show memory status on branch switch
REPO_ROOT="\$(git rev-parse --show-toplevel)"
LATEST_JSON="\${REPO_ROOT}/.infinity/memory/snapshots/latest.json"
if [[ -f "\${LATEST_JSON}" ]] && command -v python3 &>/dev/null; then
    GEN_AT=\$(python3 -c "
import json
try:
    with open('\${LATEST_JSON}') as f:
        s = json.load(f)
    print(s.get('generated_at','?')[:19])
except: print('unknown')
" 2>/dev/null)
    echo "[memory] Snapshot current as of: \${GEN_AT}"
fi
HOOK
    chmod +x "${GIT_HOOKS_DIR}/post-checkout"
    echo "[install-hooks] ✓ Installed post-checkout hook (memory status on branch switch)"
fi

# --------------------------------------------------------------------------
# Shell Profile Fragment
# --------------------------------------------------------------------------
if [[ "${INSTALL_PROFILE}" == "true" ]]; then
    if [[ ! -f "${PROFILE_FRAGMENT}" ]]; then
        echo "[install-hooks] ERROR: Profile fragment not found at ${PROFILE_FRAGMENT}"
        exit 1
    fi

    # Determine which profile files to update
    PROFILE_FILES=()
    if [[ -n "${ZSH_VERSION:-}" ]] || [[ "${SHELL}" == */zsh ]]; then
        PROFILE_FILES+=("${HOME}/.zshrc")
    fi
    if [[ -n "${BASH_VERSION:-}" ]] || [[ "${SHELL}" == */bash ]]; then
        PROFILE_FILES+=("${HOME}/.bashrc")
        [[ -f "${HOME}/.bash_profile" ]] && PROFILE_FILES+=("${HOME}/.bash_profile")
    fi
    # Default to both if detection fails
    [[ ${#PROFILE_FILES[@]} -eq 0 ]] && PROFILE_FILES=("${HOME}/.bashrc" "${HOME}/.zshrc")

    FRAGMENT_CONTENT="${PROFILE_MARKER}
# Infinity Core Memory — Auto-loaded on terminal open
# Repo: ${REPO_ROOT}
# To uninstall: bash ${REPO_ROOT}/scripts/install-hooks.sh --uninstall
export INFINITY_MEMORY_REPO=\"${REPO_ROOT}\"
source \"${PROFILE_FRAGMENT}\"
${PROFILE_MARKER_END}"

    for profile_file in "${PROFILE_FILES[@]}"; do
        if [[ ! -f "${profile_file}" ]]; then
            touch "${profile_file}"
        fi
        if grep -q "${PROFILE_MARKER}" "${profile_file}" 2>/dev/null; then
            echo "[install-hooks] ✓ Profile fragment already installed in ${profile_file} (skipping)"
        else
            echo "" >> "${profile_file}"
            echo "${FRAGMENT_CONTENT}" >> "${profile_file}"
            echo "[install-hooks] ✓ Installed profile fragment in ${profile_file}"
        fi
    done

    echo "[install-hooks]"
    echo "[install-hooks] 💡 Restart your terminal or run: source ~/.bashrc (or ~/.zshrc)"
    echo "[install-hooks]    Shell aliases now available: ix-status, ix-sync, ix-rehydrate, ix-memory"
fi

echo "[install-hooks]"
echo "[install-hooks] ✅ Installation complete."
echo "[install-hooks]"
echo "[install-hooks] What was installed:"
[[ "${INSTALL_HOOKS}" == "true" ]] && echo "[install-hooks]   • Git post-merge hook  (auto-regenerate after git pull)"
[[ "${INSTALL_HOOKS}" == "true" ]] && echo "[install-hooks]   • Git post-checkout hook (memory status on branch switch)"
[[ "${INSTALL_PROFILE}" == "true" ]] && echo "[install-hooks]   • Shell profile fragment (login-time memory status + aliases)"
echo "[install-hooks]"
echo "[install-hooks] To verify: bash scripts/memory_generate.sh --validate-only"
