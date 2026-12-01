#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

if [[ ! -f Package.swift || ! -f Sources/PredictiveCore/LanguageEngine.swift ]]; then
    printf '%s\n' 'Run this script inside DS4Predictive.' >&2
    exit 1
fi

if [[ ! -f .gitignore ]] || ! git check-ignore --no-index --quiet .build/cleanup-probe || ! git check-ignore --no-index --quiet Sources/.DS_Store; then
    printf '%s\n' 'Install the supplied .gitignore before running this script.' >&2
    exit 1
fi

git rm -r --cached --ignore-unmatch -- .build/ .DS_Store ':(glob)**/.DS_Store'
git add -- .gitignore README.md assets/hero.png scripts/clean-repo.sh
git diff --cached --stat
