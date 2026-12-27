# Lampy Single

A single Docker container that runs the full Lampy forum stack: PostgreSQL (with TimescaleDB + pgvector), Apache, Ollama (with Gwen), James mail server, code-server, pgai-vectorizer worker, and a Flask forum app.

## Pull the prebuilt image

No build needed — pull from Docker Hub:

```bash
docker pull kitcosby/lampy-single:latest
```

(digest `sha256:69a301fb52d664e31105972d88b1d2431d923e2bb8474e2c531e08a59e004455`).
A legacy mirror of the same image exists on GHCR under the retired
cosbykit-afk account; that account is no longer maintained, so use
the Docker Hub copy.

## What's inside

| Program | Role |
|---|---|
| PostgreSQL 16 | Database (TimescaleDB, pgvector, pgai) |
| Apache 2 | Web server, proxies `/app` to the forum |
| Ollama | LLM runtime (ships `qwen3:0.6b` + `gwen:latest`) |
| James | Mail server (JPA/Guice) |
| code-server | VS Code in the browser (:8080) |
| pgai-worker | Vectorizer worker |
| forum | Flask + gunicorn app on 127.0.0.1:8000 |

## Build prerequisites

The Dockerfile expects two directories in the build context (they are **not** in this repo):

- `wheelhouse/` — offline Python wheelhouse (209 wheels: torch, pgai, flask, gunicorn, psycopg, etc.)
- `ollama-donor/` — vendored Ollama binaries (`/usr/bin/ollama`, `/usr/lib/ollama/`, `/usr/share/ollama/`)

Place them next to the Dockerfile, then:

```bash
docker build -t lampy-single .
```

## Run

The image ships with **no default passwords**:

```bash
docker run -d --name lampy \
  -v lampy-pgdata:/home/postgres/pgdata \
  -p 8080:8080 -p 8000:8000 lampy-single
```

On first boot, a PostgreSQL password is generated, stored inside the
pgdata volume, and printed once in a marked block in the container
log — copy it from there:

```bash
docker logs lampy
```

Restarts reuse the stored password and never print it again.
**code-server (the IDE on port 8080) is disabled** unless you supply
its password yourself — an unset `PASSWORD` keeps the IDE off, by
design.

With your own passwords (these always win over the generated one):

```bash
docker run -d --name lampy \
  -v lampy-pgdata:/home/postgres/pgdata \
  -e PASSWORD='your-code-server-password' \
  -e POSTGRES_PASSWORD='your-db-password' \
  -p 8080:8080 -p 8000:8000 lampy-single
```

### Upgrading from an earlier image

Earlier images shipped `password` as the built-in default for both
services. That default is gone:

- **code-server will be OFF after upgrading** until you re-run with
  `-e PASSWORD=...`. This is deliberate — the IDE is never exposed
  on a known or absent credential.
- **Your existing PostgreSQL password is unchanged.** The generated
  password applies only to fresh data directories. On an existing
  data directory, supply your current password with
  `-e POSTGRES_PASSWORD=...` (if you never changed it, it is the old
  default); the container log prints a reminder when neither a
  supplied nor a stored password is found.

The forum app is served at `http://localhost:8000/` directly and via Apache at `http://localhost/app/`.

## Validate

```bash
./pressure-test.sh lampy-single
```

Checks the image filesystem for required binaries, configs, symlinks, and scans for leaked secrets. Needs a Linux host (or WSL2) — Git Bash on Windows cannot create the symlinks.

## Layout

- `Dockerfile` — the image definition
- `supervisord.conf` — process supervision (all 7 programs)
- `forum-app/` — Flask forum source (templates + schema)
- `forum-start.sh` — forum bootstrap (waits for Postgres, creates role/db, applies schema, starts gunicorn)
- `apache2-lampy.conf` — Apache vhost (proxies `/app` → 127.0.0.1:8000)
- `codeserver-start.sh`, `pgai-worker.sh` — service launchers
- `Modelfile.gwen` — Gwen model definition
- `pressure-test.sh` — image validation harness
- `build.sh`, `build-cloud.sh` — build helpers

## Build status (2026-09-28)

- **Image published** — `kitcosby/lampy-single:windows-1.0.0`
  (digest `sha256:69a301fb52d664e31105972d88b1d2431d923e2bb8474e2c531e08a59e004455`);
  a legacy GHCR mirror under the retired cosbykit-afk account is no
  longer updated.
- **Build inputs** — the Dockerfile's `wheelhouse/` and `ollama-donor/`
  directories come from the
  [lampy-deps](https://github.com/kitcosby/lampy-deps) repository
  (its README carries the current download location for the
  build-deps-v1 parts, plus assembly instructions and checksums).
- **Validated** — `pressure-test.sh` passes against the published image;
  all 7 supervisord programs start.

## Known issues

- **Empty `build-deps-v1` release on this repo** — a leftover tag with no
  assets; the real dependency files are on
  [lampy-deps](https://github.com/kitcosby/lampy-deps).
  Ignore the one here.
- **`latest` tags float** — pin the digest
  (`sha256:69a301fb52d664e31105972d88b1d2431d923e2bb8474e2c531e08a59e004455`)
  if you need a reproducible pull.

## License

Public domain — see [UNLICENSE](UNLICENSE).
