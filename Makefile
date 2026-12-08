SHELL := /bin/bash
.DEFAULT_GOAL := help

IOS_PROJECT := ios/OrvexRN.xcodeproj
IOS_WORKSPACE := ios/OrvexRN.xcworkspace
IOS_SCHEME := OrvexRN
BUNDLE_ID_PROD := dev.orvex.orvex.rn
BUNDLE_ID_TEST := dev.orvex.orvex.rn.test
BUNDLE_ID := $(BUNDLE_ID_PROD)
DERIVED_DATA := build/DerivedData

.PHONY: help install-deps vlckit whisper llama libtorrent mobilevlc ios-deps lint typecheck test knowledge-build knowledge-check check disk-check build-ios-simulator build-ios-production test-ios-ui install-device install-device-fast install-device-release resign-lan

help:
	@printf '%s\n' \
	  'make install-deps          Install locked JavaScript dependencies' \
	  'make vlckit                Prepare and verify local VLCKit 4.x xcframework' \
	  'make whisper               Prepare and verify local whisper.cpp xcframework' \
	  'make llama                 Prepare and verify local llama.cpp xcframework' \
	  'make libtorrent            Prepare and verify local libtorrent xcframework' \
	  'make mobilevlc             Prepare and verify local MobileVLCKit 3.7.5 xcframework' \
	  'make ios-deps              Prepare VLCKit, WhisperCpp, LlamaCpp, LibTorrent, and install iOS pods/codegen' \
	  'make lint                  Run ESLint' \
	  'make typecheck             Run the TypeScript compiler' \
	  'make test                  Run full Jest suite (--runInBand --forceExit)' \
	  'make knowledge-build       Generate docs/INDEX.md and deterministic JSON fact inventories' \
	  'make knowledge-check       Verify knowledge manifest, references, and generated artifacts (read-only)' \
	  'make check                 Run typecheck, lint, full Jest suite, knowledge-check, and git diff --check' \
	  'make disk-check            Check free disk space against BUILD_ARTIFACTS.md thresholds (45G warn / 35G block)' \
	  'make build-ios-simulator   Build Test configuration for the installed iOS Simulator SDK' \
	  'make build-ios-production Build Production configuration for the installed iOS Simulator SDK' \
	  'make test-ios-ui           Run simulator UI tests in Test configuration' \
	  'make install-device DEVICE=<udid>       Prepare pods, sign, and install Test without launching' \
	  'make install-device-fast [DEVICE=<udid>]  Fast build & overwrite-install Test (dev.orvex.orvex.rn.test) to connected physical devices' \
	  'make install-device-release [DEVICE=<udid>]  Build Release and overwrite-install Orvex Production (dev.orvex.orvex.rn) without launching' \
	  'make resign-lan                          Run LAN 7-day fast resign script for cached snapshots'

install-deps:
	npm ci

vlckit:
	./scripts/bootstrap-vlckit.sh

whisper:
	./scripts/bootstrap-whisper.sh

llama:
	./scripts/bootstrap-llama.sh

libtorrent:
	./scripts/bootstrap-libtorrent.sh

mobilevlc:
	./scripts/bootstrap-mobilevlckit.sh

ios-deps: vlckit whisper llama libtorrent
	pod install --project-directory=ios --silent

lint:
	npm run lint

typecheck:
	npm run typecheck

test:
	npm test -- --runInBand --forceExit

knowledge-build:
	npm run knowledge:build

knowledge-check:
	npm run knowledge:check

check: typecheck lint test knowledge-check
	git diff --check

disk-check:
	@avail_kb=$$(df -k . | awk 'NR==2 {print $$4}'); \
	avail_gb=$$((avail_kb / 1024 / 1024)); \
	printf 'Free disk space: %s GiB\n' "$$avail_gb"; \
	if [ "$$avail_gb" -lt 35 ]; then \
	  echo 'Error: Free disk space below 35 GiB block threshold (see docs/BUILD_ARTIFACTS.md).' >&2; exit 2; \
	elif [ "$$avail_gb" -lt 45 ]; then \
	  echo 'Warning: Free disk space below 45 GiB warning threshold (see docs/BUILD_ARTIFACTS.md).' >&2; \
	fi

# Whisper/Llama/LibTorrent ship iphoneos arm64 device slices only (device-first acceptance baseline).
build-ios-simulator: disk-check ios-deps
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	  -destination 'generic/platform=iOS Simulator' -derivedDataPath $(DERIVED_DATA) \
	  CODE_SIGNING_ALLOWED=NO build

build-ios-production: disk-check ios-deps
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Production -configuration Release \
	  -destination 'generic/platform=iOS Simulator' -derivedDataPath $(DERIVED_DATA) \
	  CODE_SIGNING_ALLOWED=NO build

