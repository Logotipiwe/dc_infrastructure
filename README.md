# Инструкции к инфре
## Nginx ingress
### Сертификаты: certbot в контейнере (основной способ)
`infra/certbot.yml` выпускает сертификаты через HTTP-01 (webroot `infra/nginx/well-known`, ingress отдаёт его
по `/.well-known/`, в т.ч. на :80 до редиректа на https) — по одному на каждую запись в `CERTS`
(`<папка в nginx/ssl>=<домены>`): сейчас `all.logotipiwe.ru` (logotipiwe.ru) и `all.chestno-game.all` (chestno-game.ru).
Wildcard через HTTP-01 невозможен — нужные поддомены перечислять явно (они должны резолвиться на этот сервер).
DNS-challenge через плагин Timeweb больше не используется: TXT-записи не успевали расходиться и копились в зоне.
Выпуск при старте контейнера и далее каждые 5 дней. Результат:
`/kuber/certs/<папка>/{fullchain,privkey}.pem` на сервере + файлы в Telegram (ошибки — тоже в Telegram).

Разово выпустить руками на хосте (certbot там установлен):
```shell
certbot certonly --webroot -w /kuber/infra/nginx/well-known --cert-name all.chestno-game.all -d chestno-game.ru
```
Файлы — в `/etc/letsencrypt/live/<имя>/`.

Сам ingress берёт сертификаты из `/kuber/infra/nginx/ssl/<папка>/`, а ingress-деплой перезаливает эту папку из
`dc_vars/dc-vars-data/ssl/`. Поэтому новый сертификат надо положить **в обе точки**:
1. в рантайм: `cp -r /kuber/certs/all.* /kuber/infra/nginx/ssl/ && docker exec ingress nginx -t && docker exec ingress nginx -s reload`;
2. в `dc_vars/dc-vars-data/ssl/<папка>/` + коммит/пуш — иначе следующий деплой ingress затрёт сертификат старым.

Передеплой certbot — коммит с `[ssl]` или `[certbot]` (или ручной запуск workflow «Certbot CI»).

### Обновление сертификата через certbot (вручную, legacy)
В консоли хост системы прогнать:
```shell
sudo certbot certonly --webroot
```
В webroot ввести `/kuber/infra/nginx/well-known`

Скопировать содержимое pem файлов в .crt и .key файлы

#### Wildcard domain cert
On server shell:
```shell
certbot certonly -d *.logotipiwe.ru --manual
```
Put txt record in timeweb dns.

### Certbot автоматический
На хосте:
```shell
apt-get update
apt-get install python3-pip -y
pip install certbot-dns-timeweb
```
Заполнить /ini
```
dns_timeweb_api_key = XXXXXXXXXXXXXXXXXXX
```

Сам сертбот:
```shell
certbot certonly --authenticator dns-timeweb \
  --dns-timeweb-credentials /etc/letsencrypt/timeweb-creds.ini \
  -d logotipiwe.ru -d *.logotipiwe.ru -n --expand
```

TODO - сделать это в докер контенйере локально

## n8n Setup
### Initial Database Setup
Before first deployment, create the n8n database in PostgreSQL:
```shell
-- Connect to pg container
docker exec -it pg psql -U postgres
```
```sql
-- Create database and user
CREATE DATABASE n8n;
GRANT ALL PRIVILEGES ON DATABASE n8n TO postgres;
\q
```

## Загрузка бэкапов из тг

- файл из тг распаковать в sql и загрузить руками в pgAdmin (в файл-менеджер). Если надо - увеличить лмимт размера файлва в настройках
- В нужной бд через Restore... выполнить этот файл