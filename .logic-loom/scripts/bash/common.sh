#!/usr/bin/env bash
# (Moved to scripts/bash/) Common functions and variables for all scripts
# Constitutional Principle VII: Observability - Structured logging integrated

# ==============================================================================
# Load Structured Logging Library
# ==============================================================================

# Get script directory and repo root
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && git rev-parse --show-toplevel 2>/dev/null || echo "$SCRIPT_DIR/../..")"

# Source logging library if available
if [[ -f "$REPO_ROOT/.logic-loom/lib/logging.sh" ]]; then
    source "$REPO_ROOT/.logic-loom/lib/logging.sh"
    LOGGING_ENABLED=true
else
    # Fallback: Define no-op logging functions if library not found
    LOGGING_ENABLED=false
    log_info() { echo "[INFO] $1" >&2; }
    log_warn() { echo "[WARN] $1" >&2; }
    log_error() { echo "[ERROR] $1" >&2; }
    log_debug() { [[ "${CLAUDE_LOG_LEVEL:-INFO}" == "DEBUG" ]] && echo "[DEBUG] $1" >&2; }
    log_operation_start() { echo "$1" >&2; echo "op-$(date +%s)"; }
    log_operation_end() { echo "[DONE] $2 ($3)" >&2; }
fi

# ==============================================================================
# Core Repository Functions
# ==============================================================================

get_repo_root() {
    git rev-parse --show-toplevel
}

get_current_branch() {
    git rev-parse --abbrev-ref HEAD
}

# --- SDD waterfall pack helpers -------------------------------------------
# The following three functions encode the SDD pack's branch/path convention
# (NNN-name branches -> specs/NNN-name/). They are consumed ONLY by the SDD
# pack scripts (validate-spec/plan/tasks.sh, setup-plan.sh, get-feature-paths.sh,
# check-task-prerequisites.sh). The swarm pack (features/<name>/) and the
# governance core do NOT use them and impose no 3-digit-branch requirement.
# Do not treat "not on a feature branch" as a framework-wide gate.
check_feature_branch() {
    local branch="$1"
    if [[ ! "$branch" =~ ^[0-9]{3}- ]]; then
        log_error "Not on a feature branch. Current branch: $branch" "{\"branch\":\"$branch\"}"
        echo "ERROR: Not on a feature branch. Current branch: $branch" >&2
        echo "Feature branches should be named like: 001-feature-name" >&2
        return 1
    fi
    log_debug "Feature branch validated: $branch" "{\"branch\":\"$branch\"}"
    return 0
}

get_feature_dir() {
    echo "$1/specs/$2"
}

get_feature_paths() {
    local repo_root=$(get_repo_root)
    local current_branch=$(get_current_branch)
    local feature_dir=$(get_feature_dir "$repo_root" "$current_branch")

    log_debug "Feature paths calculated" "{\"repo_root\":\"$repo_root\",\"branch\":\"$current_branch\",\"feature_dir\":\"$feature_dir\"}"

    cat <<EOF
REPO_ROOT='$repo_root'
CURRENT_BRANCH='$current_branch'
FEATURE_DIR='$feature_dir'
FEATURE_SPEC='$feature_dir/spec.md'
IMPL_PLAN='$feature_dir/plan.md'
TASKS='$feature_dir/tasks.md'
RESEARCH='$feature_dir/research.md'
DATA_MODEL='$feature_dir/data-model.md'
QUICKSTART='$feature_dir/quickstart.md'
CONTRACTS_DIR='$feature_dir/contracts'
EOF
}
# --- end SDD waterfall pack helpers ----------------------------------------

check_file() {
    local file="$1"
    local label="$2"
    if [[ -f "$file" ]]; then
        echo "  ✓ $label"
        log_debug "File exists: $label" "{\"path\":\"$file\"}"
    else
        echo "  ✗ $label"
        log_debug "File missing: $label" "{\"path\":\"$file\"}"
    fi
}

check_dir() {
    local dir="$1"
    local label="$2"
    if [[ -d "$dir" && -n $(ls -A "$dir" 2>/dev/null) ]]; then
        echo "  ✓ $label"
        log_debug "Directory exists and not empty: $label" "{\"path\":\"$dir\"}"
    else
        echo "  ✗ $label"
        log_debug "Directory missing or empty: $label" "{\"path\":\"$dir\"}"
    fi
}

