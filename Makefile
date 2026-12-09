# Entry points for developers and CI. Run `make help` for the list.
SHELL := bash
.DEFAULT_GOAL := help

IMAGE ?= posts-api:dev

.PHONY: help
help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

## --- Application ----------------------------------------------------------

.PHONY: install
install: ## Install dependencies (npm ci)
	npm ci

.PHONY: check
check: ## Lint, type-check and verify formatting
	npm run lint && npm run typecheck && npm run format:check

.PHONY: test-unit
test-unit: ## Run unit tests
	npm run test:unit

.PHONY: test-integration
test-integration: ## Run integration tests against MariaDB in Docker
	docker compose run --rm --build test

.PHONY: image
image: ## Build the container image ($(IMAGE))
	docker build -t $(IMAGE) .

.PHONY: scan
scan: image ## Scan the image for HIGH/CRITICAL vulnerabilities with Trivy
	docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:latest \
	  image --exit-code 1 --ignore-unfixed --severity HIGH,CRITICAL $(IMAGE)

.PHONY: up
up: ## Run the stack locally with Docker Compose (http://localhost:3000/posts)
	docker compose up --build api

.PHONY: chart-lint
chart-lint: ## Lint and render the Helm chart
	helm lint charts/posts-api -f charts/posts-api/values-local.yaml --strict
	helm template posts charts/posts-api -f charts/posts-api/values-local.yaml >/dev/null

## --- Local Kubernetes (kind) ----------------------------------------------

.PHONY: cluster
cluster: ## Create the 3-zone kind cluster with its add-ons
	./scripts/cluster-up.sh

.PHONY: deploy
deploy: ## Build the image and deploy it to the kind cluster
	./scripts/deploy.sh

.PHONY: smoke
smoke: ## Functional smoke tests through the gateway
	./scripts/test.sh smoke

.PHONY: load
load: ## k6 load test (RATE=100 DURATION=1m)
	./scripts/test.sh load

.PHONY: zone-failure
zone-failure: ## Take a zone down under load (MODE=drain|kill)
	./scripts/test.sh zone-failure

.PHONY: all
all: cluster deploy ## Create the cluster, deploy and run every test
	./scripts/test.sh all

.PHONY: down
down: ## Delete the kind cluster
	./scripts/cluster-down.sh
