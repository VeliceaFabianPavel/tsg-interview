# Everyday tasks for the whole repository. Each target says what it does;
# `make help` lists them.
#
# Needs Flutter (which includes Dart) on the PATH, and Node.js for the
# end-to-end tests.

FLUTTER ?= flutter
DART    ?= dart
WEB_BUILD := app/build/web

.DEFAULT_GOAL := help
.PHONY: help get analyze test test-server test-app web serve e2e screenshots manual docker clean

help: ## List the targets
	@grep -E '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-12s %s\n", $$1, $$2}'

get: ## Install the dependencies of the app, the server and the e2e tests
	cd app && $(FLUTTER) pub get
	cd server && $(DART) pub get
	cd e2e && npm ci

analyze: ## Static analysis of the app and the server
	cd app && $(FLUTTER) analyze
	cd server && $(DART) analyze --fatal-infos

test: test-server test-app ## Unit and widget tests of the server and the app

test-server: ## Server tests (API, sessions, passkeys, building blocks)
	cd server && $(DART) test

test-app: ## App tests (rules, parsing, storage, sessions, widgets)
	cd app && $(FLUTTER) test

web: ## Build the web app for the account server to serve
	cd app && $(FLUTTER) build web --release --csp --no-web-resources-cdn

serve: web ## Build the web app and run it with the account server on http://localhost:8787
	cd server && DISPATCH_WEB_ROOT=../$(WEB_BUILD) $(DART) run bin/server.dart

e2e: web ## Build the web app, then run the Playwright tests (desktop and phone)
	cd e2e && npm test

screenshots: web ## Build the web app, then capture the figures of the manual and README
	cd e2e && npm run screenshots

manual: ## Open the user manual on http://localhost:8000
	@echo "User manual: http://localhost:8000"
	cd docs/manual && python3 -m http.server 8000 --bind 127.0.0.1

docker: ## Build the account server's container image
	docker build -t dispatch-server server/

clean: ## Remove build output and test results
	cd app && $(FLUTTER) clean
	rm -rf server/.dart_tool e2e/test-results e2e/playwright-report e2e/.tmp
