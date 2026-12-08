NAME := Browser Profile Splitter
BUILT := .build/release
APP := dist/$(NAME).app
PROGRAMS := $(APP)/Contents/MacOS
HELPERS := $(APP)/Contents/Helpers
RESOURCES := $(APP)/Contents/Resources
FRAMEWORKS := $(APP)/Contents/Frameworks
SPARKLE := .build/artifacts/sparkle/Sparkle
SPARKLE_COPY := $(FRAMEWORKS)/Sparkle.framework
APPCAST := dist/appcast
UPLOADED := dist/uploaded
DOWNLOAD_PREFIX = https://github.com/natemate90/browser-profile-splitter/releases/download/v$(VERSION)/
PLIST := $(APP)/Contents/Info.plist
ICON := packaging/AppIcon.icns
STAGE := dist/disk-image
VERSION = $(shell "$(BUILT)/psplit" --version | cut -d ' ' -f 2)
IMAGE = Browser-Profile-Splitter-$(VERSION).dmg
COMMAND_LINE_TOOLS := /Library/Developer/CommandLineTools
TEST_FRAMEWORKS := $(COMMAND_LINE_TOOLS)/Library/Developer/Frameworks
TEST_LIBRARIES := $(COMMAND_LINE_TOOLS)/Library/Developer/usr/lib
ACTIVE_DEVELOPER_FOLDER := $(shell xcode-select -p)
ifeq ($(ACTIVE_DEVELOPER_FOLDER),$(COMMAND_LINE_TOOLS))
TEST_FLAGS := -Xswiftc -F -Xswiftc $(TEST_FRAMEWORKS) -Xlinker -F -Xlinker $(TEST_FRAMEWORKS) -Xlinker -rpath -Xlinker $(TEST_FRAMEWORKS) -Xlinker -rpath -Xlinker $(TEST_LIBRARIES)
endif
INSTALLED_APP := /Applications/$(NAME).app
SIGN_IDENTITY ?= -
ifeq ($(SIGN_IDENTITY),-)
SIGN_FLAGS := --sign -
else
SIGN_FLAGS := --sign "$(SIGN_IDENTITY)" --options runtime --timestamp
endif

.PHONY: build test lint app dmg notarized-dmg appcast release walkthrough

build:
	swift build -c release

test:
	swift test $(TEST_FLAGS)

lint:
	swift test $(TEST_FLAGS) --filter RepositoryRulesTests

app: build
	test -n "$(VERSION)"
	rm -rf "$(APP)"
	mkdir -p "$(PROGRAMS)" "$(HELPERS)" "$(RESOURCES)" "$(FRAMEWORKS)"
	cp "$(BUILT)/SplitterApp" "$(PROGRAMS)/$(NAME)"
	cp "$(BUILT)/psplit" "$(BUILT)/Launcher" "$(BUILT)/LinkRouter" "$(HELPERS)/"
	ditto "$(SPARKLE)/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$(SPARKLE_COPY)"
	rm -rf "$(SPARKLE_COPY)/XPCServices" "$(SPARKLE_COPY)/Versions/B/XPCServices"
	cp "$(SPARKLE)/LICENSE" "$(RESOURCES)/Sparkle-LICENSE.txt"
	cp packaging/Info.plist "$(PLIST)"
	plutil -replace CFBundleShortVersionString -string "$(VERSION)" "$(PLIST)"
	plutil -replace CFBundleVersion -string "$(VERSION)" "$(PLIST)"
	if [ -f "$(ICON)" ]; then cp "$(ICON)" "$(RESOURCES)/AppIcon.icns"; fi
	if [ -f "$(ICON)" ]; then plutil -insert CFBundleIconFile -string AppIcon "$(PLIST)"; fi
	codesign --force $(SIGN_FLAGS) "$(SPARKLE_COPY)/Versions/B/Autoupdate" "$(SPARKLE_COPY)/Versions/B/Updater.app"
	codesign --force $(SIGN_FLAGS) "$(SPARKLE_COPY)"
	codesign --force $(SIGN_FLAGS) "$(HELPERS)/psplit" "$(HELPERS)/Launcher" "$(HELPERS)/LinkRouter"
	codesign --force $(SIGN_FLAGS) "$(APP)"
	codesign --verify --deep --strict "$(APP)"

dmg: app
	rm -rf "$(STAGE)" "dist/$(IMAGE)" "dist/$(IMAGE).sha256"
	mkdir -p "$(STAGE)"
	cp -R "$(APP)" "$(STAGE)/"
	ln -s /Applications "$(STAGE)/Applications"
	hdiutil create -volname "$(NAME)" -srcfolder "$(STAGE)" -format UDZO "dist/$(IMAGE)"
	rm -rf "$(STAGE)"
	cd dist && shasum -a 256 "$(IMAGE)" > "$(IMAGE).sha256"

notarized-dmg: dmg
	test "$(SIGN_IDENTITY)" != "-"
	test -n "$(NOTARY_PROFILE)"
	codesign --sign "$(SIGN_IDENTITY)" --timestamp "dist/$(IMAGE)"
	xcrun notarytool submit "dist/$(IMAGE)" --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "dist/$(IMAGE)"
	spctl --assess --type open --context context:primary-signature -v "dist/$(IMAGE)"
	cd dist && shasum -a 256 "$(IMAGE)" > "$(IMAGE).sha256"

appcast:
	xcrun stapler validate "dist/$(IMAGE)"
	rm -rf "$(APPCAST)"
	mkdir -p "$(APPCAST)"
	cp "dist/$(IMAGE)" "$(APPCAST)/"
	"$(SPARKLE)/bin/generate_appcast" --download-url-prefix "$(DOWNLOAD_PREFIX)" "$(APPCAST)"
	"$(SPARKLE)/bin/sign_update" --verify "$(APPCAST)/appcast.xml"

release: build
	git diff --quiet HEAD
	git fetch --tags
	test "$$(git rev-parse HEAD)" = "$$(git rev-parse "v$(VERSION)^{commit}")"
	test "$$(gh release list --limit 1 --json tagName --jq '.[0].tagName')" = "v$(VERSION)"
	test -z "$$(gh release view "v$(VERSION)" --json assets --jq '.assets[] | select(.name == "appcast.xml") | .name')"
	$(MAKE) notarized-dmg
	$(MAKE) appcast
	gh release upload "v$(VERSION)" "dist/$(IMAGE)" "dist/$(IMAGE).sha256" --clobber
	gh release upload "v$(VERSION)" "$(APPCAST)/appcast.xml"
	rm -rf "$(UPLOADED)"
	gh release download "v$(VERSION)" --pattern "$(IMAGE)" --pattern appcast.xml --dir "$(UPLOADED)"
	cmp "dist/$(IMAGE)" "$(UPLOADED)/$(IMAGE)"
	cmp "$(APPCAST)/appcast.xml" "$(UPLOADED)/appcast.xml"
	gh release edit "v$(VERSION)" --latest

walkthrough: app
	rm -rf "$(INSTALLED_APP)"
	cp -R "$(APP)" "$(INSTALLED_APP)"
	"$(BUILT)/AppWalkthrough"
