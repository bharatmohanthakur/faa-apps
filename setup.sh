#!/bin/sh
# Makes .env from .env.example, with the sign-in code and the five secrets between the services filled in.
#
# Nobody hands these six values out: they are random strings made here, on your own machine, and they stay in .env.
# The services use the five secrets to recognise each other; the sign-in code is what your users type once per browser.
# What you still add yourself afterwards is what comes from outside: the model key and the embeddings address and key.
set -eu
cd "$(dirname "$0")"
if [ -e .env ]; then
  echo ".env is already there and was not changed. Remove it first if you want a new one" >&2
  echo "(the database passwords in it belong to the database volume: a new .env needs a new volume too)." >&2
  exit 1
fi
umask 077                                         # .env is readable by you only
random() { head -c "$1" /dev/urandom | od -An -tx1 | tr -d ' \n'; }    # letters and digits only

code="$(random 10)"
awk -v advisor="$(random 32)" -v gateway="$(random 32)" -v admin="$(random 32)" -v legis="$(random 32)" -v ontology="$(random 32)" -v code="$code" '
  /^WEB_ACCESS_CODE=$/      { print "WEB_ACCESS_CODE=" code; next }
  /^ADVISOR_TOKEN=$/        { print "ADVISOR_TOKEN=" advisor; next }
  /^GATEWAY_TOKEN=$/        { print "GATEWAY_TOKEN=" gateway; next }
  /^PG_ADMIN_PASSWORD=$/    { print "PG_ADMIN_PASSWORD=" admin; next }
  /^LEGIS_DB_PASSWORD=$/    { print "LEGIS_DB_PASSWORD=" legis; next }
  /^ONTOLOGY_DB_PASSWORD=$/ { print "ONTOLOGY_DB_PASSWORD=" ontology; next }
  { print }' .env.example > .env

echo ".env is made. The sign-in code for your users is: $code"
echo "(change WEB_ACCESS_CODE in .env to one you prefer; it can be changed at any time)"
echo
echo "Still to fill in, in .env:"
echo "  OPENROUTER_API_KEY              the model key (or MODEL_BASE_URL, MODEL_NAME, MODEL_API_KEY for your own model)"
echo "  EMBED_BASE_URL, EMBED_API_KEY   an endpoint that serves text-embedding-3-large"
echo "                                  (or leave both empty and set an embedding model on the administrator's page)"
echo
echo "Then: docker compose up -d"
