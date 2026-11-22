SHELL := /bin/bash
.DEFAULT_GOAL := help

IOS_PROJECT := ios/OrvexRN.xcodeproj
IOS_WORKSPACE := ios/OrvexRN.xcworkspace
IOS_SCHEME := OrvexRN
BUNDLE_ID := dev.orvex.orvex.rn
DERIVED_DATA := build/DerivedData

.PHONY: help install-deps mobilevlc ios-deps lint typecheck build-ios-simulator build-ios-production test-ios-ui install-device

help:
	@printf '%s\n' \
	  'make install-deps          Install locked JavaScript dependencies' \
	  'make mobilevlc             Download and verify MobileVLCKit 3.7.5' \
	  'make ios-deps              Prepare VLC and install iOS pods/codegen' \
	  'make lint                  Run ESLint' \
	  'make typecheck             Run the TypeScript compiler' \
	  'make build-ios-simulator   Build Test configuration for the installed iOS Simulator SDK' \
	  'make build-ios-production Build Production configuration for the installed iOS Simulator SDK' \
	  'make test-ios-ui           Run simulator UI tests in Test configuration' \
	  'make install-device DEVICE=<udid>  Development-sign and install Test without launching'

install-deps:
	npm ci

mobilevlc:
	./scripts/bootstrap-mobilevlckit.sh

ios-deps: mobilevlc
	pod install --project-directory=ios --silent

lint:
	npm run lint

typecheck:
	npm run typecheck

build-ios-simulator: ios-deps
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	  -destination 'generic/platform=iOS Simulator' -derivedDataPath $(DERIVED_DATA) \
	  CODE_SIGNING_ALLOWED=NO build

build-ios-production: ios-deps
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Production -configuration Release \
	  -destination 'generic/platform=iOS Simulator' -derivedDataPath $(DERIVED_DATA) \
	  CODE_SIGNING_ALLOWED=NO build

test-ios-ui: ios-deps
	xcodebuild test -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	  -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath $(DERIVED_DATA) \
	  CODE_SIGNING_ALLOWED=NO

install-device: ios-deps
	@test -n "$(DEVICE)" || (echo 'Set DEVICE to a paired iPhone/iPad UDID (see xcrun devicectl list devices).' >&2; exit 2)
	xcodebuild -quiet -workspace $(IOS_WORKSPACE) -scheme OrvexRN-Test -configuration Test \
	  -destination 'id=$(DEVICE)' -derivedDataPath $(DERIVED_DATA) \
	  -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' \
	  PRODUCT_BUNDLE_IDENTIFIER=$(BUNDLE_ID) build
	xcrun devicectl device install app --device '$(DEVICE)' \
	  $(DERIVED_DATA)/Build/Products/Test-iphoneos/OrvexRN.app
