#!/bin/zsh
# Builds Segue and publishes it to christoforakis.com/segue/ (Cloudflare Pages deploys main in ~30 s).
# Usage: tools/deploy.sh [commit message]
set -euo pipefail
cd "${0:A:h}/.."
MSG=${1:-"Segue: update"}
npx tsc --noEmit -p .
npx vitest run
SEGUE_BASE=/segue/ npx vite build
if grep -rqi "samxemma\|Lucky Chops" dist; then echo "dev seed leaked into dist"; exit 1; fi
WORK=$(mktemp -d)
gh repo clone Sparkbiscuit/christoforakis-site "$WORK/site" -- --depth 1 --quiet
mkdir -p "$WORK/site/segue"
# keep the live config.json (it holds the Apple Music developer token)
if [ -f "$WORK/site/segue/config.json" ]; then cp "$WORK/site/segue/config.json" "$WORK/config.json"; fi
rsync -a --delete dist/ "$WORK/site/segue/"
if [ -f "$WORK/config.json" ]; then cp "$WORK/config.json" "$WORK/site/segue/config.json"; fi
# a local deploy.config.json (gitignored) replaces it, e.g. with a new Apple Music developer token
if [ -f deploy.config.json ]; then cp deploy.config.json "$WORK/site/segue/config.json"; fi
cd "$WORK/site"
git add segue
git status --short
git commit -q -m "$MSG" || { echo "nothing to deploy"; exit 0; }
git push -q origin HEAD:main
echo "pushed $(git rev-parse --short HEAD) -> https://christoforakis.com/segue/"
