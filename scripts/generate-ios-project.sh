#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

command -v xcodegen >/dev/null || {
    echo "xcodegen is required (brew install xcodegen)" >&2
    exit 1
}

xcodegen generate --spec "$PROJECT_ROOT/ios/project.yml" --project "$PROJECT_ROOT/ios"
