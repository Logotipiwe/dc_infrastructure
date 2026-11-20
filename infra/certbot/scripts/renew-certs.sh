#!/bin/sh
# Выпуск/продление сертификатов через HTTP-01 (webroot).
#
# Webroot — infra/nginx/well-known, его отдаёт ingress по /.well-known/ (в т.ч. на :80 до редиректа на https).
# Wildcard через HTTP-01 невозможен, поэтому в CERTS — только конкретные хосты.
#
# CERTS — список сертификатов через ';', каждый в формате <имя>=<домен>,<домен>,...
# <имя> совпадает с папкой в infra/nginx/ssl/ (и в dc_vars/dc-vars-data/ssl/), например:
#   all.logotipiwe.ru=logotipiwe.ru;all.chestno-game.all=chestno-game.ru
#
# Каждый сертификат выпускается отдельно: если упадёт один, остальные всё равно продлятся.
# Результат: /host-certs/<имя>/{fullchain,privkey}.pem (на хосте — /kuber/certs/<имя>/) + файлы в Telegram.
# CERTBOT_EXTRA_ARGS — доп. флаги certbot (например --dry-run для проверки).

WEBROOT=${WEBROOT:-/webroot}

echo "Starting certificate renewal process at $(date)..."

if [ -z "${CERTS:-}" ]; then
  echo "CERTS is empty, nothing to do"
  exit 1
fi

mkdir -p /host-certs

tg_message() {
  curl -s -o /dev/null -m 30 -F chat_id="${TELEGRAM_CHAT_ID}" -F text="$1" \
    "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage"
}

tg_document() {
  curl -s -o /dev/null -m 30 -F chat_id="${TELEGRAM_CHAT_ID}" -F caption="$2" -F document=@"$1" \
    "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendDocument"
}

FAILED=""
OK=""

OLD_IFS=$IFS
IFS=';'
for entry in $CERTS; do
  IFS=$OLD_IFS
  name=${entry%%=*}
  domains=${entry#*=}
  if [ -z "$name" ] || [ -z "$domains" ] || [ "$name" = "$entry" ]; then
    echo "Skipping malformed entry: '$entry'"
    IFS=';'
    continue
  fi

  echo "=== [$name] $domains"
  # shellcheck disable=SC2086
  if certbot certonly --webroot -w "$WEBROOT" \
      --cert-name "$name" \
      -d "$domains" -n --expand \
      --force-renewal \
      --agree-tos --email="${CERTBOT_OWNER_EMAIL}" ${CERTBOT_EXTRA_ARGS:-}; then
    live="/etc/letsencrypt/live/$name"
    if [ -f "$live/fullchain.pem" ]; then
      mkdir -p "/host-certs/$name"
      cp -L "$live/privkey.pem" "/host-certs/$name/"
      cp -L "$live/fullchain.pem" "/host-certs/$name/"
      echo "[$name] copied to /host-certs/$name/"
      ls -la "/host-certs/$name/"

      tg_document "$live/privkey.pem" "$name/privkey.pem"
      tg_document "$live/fullchain.pem" "$name/fullchain.pem"
    fi
    OK="$OK $name"
  else
    echo "[$name] FAILED"
    tg_message "certbot: не удалось выпустить сертификат $name ($domains). Смотри docker logs certbot"
    FAILED="$FAILED $name"
  fi
  IFS=';'
done
IFS=$OLD_IFS

echo "Renewed:${OK:- none}"
echo "Failed:${FAILED:- none}"
echo "Certificate renewal completed at $(date)"

[ -z "$FAILED" ]
