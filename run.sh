#!/bin/bash
set -e

DB_NAME="projekt"
DB_USER="$USER"
DB_HOST="localhost"

cd "$(dirname "$0")"

#PostgreSQL
systemctl is-active --quiet postgresql || sudo systemctl start postgresql

#baza
psql -h "$DB_HOST" -U "$DB_USER" -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$DB_NAME'" | grep -q 1 \
    || createdb -h "$DB_HOST" -U "$DB_USER" "$DB_NAME"

# sql
for f in $(ls sql/*.sql | grep -v bez_komentarzy); do
    echo "== $f"
    psql -h "$DB_HOST" -U "$DB_USER" -d "$DB_NAME" -q -v ON_ERROR_STOP=1 -f "$f"
done

#GUI
echo "TODO:GUI"