# ==============================================================================
# Git Operation Approval Function
# Constitutional Principle VI: NO automatic git operations without explicit user approval
# ==============================================================================

request_git_approval() {
    local operation="$1"
    local details="$2"

    # Log the approval request
    log_info "Git operation approval requested" "{\"operation\":\"$operation\",\"details\":\"$details\"}"

    echo ""
    echo "=========================================="
    echo "Git Operation Approval Required"
    echo "=========================================="
    echo "Operation: $operation"
    echo "Details: $details"
    echo ""
    echo "Constitutional Principle VI requires explicit approval for all git operations."
    echo ""
    read -p "Approve this operation? (y/n): " APPROVAL
    echo ""

    if [[ "$APPROVAL" =~ ^[Yy]$ ]]; then
        echo "✓ Operation approved by user"
        log_info "Git operation approved by user" "{\"operation\":\"$operation\",\"user_approved\":true}"
        return 0
    else
        echo "✗ Operation cancelled by user"
        log_warn "Git operation cancelled by user" "{\"operation\":\"$operation\",\"user_approved\":false}"
        return 1
    fi
}

# ==============================================================================
# T007: Enhanced Git Approval with Diff Preview
# Sprint 2: Git Safety Enhancements
# ==============================================================================

# Get git diff preview summary
get_git_diff_preview() {
    local diff_type="${1:-cached}"  # cached (staged) or HEAD (unstaged)

    if [[ "$diff_type" == "cached" ]]; then
        # Show staged changes
        git diff --cached --stat 2>/dev/null || echo "No staged changes"
    else
        # Show all changes
        git diff --stat 2>/dev/null || echo "No changes"
    fi
}

# Enhanced git approval with diff preview
request_git_approval_enhanced() {
    local operation="$1"
    local details="$2"
    local show_preview="${3:-true}"  # Show diff preview by default

    # Log the approval request
    log_info "Git operation approval requested (enhanced)" "{\"operation\":\"$operation\",\"details\":\"$details\",\"preview\":$show_preview}"

    echo ""
    echo "=========================================="
    echo "Git Operation Approval Required"
    echo "=========================================="
    echo "Operation: $operation"
    echo "Details: $details"
    echo ""

    # Show diff preview if requested
    if [[ "$show_preview" == "true" && "$operation" == *"Commit"* ]]; then
        echo "Changes to be committed:"
        echo "----------------------------------------"
        get_git_diff_preview "cached"
        echo "----------------------------------------"
        echo ""
        read -p "View full diff? (y/n): " VIEW_DIFF
        if [[ "$VIEW_DIFF" =~ ^[Yy]$ ]]; then
            echo ""
            git diff --cached
            echo ""
        fi
    fi

    echo "Constitutional Principle VI requires explicit approval for all git operations."
    echo ""
    read -p "Approve this operation? (y/n): " APPROVAL
    echo ""

    if [[ "$APPROVAL" =~ ^[Yy]$ ]]; then
        echo "✓ Operation approved by user"
        log_info "Git operation approved by user" "{\"operation\":\"$operation\",\"user_approved\":true}"
        return 0
    else
        echo "✗ Operation cancelled by user"
        log_warn "Git operation cancelled by user" "{\"operation\":\"$operation\",\"user_approved\":false}"
        return 1
    fi
}

# ==============================================================================
# T008: Git Checkpoint System
# Sprint 2: Git Safety Enhancements
#
# Records are stored as JSONL: one compact JSON object per line, matching the
# repo's existing line-delimited convention (graph-bridge.jsonl, delegation
# log). Readers below parse line-by-line, so records MUST stay one-line.
# ==============================================================================

# Resolve the checkpoint directory (override with LOOM_CHECKPOINT_DIR, e.g. in
# tests, so the suite never writes into the working tree).
checkpoint_dir_path() {
    echo "${LOOM_CHECKPOINT_DIR:-$REPO_ROOT/.logic-loom/logs/git-checkpoints}"
}

