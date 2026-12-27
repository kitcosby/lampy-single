#!/bin/sh
# lampy-entrypoint.sh — container entrypoint for the Lampy single image.
#
# Resolves the PostgreSQL password ONCE, before supervisord starts, so
# every consumer (the postgres entrypoint, pgai-worker.sh, forum-start.sh)
# inherits the same value from the container environment. supervisord.conf
# deliberately contains no %(ENV_...)s expansions; programs read the
# inherited environment directly (see codeserver-start.sh for why).
#
# Precedence for POSTGRES_PASSWORD:
#   1. Supplied at run time (-e POSTGRES_PASSWORD=...) — always wins,
#      never stored, never printed.
#   2. The value generated on first boot, stored mode 600 at
#      /home/postgres/pgdata/.generated-postgres-password (inside the
#      pgdata volume, so it persists exactly as long as the data does).
#   3. Fresh data directory and no supplied value: generate a 48-char
#      URL-safe password, store it, print it ONCE in a marked block on
#      the container log, and use it.
#   4. Existing data directory, no supplied value, no stored value
#      (an upgrade from an image that shipped a default): leave
#      POSTGRES_PASSWORD unset and print a warning. An existing
#      database's password is never silently changed or guessed here —
#      the operator supplies the existing password at run time.
#
# PASSWORD (code-server) is never generated, stored, or printed here:
# unset PASSWORD keeps the IDE disabled, exactly as codeserver-start.sh
# has always behaved. Supply it deliberately to enable the IDE.
#
# Design: GPT design v2 (2026-12-27, verified against this repo by
# Muse), Kit's ruling the same day accepting that on upgrade the IDE
# stays off until PASSWORD is supplied. The single pre-supervisord
# resolver replaces the design's per-program step because three
# programs consume POSTGRES_PASSWORD (verified in supervisord.conf,
# pgai-worker.sh, forum-start.sh).
set -e

PGROOT="/home/postgres/pgdata"
PGDATA="${PGDATA:-$PGROOT/data}"
STORE="$PGROOT/.generated-postgres-password"

if [ -n "${POSTGRES_PASSWORD:-}" ]; then
  : # Case 1: operator-supplied. Pass through untouched.
elif [ -f "$STORE" ]; then
  # Case 2: reuse the first-boot generated value.
  POSTGRES_PASSWORD="$(cat "$STORE")"
  export POSTGRES_PASSWORD
elif [ ! -s "$PGDATA/PG_VERSION" ]; then
  # Case 3: fresh data directory — generate once.
  if command -v python3 >/dev/null 2>&1; then
    GEN="$(python3 -c 'import secrets; print(secrets.token_urlsafe(36))')"
  else
    GEN="$(head -c 48 /dev/urandom | base64 | tr -d '\n' | tr '/+' '_-' | cut -c1-48)"
  fi
  mkdir -p "$PGROOT"
  ( umask 077 && printf '%s' "$GEN" > "$STORE" )
  POSTGRES_PASSWORD="$GEN"
  export POSTGRES_PASSWORD
  echo "==================================================================" >&2
  echo " LAMPY FIRST BOOT — a PostgreSQL password was generated:" >&2
  echo "" >&2
  echo "   $GEN" >&2
  echo "" >&2
  echo " It is stored (mode 600) at $STORE" >&2
  echo " inside the pgdata volume and is reused on every restart." >&2
  echo " It will NOT be printed again. To use your own password instead," >&2
  echo " stop the container, delete that file, and re-run with" >&2
  echo " -e POSTGRES_PASSWORD=<your password> on a fresh data directory." >&2
  echo "==================================================================" >&2
else
  # Case 4: existing data directory, nothing supplied or stored.
  echo "==================================================================" >&2
  echo " LAMPY UPGRADE — no POSTGRES_PASSWORD was supplied and no" >&2
  echo " generated password is stored for this existing data directory." >&2
  echo " The database keeps its existing password; nothing was changed." >&2
  echo " Re-run with -e POSTGRES_PASSWORD=<your existing password>." >&2
  echo " (If you never changed it on the old image, it is the old" >&2
  echo " shipped default.) Services that require POSTGRES_PASSWORD" >&2
  echo " (pgai worker) will not start until it is supplied." >&2
  echo "==================================================================" >&2
fi

exec supervisord -n -c /etc/supervisor/conf.d/lampy.conf
