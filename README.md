# Compliance-Framework Infrastructure Example

This project helps setting up infrastructure for local development.

It could be considered an example deployment as opposed to actually part of the working code.

These are the components that it sets-up:

- Configuration Service: This acts as the API and is the "brain" of the system

- Assessment Runtime: This is what interacts with the subjects of the assessment and gathers information in order to report back to the configuration service

- Plugin Registry: Whence the provider binaries are retrieved

Once the quickstart has been followed, there will be:

- A running instance of CF using `kind` and scanning on an Azure subscription (this must be setup externally)

- A check via ssh of an arbitary command's exit status

# Quickstart

## Set environment values

First step, is to set the environment values for the pieces you'll use.

Copy the .env.example file to a .env file and fill out the field you are interested in.

### Getting Started

Run this:

```shell
make demo-up-free
```

and follow instructions.

## Free Demo Quickstart and Troubleshooting

### Step-by-step to run the free stack

```shell
# 1) Ensure Docker Desktop is running
open -a Docker

# 2) Use Docker Compose explicitly
export COMPOSE_COMMAND="docker compose"

# 3) Avoid parallel build tag races on some macOS setups
export COMPOSE_PARALLEL_LIMIT=1

# 4) Bring up the free demo services (UI, API, Postgres, demo agents)
make compose-up-free

# 5) Load demo data, dashboards, and create an admin user
make demo-up-load
```

Verify connectivity:

```shell
# UI should respond 200
curl -I http://localhost:8000

# API readiness should be OK
curl http://localhost:8080/api/health/ready
```

Login credentials:

- Username: `admin@example.com`
- Password: `password`

### Issues encountered and resolutions

- Error: `Makefile:20: .env: No such file or directory`
  - Cause: `.env` was included unconditionally
  - Resolution: Makefile now uses `-include .env` so the file is optional. You can also run `make init-env` or copy `local-dev/.env.example` to `.env`.

- Error: `Docker should be running ...`
  - Cause: Docker daemon not started
  - Resolution: Start Docker Desktop: `open -a Docker`, wait for it to become ready, then re-run the command.

- Error during build: `failed to solve: image ... already exists`
  - Cause: Parallel image builds can intermittently conflict on tag unpack on some setups
  - Resolution: Serialize builds by setting `COMPOSE_PARALLEL_LIMIT=1` before running `make compose-up-free`.

- API health endpoint confusion
  - Note: The API readiness endpoint is `http://localhost:8080/api/health/ready`. Requests to `/health` or `/version` root paths return 404.

- Warnings like `failed to sync logger ... /dev/stderr: invalid argument`
  - Cause: Zap logger syncing to container stderr can emit benign warnings in some environments
  - Resolution: These do not affect demo functionality and can be ignored locally.

### Suggestions to improve onboarding

- Default optional env include in Makefile
  - Keep `-include .env` to avoid hard failure when the file is missing.

- Single bootstrap target
  - Add a `demo-up-free-all` target that runs Docker readiness checks, sets `COMPOSE_COMMAND`, enforces `COMPOSE_PARALLEL_LIMIT=1`, then executes `compose-up-free` and `demo-up-load`.

- Explicit health checks in README
  - Document `http://localhost:8000` for UI and `http://localhost:8080/api/health/ready` for API, plus default credentials.

- Clear guidance on environment sourcing
  - When credentials are generated (AWS/Azure flows), include the exact `source <(grep '^[A-Z_]' .env | sed 's/^/export /')` command and when it’s needed vs. free demo.

### Running Only Data Stores

There are cases where some services need to be excluded as you will work on them locally.

For example, when working on the Configuration API locally, you need postgres, but will run the API
using `go run main.go`.

In such cases you can selectively run the services you need, after starting up the common ones.

```shell
# Run only the common external services
make common-only-restart
```

### Running agent daemons

This repository also contains examples of running agents in the `demo-agents` folder.

You can include these when running locally to populate the API and Data stores.

```shell
# Running the demo agent daemons plugin
make agents-only-restart
```

## Access Postgres DB

Assuming you are using the default settings for the demo, accessing the db can be done with:

`make access_db`