test-ios-ui: disk-check ios-deps
	xcodebuild test -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	  -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath $(DERIVED_DATA) \
	  CODE_SIGNING_ALLOWED=NO

install-device: disk-check ios-deps
	@test -n "$(DEVICE)" || (echo 'Set DEVICE to a paired iPhone/iPad UDID (see xcrun devicectl list devices).' >&2; exit 2)
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	  -destination 'id=$(DEVICE)' -derivedDataPath $(DERIVED_DATA) \
	  -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' \
	  PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID_TEST) build
	xcrun devicectl device install app --device '$(DEVICE)' \
	  $(DERIVED_DATA)/Build/Products/Test-iphoneos/OrvexRN.app
	./scripts/resign-lan.sh --save-snapshot test $(DERIVED_DATA)/Build/Products/Test-iphoneos/OrvexRN.app

install-device-fast: disk-check
	@test -d ios/Pods -a -d local_pods/VLCKit/VLCKit.xcframework -a -d local_pods/WhisperCpp/whisper.xcframework -a -d local_pods/LlamaCpp/llama.xcframework -a -d local_pods/LibTorrent/orvex_libtorrent.xcframework || $(MAKE) ios-deps
	@targets="$(DEVICE)"; \
	if [ -z "$$targets" ]; then \
	  targets=$$(xcrun devicectl list devices | awk '/physical/ && !/unavailable/ && /(connected|available)/ {for (i=1; i<=NF; i++) if ($$i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$$/) print $$i}'); \
	fi; \
	test -n "$$targets" || (echo 'No connected/available physical iOS device found and DEVICE is unset.' >&2; exit 2); \
	primary=$$(printf '%s\n' "$$targets" | head -n 1); \
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	  -destination "id=$$primary" -derivedDataPath $(DERIVED_DATA) \
	  -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' \
	  PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID_TEST) build || exit $$?; \
	for udid in $$targets; do \
	  if ! security cms -D -i $(DERIVED_DATA)/Build/Products/Test-iphoneos/OrvexRN.app/embedded.mobileprovision 2>/dev/null | grep -q "$$udid"; then \
	    xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	      -destination "id=$$udid" -derivedDataPath $(DERIVED_DATA) \
	      -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' \
	      PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID_TEST) build || exit $$?; \
	  fi; \
	done; \
	./scripts/resign-lan.sh --save-snapshot test $(DERIVED_DATA)/Build/Products/Test-iphoneos/OrvexRN.app || exit $$?; \
	failed=0; \
	for udid in $$targets; do \
	  printf 'Installing OrvexRN-Test to %s...\n' "$$udid"; \
	  xcrun devicectl device install app --device "$$udid" \
	    $(DERIVED_DATA)/Build/Products/Test-iphoneos/OrvexRN.app || failed=1; \
	done; \
	exit $$failed

install-device-release: disk-check
	@test -d ios/Pods -a -d local_pods/VLCKit/VLCKit.xcframework -a -d local_pods/WhisperCpp/whisper.xcframework -a -d local_pods/LlamaCpp/llama.xcframework -a -d local_pods/LibTorrent/orvex_libtorrent.xcframework || $(MAKE) ios-deps
	@targets="$(DEVICE)"; \
	if [ -z "$$targets" ]; then \
	  targets=$$(xcrun devicectl list devices | awk '/physical/ && !/unavailable/ && /(connected|available)/ {for (i=1; i<=NF; i++) if ($$i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$$/) print $$i}'); \
	fi; \
	test -n "$$targets" || (echo 'No connected/available physical iOS device found and DEVICE is unset.' >&2; exit 2); \
	primary=$$(printf '%s\n' "$$targets" | head -n 1); \
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Production -configuration Release \
	  -destination "id=$$primary" -derivedDataPath $(DERIVED_DATA) \
	  -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' \
	  PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID_PROD) build || exit $$?; \
	for udid in $$targets; do \
	  if ! security cms -D -i $(DERIVED_DATA)/Build/Products/Release-iphoneos/OrvexRN.app/embedded.mobileprovision 2>/dev/null | grep -q "$$udid"; then \
	    xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Production -configuration Release \
	      -destination "id=$$udid" -derivedDataPath $(DERIVED_DATA) \
	      -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' \
	      PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID_PROD) build || exit $$?; \
	  fi; \
	done; \
	./scripts/resign-lan.sh --save-snapshot prod $(DERIVED_DATA)/Build/Products/Release-iphoneos/OrvexRN.app || exit $$?; \
	failed=0; \
	for udid in $$targets; do \
	  printf 'Installing Orvex Release to %s...\n' "$$udid"; \
	  xcrun devicectl device install app --device "$$udid" \
	    $(DERIVED_DATA)/Build/Products/Release-iphoneos/OrvexRN.app || failed=1; \
	done; \
	exit $$failed

resign-lan:
	./scripts/resign-lan.sh