# Create git checkpoint
create_git_checkpoint() {
    local operation="$1"
    local details="${2:-}"

    # Get current state
    local commit_sha=$(git rev-parse HEAD 2>/dev/null || echo "unknown")
    local branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")
    local timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    local checkpoint_id=$(date +%s)

    # Checkpoint file
    local checkpoint_dir
    checkpoint_dir="$(checkpoint_dir_path)"
    local checkpoint_file="$checkpoint_dir/$(date +%Y-%m-%d).json"

    # Ensure directory exists
    mkdir -p "$checkpoint_dir"

    # Create checkpoint entry as ONE compact JSON line (JSONL). jq does the
    # string escaping so operation/details containing quotes stay valid JSON.
    local checkpoint_entry
    checkpoint_entry=$(jq -c -n \
        --arg checkpoint_id "$checkpoint_id" \
        --arg timestamp "$timestamp" \
        --arg operation "$operation" \
        --arg details "$details" \
        --arg commit_sha "$commit_sha" \
        --arg branch "$branch" \
        '{checkpoint_id: $checkpoint_id, timestamp: $timestamp, operation: $operation, details: $details, commit_sha: $commit_sha, branch: $branch}') || {
        echo "ERROR: failed to serialize checkpoint (is jq installed?)" >&2
        return 1
    }

    # Append to daily checkpoint file (JSON Lines format — one record per line)
    echo "$checkpoint_entry" >> "$checkpoint_file"

    # Log checkpoint creation
    log_info "Git checkpoint created" "{\"checkpoint_id\":\"$checkpoint_id\",\"operation\":\"$operation\",\"commit\":\"$commit_sha\",\"branch\":\"$branch\"}"

    echo "✓ Checkpoint created: $checkpoint_id"
    echo "  Commit: $commit_sha"
    echo "  Branch: $branch"
    echo "  Operation: $operation"

    echo "$checkpoint_id"
}

