# Makefile for Kubo Care (Elderly Mobile App)
# Supports development, testing (iOS/Android), analysis, and hardened release builds.

FLUTTER ?= flutter
DART ?= dart

API_URL ?=
LOCAL_API_URL ?= http://localhost:8080/api/v1
ENV ?= dev
FLAVOR ?= prod
TELEMETRY_URL ?=
TELEMETRY_KEY ?=
TELEMETRY_SALT ?=
INACTIVITY_TIMEOUT_MINUTES ?= 15
SYMBOLS_DIR ?= build/symbols

# Resolve flavor-appropriate HTTPS API URL unless API_URL is explicitly overridden
ifeq ($(strip $(API_URL)),)
  ifeq ($(FLAVOR),uat)
    RELEASE_API_URL := https://uat-api.kubonorth.com/api/v1
  else
    RELEASE_API_URL := https://api.kubonorth.com/api/v1
  endif
else
  RELEASE_API_URL := $(API_URL)
endif

.PHONY: all help run run-prod test test-unit test-ios test-android analyze format clean get build-aab build-ipa build-apk build-ios

all: help

help:
	@echo "Kubo Care Mobile App Development & Release Commands"
	@echo "---------------------------------------------------"
	@echo "make run            - Run dev flavor in debug mode with mock data providers"
	@echo "make run-prod       - Run prod flavor connected to live microservices"
	@echo "make test           - Run all unit, widget, and integration tests"
	@echo "make test-ios       - Run iOS-specific widget tests"
	@echo "make test-android   - Run Android-specific widget tests"
	@echo "make analyze        - Run flutter analyze"
	@echo "make format         - Format all Dart source files"
	@echo "make clean          - Clean build cache and transient files"
	@echo "make get            - Fetch pub dependencies"
	@echo "make build-aab      - Build signed & obfuscated Android App Bundle (.aab)"
	@echo "make build-ipa      - Build signed & obfuscated iOS release archive (.ipa)"
	@echo "make build-apk      - Build obfuscated Android release APK"
	@echo "make build-ios      - Build obfuscated iOS release bundle (no codesign)"

get:
	$(FLUTTER) pub get

run:
	$(FLUTTER) run \
		--flavor dev \
		--dart-define=USE_MOCK_DATA=true \
		--dart-define=ALLOW_DEV_TOOLS=true \
		--dart-define=API_BASE_URL=$(LOCAL_API_URL) \
		--dart-define=ENVIRONMENT=$(ENV)

run-prod:
	$(FLUTTER) run \
		--flavor prod \
		--dart-define=USE_MOCK_DATA=false \
		--dart-define=ALLOW_DEV_TOOLS=false \
		--dart-define=API_BASE_URL=$(RELEASE_API_URL) \
		--dart-define=ENVIRONMENT=prod

test:
	$(FLUTTER) test

test-unit:
	$(FLUTTER) test test/unit/

test-ios:
	$(FLUTTER) test test/platform/ios_demo_login_test.dart test/platform/ios_family_portal_test.dart test/platform/ios_story_modal_test.dart test/widget/

test-android:
	$(FLUTTER) test test/platform/android_demo_login_test.dart test/platform/android_family_portal_test.dart test/widget/

analyze:
	$(FLUTTER) analyze

format:
	$(DART) format lib test

clean:
	$(FLUTTER) clean
	rm -rf .dart_tool build

build-aab:
	$(FLUTTER) build appbundle --release \
		--flavor $(FLAVOR) \
		--obfuscate \
		--split-debug-info=$(SYMBOLS_DIR)/android-$(FLAVOR) \
		--dart-define=USE_MOCK_DATA=false \
		--dart-define=ALLOW_DEV_TOOLS=false \
		--dart-define=ENVIRONMENT=$(FLAVOR) \
		--dart-define=API_BASE_URL=$(RELEASE_API_URL) \
		--dart-define=TELEMETRY_INGESTION_URL=$(TELEMETRY_URL) \
		--dart-define=TELEMETRY_APP_KEY=$(TELEMETRY_KEY) \
		--dart-define=TELEMETRY_PRIVACY_SALT=$(TELEMETRY_SALT) \
		--dart-define=INACTIVITY_TIMEOUT_MINUTES=$(INACTIVITY_TIMEOUT_MINUTES)

build-ipa:
	$(FLUTTER) build ipa --release \
		--flavor $(FLAVOR) \
		--obfuscate \
		--split-debug-info=$(SYMBOLS_DIR)/ios-$(FLAVOR) \
		--dart-define=USE_MOCK_DATA=false \
		--dart-define=ALLOW_DEV_TOOLS=false \
		--dart-define=ENVIRONMENT=$(FLAVOR) \
		--dart-define=API_BASE_URL=$(RELEASE_API_URL) \
		--dart-define=TELEMETRY_INGESTION_URL=$(TELEMETRY_URL) \
		--dart-define=TELEMETRY_APP_KEY=$(TELEMETRY_KEY) \
		--dart-define=TELEMETRY_PRIVACY_SALT=$(TELEMETRY_SALT) \
		--dart-define=INACTIVITY_TIMEOUT_MINUTES=$(INACTIVITY_TIMEOUT_MINUTES)

build-apk:
	$(FLUTTER) build apk --release \
		--flavor $(FLAVOR) \
		--obfuscate \
		--split-debug-info=$(SYMBOLS_DIR)/android-$(FLAVOR) \
		--dart-define=USE_MOCK_DATA=false \
		--dart-define=ALLOW_DEV_TOOLS=false \
		--dart-define=ENVIRONMENT=$(FLAVOR) \
		--dart-define=API_BASE_URL=$(RELEASE_API_URL)

build-ios:
	$(FLUTTER) build ios --release --no-codesign \
		--flavor $(FLAVOR) \
		--obfuscate \
		--split-debug-info=$(SYMBOLS_DIR)/ios-$(FLAVOR) \
		--dart-define=USE_MOCK_DATA=false \
		--dart-define=ALLOW_DEV_TOOLS=false \
		--dart-define=ENVIRONMENT=$(FLAVOR) \
		--dart-define=API_BASE_URL=$(RELEASE_API_URL)
