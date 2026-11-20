#!/bin/bash

echo "Hi! Starting certbot container..."

cleanup() {
    echo "Received signal, shutting down gracefully..."
    pkill crond
    pkill tail
    exit 0
}
trap cleanup SIGTERM SIGINT

cp /scripts/renew-certs.sh /usr/local/bin/renew-certs.sh
chmod +x /usr/local/bin/renew-certs.sh
echo "Running initial certificate renewal..."
sh /usr/local/bin/renew-certs.sh

echo "Setting up cron job (every 5 days at 6 AM)..."
# Переменные для cron кладём в файл и подгружаем в самой задаче:
# так они гарантированно доходят до скрипта, в том числе CERTS с ';'
(
  echo "export CERTBOT_OWNER_EMAIL='${CERTBOT_OWNER_EMAIL}'"
  echo "export CERTS='${CERTS}'"
  echo "export TELEGRAM_BOT_TOKEN='${TELEGRAM_BOT_TOKEN}'"
  echo "export TELEGRAM_CHAT_ID='${TELEGRAM_CHAT_ID}'"
) > /etc/certbot.env
chmod 600 /etc/certbot.env
echo "0 6 */5 * * . /etc/certbot.env && sh /usr/local/bin/renew-certs.sh >> /var/log/cron.log 2>&1" | crontab -

echo "Starting cron daemon..."
crond
touch /var/log/cron.log
echo "Container started. Tailing cron log..."
tail -f /var/log/cron.log &

wait

