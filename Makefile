NAME := Browser Profile Splitter
BUILT := .build/release
APP := dist/$(NAME).app
PROGRAMS := $(APP)/Contents/MacOS
HELPERS := $(APP)/Contents/Helpers
RESOURCES := $(APP)/Contents/Resources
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

.PHONY: build test lint app dmg walkthrough

build:
	swift build -c release

test:
	swift test $(TEST_FLAGS)

lint:
	swift test $(TEST_FLAGS) --filter RepositoryRulesTests

app: build
	test -n "$(VERSION)"
	rm -rf "$(APP)"
	mkdir -p "$(PROGRAMS)" "$(HELPERS)" "$(RESOURCES)"
	cp "$(BUILT)/SplitterApp" "$(PROGRAMS)/$(NAME)"
	cp "$(BUILT)/psplit" "$(BUILT)/Launcher" "$(BUILT)/LinkRouter" "$(HELPERS)/"
	cp packaging/Info.plist "$(PLIST)"
	plutil -replace CFBundleShortVersionString -string "$(VERSION)" "$(PLIST)"
	plutil -replace CFBundleVersion -string "$(VERSION)" "$(PLIST)"
	if [ -f "$(ICON)" ]; then cp "$(ICON)" "$(RESOURCES)/AppIcon.icns"; fi
	if [ -f "$(ICON)" ]; then plutil -insert CFBundleIconFile -string AppIcon "$(PLIST)"; fi
	codesign --force --sign - "$(HELPERS)/psplit" "$(HELPERS)/Launcher" "$(HELPERS)/LinkRouter"
	codesign --force --sign - "$(APP)"
	codesign --verify --strict "$(APP)"

dmg: app
	rm -rf "$(STAGE)" "dist/$(IMAGE)" "dist/$(IMAGE).sha256"
	mkdir -p "$(STAGE)"
	cp -R "$(APP)" "$(STAGE)/"
	ln -s /Applications "$(STAGE)/Applications"
	hdiutil create -volname "$(NAME)" -srcfolder "$(STAGE)" -format UDZO "dist/$(IMAGE)"
	rm -rf "$(STAGE)"
	cd dist && shasum -a 256 "$(IMAGE)" > "$(IMAGE).sha256"

walkthrough: app
	rm -rf "$(INSTALLED_APP)"
	cp -R "$(APP)" "$(INSTALLED_APP)"
	"$(BUILT)/AppWalkthrough"
