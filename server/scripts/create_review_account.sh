#!/usr/bin/env bash
# Створює на живому банку демо-рахунок для рецензента App Store; пароль питає з клавіатури.
#   ./server/scripts/create_review_account.sh root@<сервер> ~/.ssh/<ключ>
set -euo pipefail
[ $# -eq 2 ] || { echo "Потрібні два аргументи: root@сервер і ключ."; exit 2; }
code=$(base64 < "$(dirname "$0")/create_review_account.py" | tr -d '\n')
ssh -t -o IdentitiesOnly=yes -i "$2" "$1" "cd /opt/kopiyka/server && set -a && . ./.env && set +a && \
  runuser -u kopiyka --preserve-environment -- env HOME=/tmp /opt/kopiyka/venv/bin/python -c \
  'import base64; exec(compile(base64.b64decode(\"$code\"), \"review\", \"exec\"), {\"__name__\": \"__main__\"})'"
