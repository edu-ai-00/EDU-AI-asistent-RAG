# EDU-AI — operations on Linux

Start with [Clean installation](CLEAN_INSTALL.md) for a new Ubuntu host.
For an existing installation, check the [starting release](releases/R237.md)
and verify the backup and installation layout before updating.
The wizard keeps the source, configuration and state in separate directories.

## Checking the running stack

For the default layout:

```bash
SRC=$HOME/edu-ai/src
CFG=$HOME/edu-ai/config
STATE=$HOME/edu-ai/state
PROJECT=edu_ai
cd "$SRC"
python3 scripts/smoke.py --source-root "$SRC" --config-dir "$CFG" --state-dir "$STATE" --project "$PROJECT"
python3 scripts/db_roles.py verify --container edu_ai_postgres
docker compose --project-directory "$SRC" --env-file "$CFG/.env" -f "$SRC/docker-compose.yml" -p "$PROJECT" ps
```

Require roles `MATCH`, a smoke without FAIL and the expected running services. A
disabled optional Cloudflare or a chat waiting for a school have an explicit
status. The smoke is a free functional check; it does not replace an ingest, a
regression on your own corpus or a restore test.

## School and provider

A new configuration allows selecting an active school in `/chat/`. The user selects
it in the browser; no additional SQL or terminal command is needed. A school change
clears the conversation and the domains. The selection is neither authentication
nor a role assignment. A fixed installation may have `CHAT_LEGAL_ENTITY`; the
wizard keeps an existing configuration.

The provider and its key are managed by Bifrost. Its UI and admin API need the
admin login (`BIFROST_ADMIN_USERNAME` / `BIFROST_ADMIN_PASSWORD` in the config
`.env`); bootstrap places `bifrost/config.json` (the login from those variables,
inference without auth for the internal callers) into `bifrost_data` and restarts
Bifrost when it changes. Change the login in the `.env` and recreate the container
(`… up -d bifrost`, see [CLEAN_INSTALL.md](CLEAN_INSTALL.md); a restart keeps the old
values); keep
"Enforce Virtual Keys on Inference" and "Allow Direct API Keys" off (see
[CLEAN_INSTALL.md](CLEAN_INSTALL.md)). A switch saved in the UI is kept over
`config.json`; reinstalling or restarting does not reset it. An in-place upgrade of an installation
running Bifrost v1.x is not supported (the v2 database migration is one-way): install
cleanly and enter the provider key again. Within v2, newer releases migrate Bifrost's own
database one way too (v2.3.1 adds non-reversible columns): after an update, a return to an
older Bifrost image needs the `bifrost_data` backup. Restrict administration access;
do not put keys into Git or into public reports. A paid verification needs its own
scope, test inputs and a recorded result.

## QA export

The exporter is the Langflow flow `langflow_flows/ingestion/EDU_AI_EXPORT_QA_PACK.json` (alias `edu-ai-export-qa-pack`).
The tools and interfaces are in [scripts/README.md](../scripts/README.md),
[tools/README.md](../tools/README.md) and the [test index](../tests/README.md).
The SQLite export contains QA data; it is a private output of the specific
installation. The [QA audit](integrations/offline-qa-rules.md) describes the
transferred rules and the gaps for mobile offline operation. The FTS index alone
does not document parity.

## Moving the application data to a new installation