# List git checkpoints
list_git_checkpoints() {
    local days="${1:-7}"  # Show last 7 days by default

    local checkpoint_dir
    checkpoint_dir="$(checkpoint_dir_path)"

    if [[ ! -d "$checkpoint_dir" ]]; then
        echo "No checkpoints found"
        return 0
    fi

    echo "Git Checkpoints (last $days days):"
    echo "========================================"

    # Find checkpoint files from last N days
    find "$checkpoint_dir" -name "*.json" -type f -mtime -"$days" | sort -r | while read -r file; do
        echo ""
        echo "File: $(basename "$file")"
        echo "----------------------------------------"

        local skipped=0

        # Parse and display each checkpoint entry (one JSON object per line)
        while IFS= read -r line; do
            if [[ -n "$line" ]]; then
                # Records written before the JSONL fix were pretty-printed
                # across multiple lines; those lines are not parseable on their
                # own. Skip them rather than printing "unknown" noise.
                local fields
                fields=$(echo "$line" | jq -r '
                    [(.checkpoint_id // "unknown"),
                     (.timestamp // "unknown"),
                     (.operation // "unknown"),
                     (.commit_sha // "unknown"),
                     (.branch // "unknown")] | @tsv' 2>/dev/null) || {
                    skipped=$((skipped + 1))
                    continue
                }

                local checkpoint_id timestamp operation commit branch
                IFS=$'\t' read -r checkpoint_id timestamp operation commit branch <<< "$fields"
                commit=$(echo "$commit" | cut -c1-8)

                echo "  [$checkpoint_id] $timestamp"
                echo "    Operation: $operation"
                echo "    Commit: $commit"
                echo "    Branch: $branch"
                echo ""
            fi
        done < "$file"

        if [[ $skipped -gt 0 ]]; then
            echo "  ($skipped unparseable line(s) skipped — legacy pretty-printed records)"
            echo ""
        fi
    done

    echo "========================================"
}

# Restore from git checkpoint
restore_git_checkpoint() {
    local checkpoint_id="$1"

    if [[ -z "$checkpoint_id" ]]; then
        echo "ERROR: Checkpoint ID required"
        echo "Usage: restore_git_checkpoint <checkpoint_id>"
        return 1
    fi

    # Find checkpoint entry
    local checkpoint_dir
    checkpoint_dir="$(checkpoint_dir_path)"
    local checkpoint_entry=""

    # Search through checkpoint files (JSONL — select the matching record)
    for file in "$checkpoint_dir"/*.json; do
        if [[ -f "$file" ]]; then
            checkpoint_entry=$(jq -c --arg id "$checkpoint_id" \
                'select(.checkpoint_id == $id)' "$file" 2>/dev/null | head -1 || echo "")
            if [[ -n "$checkpoint_entry" ]]; then
                break
            fi
        fi
    done

    if [[ -z "$checkpoint_entry" ]]; then
        echo "ERROR: Checkpoint $checkpoint_id not found"
        return 1
    fi

    # Extract checkpoint details
    local commit_sha=$(echo "$checkpoint_entry" | jq -r '.commit_sha')
    local branch=$(echo "$checkpoint_entry" | jq -r '.branch')
    local operation=$(echo "$checkpoint_entry" | jq -r '.operation')

    echo "Found checkpoint:"
    echo "  ID: $checkpoint_id"
    echo "  Commit: $commit_sha"
    echo "  Branch: $branch"
    echo "  Operation: $operation"
    echo ""

    # Request approval for restore
    if ! request_git_approval "Restore Checkpoint" "Restore to commit $commit_sha on branch $branch"; then
        return 1
    fi

    # Restore the checkpoint
    echo "Restoring checkpoint..."

    # Checkout the branch
    git checkout "$branch" 2>/dev/null || {
        echo "ERROR: Failed to checkout branch $branch"
        return 1
    }

    # Reset to the checkpoint commit
    git reset --hard "$commit_sha" || {
        echo "ERROR: Failed to reset to commit $commit_sha"
        return 1
    }

    echo "✓ Checkpoint restored successfully"
    log_info "Git checkpoint restored" "{\"checkpoint_id\":\"$checkpoint_id\",\"commit\":\"$commit_sha\",\"branch\":\"$branch\"}"

    return 0
}

# Cleanup old checkpoints (older than 30 days)
cleanup_old_checkpoints() {
    local days="${1:-30}"

    local checkpoint_dir
    checkpoint_dir="$(checkpoint_dir_path)"

    if [[ ! -d "$checkpoint_dir" ]]; then
        echo "No checkpoints to clean up"
        return 0
    fi

    echo "Cleaning up checkpoints older than $days days..."

    # Find and remove old checkpoint files (use temp file to avoid subshell counter bug)
    local deleted_count=0
    local old_files
    old_files=$(find "$checkpoint_dir" -name "*.json" -type f -mtime +"$days" -print 2>/dev/null || echo "")

    if [[ -n "$old_files" ]]; then
        while IFS= read -r file; do
            rm -f "$file"
            deleted_count=$((deleted_count + 1))
            echo "  Removed: $(basename "$file")"
        done <<< "$old_files"
    fi

    if [[ $deleted_count -eq 0 ]]; then
        echo "✓ No old checkpoints to remove"
    else
        echo "✓ Cleaned up $deleted_count checkpoint file(s)"
    fi

    log_info "Git checkpoints cleaned up" "{\"days\":$days,\"count\":$deleted_count}"

    return 0
}

# ==============================================================================
# T009: Commit Message Suggestions
# Sprint 2: Git Safety Enhancements
# ==============================================================================

# Parse conventional commit type from staged changes
parse_conventional_commit_type() {
    # Analyze staged files to determine commit type
    local changes=$(git diff --cached --name-status 2>/dev/null)

    if [[ -z "$changes" ]]; then
        echo "chore"
        return 0
    fi

    # Count different types of changes.
    # NOTE: `grep -c` PRINTS "0" and EXITS 1 on no match, so `|| echo 0` appends
    # a SECOND line and yields "0\n0" — every `-gt` test below then dies with
    # "syntax error in expression". Use `|| true` (grep already printed the 0)
    # and default the empty case. See .docs/policies/shell-idiom-policy.md §1.
    local new_files modified_files deleted_files
    new_files=$(echo "$changes" | grep -c "^A" 2>/dev/null || true);      new_files=${new_files:-0}
    modified_files=$(echo "$changes" | grep -c "^M" 2>/dev/null || true); modified_files=${modified_files:-0}
    deleted_files=$(echo "$changes" | grep -c "^D" 2>/dev/null || true);  deleted_files=${deleted_files:-0}

    # Check file patterns (same idiom)
    local has_tests has_docs has_config
    has_tests=$(echo "$changes" | grep -c "test\|spec" 2>/dev/null || true);                       has_tests=${has_tests:-0}
    has_docs=$(echo "$changes" | grep -c "\.md$\|README\|docs/" 2>/dev/null || true);              has_docs=${has_docs:-0}
    has_config=$(echo "$changes" | grep -c "package\.json\|\.config\|\.rc$" 2>/dev/null || true);  has_config=${has_config:-0}

    # Determine commit type based on patterns
    if [[ $has_tests -gt 0 && $new_files -gt 0 ]]; then
        echo "test"
    elif [[ $has_docs -gt 0 ]]; then
        echo "docs"
    elif [[ $new_files -gt $modified_files ]]; then
        echo "feat"
    elif [[ $deleted_files -gt 0 ]]; then
        echo "refactor"
    elif [[ $has_config -gt 0 ]]; then
        echo "chore"
    else
        echo "fix"
    fi
}

# Suggest commit messages based on staged changes
suggest_commit_message() {
    # Get staged changes summary
    local stat=$(git diff --cached --stat 2>/dev/null | tail -1)

    if [[ -z "$stat" ]]; then
        echo "No staged changes to commit"
        return 1
    fi

    # Parse file count and line changes
    local file_count=$(echo "$stat" | grep -oE '[0-9]+ file' | grep -oE '[0-9]+' || echo 0)
    local insertions=$(echo "$stat" | grep -oE '[0-9]+ insertion' | grep -oE '[0-9]+' || echo 0)
    local deletions=$(echo "$stat" | grep -oE '[0-9]+ deletion' | grep -oE '[0-9]+' || echo 0)

    # Get changed files
    local changed_files=$(git diff --cached --name-only 2>/dev/null | head -5)

    # Determine conventional commit type
    local commit_type=$(parse_conventional_commit_type)

    echo "Commit Message Suggestions:"
    echo "========================================"
    echo "Changes: $file_count file(s), +$insertions, -$deletions"
    echo ""
    echo "Suggested messages:"
    echo ""

    # Generate 2-3 suggestions based on commit type
    case "$commit_type" in
        feat)
            echo "1. feat: Add new functionality to $(echo "$changed_files" | head -1 | xargs basename | cut -d. -f1)"
            echo "2. feat: Implement $(echo "$changed_files" | wc -l) new features"
            echo "3. feat: Add $(echo "$changed_files" | head -1 | xargs basename)"
            ;;
        fix)
            echo "1. fix: Resolve issue in $(echo "$changed_files" | head -1 | xargs basename | cut -d. -f1)"
            echo "2. fix: Update $(echo "$changed_files" | wc -l) files to fix bug"
            echo "3. fix: Correct behavior in $(echo "$changed_files" | head -1 | xargs basename)"
            ;;
        docs)
            echo "1. docs: Update documentation for $(echo "$changed_files" | head -1 | xargs basename | cut -d. -f1)"
            echo "2. docs: Improve $(echo "$changed_files" | wc -l) documentation file(s)"
            echo "3. docs: Update README and guides"
            ;;
        test)
            echo "1. test: Add tests for $(echo "$changed_files" | head -1 | xargs basename | cut -d. -f1)"
            echo "2. test: Expand test coverage (+$insertions lines)"
            echo "3. test: Add $(echo "$changed_files" | wc -l) test file(s)"
            ;;
        refactor)
            echo "1. refactor: Restructure $(echo "$changed_files" | head -1 | xargs basename | cut -d. -f1)"
            echo "2. refactor: Simplify code ($deletions lines removed)"
            echo "3. refactor: Improve $(echo "$changed_files" | wc -l) files"
            ;;
        chore)
            echo "1. chore: Update configuration and dependencies"
            echo "2. chore: Maintain $(echo "$changed_files" | wc -l) files"
            echo "3. chore: Update build and tooling"
            ;;
        *)
            echo "1. chore: Update $(echo "$changed_files" | head -1 | xargs basename)"
            echo "2. Update $file_count file(s) with $insertions insertions"
            ;;
    esac

    echo ""
    echo "========================================"
    echo "Changed files:"
    echo "$changed_files"
    echo "========================================"

    log_info "Commit message suggestions generated" "{\"type\":\"$commit_type\",\"files\":$file_count,\"insertions\":$insertions,\"deletions\":$deletions}"
}

# ==============================================================================
# Skill-Brief Extraction (Spec 006 - Agent Simplification)
# ==============================================================================

# Extract the Task Brief section from a plugin's SKILL.md file.
# Used to inject domain skill knowledge into Task tool prompts
# when spawning team workers (replacing custom agent definitions).
#
# Args: $1=plugin_name (e.g. "sdd-domain-backend")
#       $2=skill_name (e.g. "backend-operations")
# Output: Brief text from the ## Task Brief section, or empty string if missing
# Returns: 0 always (graceful degradation)
extract_skill_brief() {
    local plugin_name="${1:-}"
    local skill_name="${2:-}"

    if [ -z "$plugin_name" ] || [ -z "$skill_name" ]; then
        return 0
    fi

    local skill_file="$REPO_ROOT/plugins/$plugin_name/skills/$skill_name/SKILL.md"

    if [ ! -f "$skill_file" ]; then
        return 0
    fi

    # Extract content between "## Task Brief" and the next ## heading (or EOF)
    local in_brief=false
    local brief=""

    while IFS= read -r line; do
        if echo "$line" | grep -q '^## Task Brief'; then
            in_brief=true
            continue
        fi

        if [ "$in_brief" = true ]; then
            # Stop at next ## heading
            if echo "$line" | grep -q '^## '; then
                break
            fi
            brief="${brief}${line}
"
        fi
    done < "$skill_file"

    # Trim leading/trailing blank lines (macOS compatible)
    brief=$(echo "$brief" | sed '/^[[:space:]]*$/d')

    echo "$brief"
}

# Return the consolidated worker brief for a technical domain from the
# governance-core domain-brief registry (replaces the former sdd-domain-* plugins).
#
# Args:    $1=domain (e.g. "backend", "frontend")
# Output:  Task Brief text for injection into a swarm/team worker prompt, or empty
# Returns: 0 always (graceful degradation)
get_domain_brief() {
    local domain="${1:-}"
    [ -n "$domain" ] || return 0

    # Resolve the governance core plugin dir (loom-governance after rename;
    # sdd-governance before). First match wins.
    local gov_dir
    local shipped_emitted=false
    for gov_dir in loom-governance sdd-governance; do
        local brief_file="$REPO_ROOT/plugins/$gov_dir/domain-briefs/${domain}.md"
        if [ -f "$brief_file" ]; then
            # Emit content from the "## Task Brief" heading to EOF (skip the header).
            awk '/^## Task Brief/{f=1;next} f' "$brief_file"
            shipped_emitted=true
            break
        fi
    done

    # Project overlay (LOOM-0053): project-owned, never overwritten by
    # an update (it may offer a reviewed change you approve), so an adopter's own stack description survives an
    # upgrade. Appended AFTER the shipped content so the project's own words
    # come last. Emitted verbatim -- it is the adopter's file, not ours, so no
    # "## Task Brief" heading is required or stripped. Absent overlay ->
    # behavior is byte-identical to before this feature existed. Emitted even
    # when there was no shipped brief for this domain, so an adopter can add an
    # overlay for a domain the shipped registry does not cover.
    local overlay_file="$REPO_ROOT/.logic-loom/domain-briefs/${domain}.md"
    if [ -f "$overlay_file" ]; then
        if [ "$shipped_emitted" = true ]; then
            printf '\n'
        fi
        cat "$overlay_file"
    fi

    return 0
}

# ==============================================================================
# Logging Status
# ==============================================================================

if [[ "$LOGGING_ENABLED" == "true" ]]; then
    log_debug "common.sh loaded with structured logging enabled" "{\"log_level\":\"${CLAUDE_LOG_LEVEL:-INFO}\"}"
else
    echo "[WARN] Structured logging library not found, using fallback logging" >&2
fi
