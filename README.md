# The FAA apps in Docker

FAA Legal Adviser and the audit observations workspace as five images and one compose file.

| Part | Image tag | Runs as | What it is |
|---|---|---|---|
| Front end | `frontend-1.2.0` | `frontend` | The pages (legal adviser, audit workspace, administrator's page) and a relay to the backend. The only service a browser reaches. |
| Backend | `backend-1.2.0` | `team` | The legal team API. |
| | | `audit` | The audit observations service. Runs agent-written code in a box. |
| | | `gateway` | Gives the records analyst its model and the article search its embeddings. |
| | `analyst-1.2.0` | `analyst` | The records analyst: NVIDIA Auto-Ontology, unchanged, built from its own Dockerfile (Apache 2.0; its licence files are in the image under `/licenses`). Answers questions about counts and lists in the register. |
| Database | `database-1.2.0` | `database` | PostgreSQL 17 with the legislation register (20 tables, 5,821 legislations, 50,045 articles, and 1,686 articles added from official law files) and the records analyst's own database. The apps' database user may only read the register. |
| | `vectors-1.2.0` | `vectors` | Qdrant 1.15 with the six article collections (65,035 articles as vectors). |

All five are tags of one public repository on Docker Hub, `developmentcsp/faa-apps`. The run files (this guide, the
compose files, the settings template) are on GitHub: `https://github.com/bharatmohanthakur/faa-apps`.

No key, password, log, recorded question or uploaded file is in any image or in the Git repository. Everything secret
comes from `.env`, which you write yourself and which Git ignores.

## Start it

Needs Docker 24 or later with the compose plugin 2.24 or later, about 8 GB of disk and 6 GB of memory. No account
is needed to download.

    git clone https://github.com/bharatmohanthakur/faa-apps.git
    cd faa-apps
    ./setup.sh                        # makes .env, with the sign-in code and the five secrets filled in
    # add to .env what comes from outside: the model key, the embeddings address and key
    docker compose up -d
    docker compose ps                 # all seven "healthy" after about a minute

The first `up` downloads the five images (about 1.7 GB). The same run files are also inside the front end image:
`docker run --rm --entrypoint tar developmentcsp/faa-apps:frontend-1.2.0 -C /deploy -cf - . | tar -xf -`.

The first start restores the two databases (about 25 seconds) and the article collections (about 30 seconds) into
their volumes. Later starts find them there.

The page is then on `http://<this server>:8098`. It asks once per browser for `WEB_ACCESS_CODE`.

## What goes in `.env`

**Made for you by `./setup.sh`.** Nobody hands these out: they are random strings made on your own machine.

- **Sign-in:** `WEB_ACCESS_CODE`, the code your users type once per browser. The script prints it. Change it to one
  you prefer at any time (then `docker compose up -d`).
- **Five secrets between the services:** `ADVISOR_TOKEN`, `GATEWAY_TOKEN`, `PG_ADMIN_PASSWORD`, `LEGIS_DB_PASSWORD`,
  `ONTOLOGY_DB_PASSWORD`. The services use them to recognise each other; no person ever types them. The three
  database passwords are used when the database volume is first created; changing them later in `.env` alone does
  not change them in the database.
- By hand instead of the script: `cp .env.example .env && chmod 600 .env`, then a random string of letters and
  digits for each of the six (`openssl rand -hex 32` prints one).

**What you bring from outside.**

- **The model:** `OPENROUTER_API_KEY` for the default (GLM 5.3 on OpenRouter), or `MODEL_BASE_URL`, `MODEL_NAME` and
  `MODEL_API_KEY` for any other OpenAI-style endpoint.
- **Embeddings:** `EMBED_BASE_URL` and `EMBED_API_KEY` of an OpenAI-style endpoint that serves
  `text-embedding-3-large`, the model the delivered article collections were built with. To use another embedding
  model, leave both empty and set it on the administrator's page ("The embedding model" below).

## HTTPS and the administrator's page

The administrator's page (which model the apps use: address, key, model name) answers only over HTTPS.

1. Point a host name at the server and open ports 80 and 443.
2. In `.env`: `COMPOSE_FILE=docker-compose.yml:docker-compose.https.yml`, `SITE_HOST=<the host name>`, and
   `WEB_ADMIN_KEY=<24 characters or more>`.
3. `docker compose up -d`.

Caddy gets and renews the certificate by itself. The page is then on `https://<the host name>`, the administrator's
page on `https://<the host name>/admin`. A model saved there is used from the next question on, by both apps and by
the records analyst, with no restart. It is kept in the volume `model`; "Use default model" returns to what `.env` says.

Tests reported for these apps were made with GLM 5.3. The page's Test button checks that another model's endpoint
supports what the apps need, not how well it answers.

## The embedding model

The articles are stored as vectors made by one embedding model, and a question is found only if the same model
embeds it. The administrator's page has a second part for it: address, key and model name of any OpenAI-style
embeddings endpoint, with **Test** and **Save**.

- **Test** shows what saving would do. If the model gives the same vectors as the ones in use (the same model at
  another address), Save changes the address at once.
- **Otherwise Save embeds every article again** with the new model: 65,035 articles, about 8 million tokens. The
  page shows how far it is; it goes on if the page is closed and continues after a restart. Users see no change
  until it is complete; then the search moves to the new vectors.
- **The records analyst follows.** It keeps a few hundred vectors of its own; they are made again by the new model
  at the same moment, and the page says so. Its store has a fixed size of 2,048 numbers: shorter vectors are filled
  up with zeros, which changes nothing, and longer ones are cut, which costs some accuracy for a model not trained
  to be shortened.
- **Use default embedding model** goes back to the delivered vectors and `EMBED_*` of `.env` at once, for the search
  and for the analyst. The delivered vectors are never changed or removed; a set built for another model is removed
  when it goes out of use.
- Texts longer than the address accepts are cut to what it takes. Test finds that limit when the address refuses a long
  text; an address that shortens texts silently cannot be told apart.
- Every question, and during re-embedding a short account of every article, is sent to the address set here.

Answer quality was tested with `text-embedding-3-large`. Another embedding model finds other articles for the same
question, so check answers after a change.

## The records analyst

Questions about figures in the register ("how many laws were issued in 2023") go to the records analyst, which
writes SQL and runs it on the register with the read-only database user. Lookups, searches and legal questions do
not use it.

- **Its model** is the one model the apps use (the default, or what an administrator saved), reached through the
  gateway. On the server this package came from it runs on a model of its own, GPT-5.6 Sol on Azure; to keep that,
  set `SOL_BASE_URL`, `SOL_API_KEY` and `SOL_MODEL` in `.env`.
- **Its database** (`auto_ontology`, in the same PostgreSQL) holds its catalogue of the register's tables, its terms
  and their vectors. It belongs to a role of its own (`ONTOLOGY_DB_PASSWORD`). The accounts, sessions and keys of
  its web application were not exported, and that web application is not part of the package.
- Nothing but the legal team's service reaches it: its port is not published.

## The audit box

The audit service runs code that a model wrote, on files a user uploaded. It does so in a box built with bubblewrap:
no network, no capability, only the evidence (read-only) and one work folder.

- **Three security settings differ for the `audit` service only**, because Docker's defaults do not let a container
  create the Linux namespaces the box is made of:
  - `seccomp-audit.json` replaces Docker's system-call filter. It is Docker's default filter (moby v28.1.1) with six
    calls added: `clone`, `unshare`, `mount`, `umount2`, `pivot_root`, `sethostname`. Everything else the default
    refuses stays refused, for the service and for the code in the box.
  - Docker's AppArmor profile is off (`apparmor=unconfined`): it refuses every mount, and the box is built from mounts.
  - `/proc` is not masked (`systempaths=unconfined`): the kernel will not give the box its own `/proc` otherwise.
  The service itself still runs as an ordinary user with every capability dropped and a read-only file system, so the
  unmasked files stay closed to it by their own permissions.
- **A stronger arrangement, not built:** running the box in a separate container that holds no key, so that the
  service that holds the model key and the database password keeps all of Docker's defaults. Say if you want it.
- **Limits.** The container is capped (`AUDIT_MEMORY`, 4g; `AUDIT_PIDS`, 512). Each box gets 1 GB per process,
  64 tasks, 60 seconds, and is what the kernel ends first if the container runs out of memory. If the caps are
  taken off the container, the service refuses to run code.
- This is namespace isolation, not a virtual machine: a kernel bug could be a way out.

## What is not in the package

- **The self-healing loops** of the server installation (they drive a coding agent and git).
- **The tools that load data** from the source database and from law files, and the records analyst's web
  application (its ontology editor). The register, the collections and the analyst's catalogue are a copy taken on
  27 November 2026.

## Day to day

    docker compose logs -f team          # or audit, analyst, frontend, gateway, database, vectors
    docker compose restart audit
    docker compose down                  # stops everything; volumes (data) stay
    docker compose pull && docker compose up -d      # after FAA_VERSION is changed in .env

Volumes worth backing up: `audit-data` (engagements: evidence, workpapers, reports), `web-data` (sign-in key,
feedback, the admin journal) and `model` (the saved model and embedding settings). `database` and `vectors` can
always be restored from their images: remove the volume and start again (after that, a changed embedding model has
to embed the articles again; "Use default embedding model" first avoids a search that finds nothing).

**Coming from 1.0.0 or 1.1.0:** add `ONTOLOGY_DB_PASSWORD` to `.env`, take the new compose files (`git pull`), and
remove the `database` volume once (`docker compose down`, then `docker volume rm faa_database`), so that the first
start creates the analyst's database beside the register. Nothing else is kept in that volume.

`no-new-privileges` can be added to every service's `security_opt` on Docker installed from Docker's own packages.
Docker installed as a snap refuses to start containers with it, which is why it is not set here.

## Rebuilding the images

For whoever holds the two projects' source, which is not in the Git repository of the run files. From the legal
project, with the audit project and a data folder beside it:

    pg_dump -Fc --no-owner --no-privileges legislation > data/db/legislation.dump
    pg_dump -Fc --no-owner --no-privileges --exclude-table-data='frontend.*' auto_ontology > data/db/auto_ontology.dump
    # data/db/auto_ontology_frontend.sql: the two rows of that schema the analyst needs (database/Dockerfile says which)
    # data/snapshots/<collection>.snapshot: one Qdrant snapshot per collection
    deploy/docker/build.sh <audit project> <data folder> 1.2.0
    AUTO_ONTOLOGY=<Auto-Ontology checkout> deploy/docker/build.sh <audit project> <data folder> 1.2.0 analyst

`build.sh` takes the names of single images after the version (`backend frontend database vectors analyst`).