Use this procedure for a registered source and an empty target with the
same release and schema. For an R228 backup, restore into a separate R228
installation, verify the restored data and then follow [R228 to R237](#r228-to-r237).
For an unregistered source, check [B216 eligibility](#database-migrations-from-217-on-an-installation-with-data)
before planning a transfer.

Compare the schema dumps from both databases using
`pg_dump --schema-only --no-owner --no-privileges -n edu_ai -T edu_ai.schema_migration`.
Ignore the random keys on the `\restrict` and `\unrestrict` lines. Stop if
the schemas differ. Check the registry separately against the matching
release manifest.

Only the application data moves. The new installation keeps its own
database roles, grants, secrets and Langflow database. The repository
supplies the flows. Configure the provider separately in Bifrost.

1. On the source host, a data-only dump (read-only there):
   `docker exec edu_ai_postgres sh -c 'pg_dump -U "$POSTGRES_USER" -d edu_ai --data-only -n edu_ai -Fc' > edu_ai_data.dump`.
   The warning about a foreign-key cycle on `legal_entity` is expected.
2. On the target, stop the services that write: `… stop edu_ai_api edu_ai_search edu_ai edu_ai_web_chat edu_ai_qa_admin`.
3. In ONE transaction, as the database superuser of the target container: `TRUNCATE`
   every table of schema `edu_ai` (`RESTART IDENTITY CASCADE`), then load the SQL that
   `pg_restore --data-only --disable-triggers` produces from the dump. A failure leaves
   the target unchanged. The source registry and settings travel with the
   data. Never drop a registry to resolve a checksum difference.
4. Compare the row counts of every table with the source.
5. Run `python3 scripts/setup.py install` with the original layout to bring
   the services back and verify the installation. Step 4b uses the highest
   manifest in that checkout.

Treat dumps as sensitive. Keep them outside Git and shared storage.
Remove temporary transfer copies after verification and retain the
verified backup according to the installation's backup policy.

## Backup, restore and source change

A backup must include both databases, the roles, the external config including
keys, the necessary bind mounts and named volumes, the source and the image
identity. It contains secrets; protect it and verify the SHA-256 as well as an
actual restore on your own isolated copy. A file change or a large object added
after the backup must disappear after the restore. Start the applications only
after checking the roles, data, keys, files and the correct images.

[`tools/lab/`](../tools/lab/README.md) contains older lab helpers.
[`tools/lab/cycle/`](../tools/lab/cycle/README.md) is a driver with strict owner
gates for a single layout. Use the wizard for an existing installation.
It verifies the checkout, project, mounts and external configuration before
resuming. Use the same layout arguments as on the original install.

### R228 to R237

Use this path for a registered R228 installation created by the wizard.
Verify a restorable backup first. Keep the existing configuration, state,
checkout path and running database. The commands below assume the default
layout. For a custom layout, pass the original `--config-dir`, `--state-dir`
and `--project` to both wizard commands.

**Select the source.** In the original checkout, record the installed
commit with `git rev-parse HEAD`. Check that `git status --short` is empty.
The following example selects the published R237 code revision even if the
checkout currently has a detached HEAD.

```bash
git fetch origin main
git checkout --detach 6c6ef23d091feb484cc73cda0165da724f84eb6b
```

**Before updating**, run the read-only checks from the R237 checkout.

```bash
git rev-parse HEAD
git status --short
python3 scripts/setup.py plan
python3 scripts/migrate.py plan --container edu_ai_postgres --release R237
```

The wizard checks the installation layout. The migration plan separately
checks the registry, schema and files. Expect `pending: 9` for R228 with
migrations 229–237 in order. Resolve any refusal or unexpected starting
state before continuing. For checksum drift, see [Trial builds](releases/R237.md#trial-builds).

**Apply the update** through the wizard.

```bash
python3 scripts/setup.py install
```

Bootstrap rebuilds service images when their tracked build inputs change.
It uses a source fingerprint to detect changes and keeps the previous
image under a `-prev` tag. A base image update alone requires an explicit
rebuild. Bootstrap imports missing Langflow aliases and keeps existing
flows. Changes to service mounts can prevent the wizard from resuming
(`RESUME_STACK_OTHER_LAYOUT`).

**Verify the result** after the wizard reports `BACKEND_READY: yes`, a
passing smoke test and `DB_CONTRACT: MATCH`.

```bash
python3 scripts/migrate.py status --container edu_ai_postgres --release R237
```

Require exit code zero, `pending: 0`, `schema fingerprint: matches` and
`registry definition: v1 ok`. The fingerprint covers the schema only.
Compare content counts and check the [R237 settings and vocabulary](releases/R237.md#settings-and-existing-vocabulary)
against the prior configuration. Repeat representative searches and inspect
the answers, suggestions and sources.

### Database migrations from 217 on (an installation with data)

Bootstrap step 4b selects the highest numbered manifest in the checkout.
Standalone `status` and `plan` need an explicit `--release` when several
manifests exist. Use the release matching the target checkout.

The runner treats a database as containing content when any of
`document_metadata`, `qa_entries` or `question_answer_log` has rows.

| Database state | Action taken by bootstrap |
|---|---|
| New database without content or a registry | `init` verifies the clean B216 baseline and registers it. |
| Content exists but there is no registry | `adopt` verifies the B216 schema and registers the existing installation once. It records the configuration fingerprint and retains local data. |
| Registry already present | The runner checks migration order, file checksums and the schema against the manifest before applying pending migrations. |

For a database **with content and no registry**, run this read-only eligibility check.

```bash
python3 scripts/migrate.py adopt --check --container edu_ai_postgres
```

If the check fails, stop and investigate the schema or registry difference.
A database that already has the schema change from 228 cannot be adopted as
B216. After a successful check, let `setup.py install` perform the takeover
and update. Do not run `init`, `adopt` or `apply` by hand on an installation.

Before applying pending migrations, the runner creates a local database
dump in `<state>/db_migration_dumps/` and checks that the archive can be
read. Each file and its registry entry commit together. A failure can leave
earlier files committed. Check `status` with the target release before
retrying. Changing the Git checkout alone cannot undo committed database
changes.

Keep dumps private and outside Git. Remove temporary copies after
verification under the installation's backup policy. Migrations do not
re-ingest content. R237 does not require re-indexing for the new synonyms.

If an update changes only the nginx configuration, validate it and reload
nginx separately. The wizard does not reload a running proxy for a
configuration-only change.

```bash
docker exec edu_ai_nginx nginx -t && docker exec edu_ai_nginx nginx -s reload
```

A change of `Dockerfile.postgres` within one PostgreSQL major version (e.g. 16.3 → 16.15,
pgvector 0.7.4 → 0.8.7, pg_search 0.25.1 → 0.25.11) rebuilds the postgres image and recreates
the container on the same data volume; a minor version needs no dump. The extensions
keep their old catalog version until `ALTER EXTENSION … UPDATE`; bootstrap runs it for
`vector` and `pg_search` (step 8b) only after a passing smoke test, and only when the
image has a newer version. The same transaction sets the role contract's privileges
on the extension schemas again: the functions an update adds would otherwise be
executable by PUBLIC, and the roles check would report it. It is one-way: from then
on, a return to the previous image (`<image>-prev`) needs a backup restore. With
`--skip-smoke` or a failed run it is skipped; run the installation again rather than
a bare `ALTER EXTENSION` by hand. Until step 8b has run, `db_roles.py reapply` and
`adopt` refuse with "baseline mismatch: extensions" (they expect the versions in
`postgres/role_contract/matrix.json`), so finish the installation before a reapply.
The smoke test and step 8b run a BM25 and vector query as `edu_ai_search`. Search
works before and after (lab, 2026-10-18).

### A new PostgreSQL major version

The wizard (`POSTGRES_MAJOR_CHANGED`) and bootstrap's preflight refuse when the
postgres data volume holds another major version than `Dockerfile.postgres` (e.g. 16
data, an 18 image): postgres cannot start on it, and nothing is changed. The data
moves through a dump and a clean database:

1. With the previous commit still checked out and running, make a full backup (see
   below) and the data-only dump of step 1 in
   [Moving the application data](#moving-the-application-data-to-a-new-installation).
2. Stop the stack with `… stop` (not `down`: the wizard continues an installation
   only while its containers exist), then remove only the postgres container and the
   data volume the refusal names: `docker rm edu_ai_postgres` and
   `docker volume rm <project>_postgres_data`. The other containers and volumes
   (Bifrost, pgAdmin, uploads) stay.
3. Check out the new commit and run `python3 scripts/setup.py install`: a clean
   database on the new version, with the roles and the flows from the repository.
   Langflow's own database is not carried over, so the API key in the `.env` belongs
   to the old one: bootstrap stops at "could not be verified (HTTP 403)" without
   changing anything. Replace it with
   `python3 scripts/create_api_key.py --url <the Langflow URL bootstrap printed> --force --no-input`
   and run the installation again.
4. Load the data with steps 2–5 of the same section. When comparing the schemas,
   `pg_dump` 18 adds `SET transaction_timeout = 0;`; that line is not a difference.

PostgreSQL 18 images declare `VOLUME /var/lib/postgresql`. The data stay in the named
volume at `/var/lib/postgresql/data` (`PGDATA` in `Dockerfile.postgres`); the
container also gets an empty anonymous volume, which is not the data.

A release records the exact commit, images, tests and limitations. An old PASS for
a different commit does not replace a new clean run. See [RELEASING.md](RELEASING.md).

See [R237 verification scope](releases/R237.md#verification-scope) and the
[historical source record](releases/public-source.md).
QA exact can work without a provider key; generated answers and embeddings need Bifrost.
