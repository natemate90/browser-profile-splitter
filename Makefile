NAME := Browser Profile Splitter
BUILT := .build/release
APP := dist/$(NAME).app
PROGRAMS := $(APP)/Contents/MacOS
RESOURCES := $(APP)/Contents/Resources
PLIST := $(APP)/Contents/Info.plist
ICON := packaging/AppIcon.icns
STAGE := dist/disk-image
VERSION = $(shell "$(BUILT)/psplit" --version | cut -d ' ' -f 2)
IMAGE = Browser-Profile-Splitter-$(VERSION).dmg
TEST_FRAMEWORKS := /Library/Developer/CommandLineTools/Library/Developer/Frameworks
TEST_LIBRARIES := /Library/Developer/CommandLineTools/Library/Developer/usr/lib

.PHONY: build test app dmg

build:
	swift build -c release

test:
	swift test -Xswiftc -F -Xswiftc $(TEST_FRAMEWORKS) -Xlinker -F -Xlinker $(TEST_FRAMEWORKS) -Xlinker -rpath -Xlinker $(TEST_FRAMEWORKS) -Xlinker -rpath -Xlinker $(TEST_LIBRARIES)

app: build
	test -n "$(VERSION)"
	rm -rf "$(APP)"
	mkdir -p "$(PROGRAMS)" "$(RESOURCES)"
	cp "$(BUILT)/SplitterApp" "$(PROGRAMS)/$(NAME)"
	cp "$(BUILT)/psplit" "$(BUILT)/Launcher" "$(BUILT)/LinkRouter" "$(PROGRAMS)/"
	cp packaging/Info.plist "$(PLIST)"
	plutil -replace CFBundleShortVersionString -string "$(VERSION)" "$(PLIST)"
	plutil -replace CFBundleVersion -string "$(VERSION)" "$(PLIST)"
	if [ -f "$(ICON)" ]; then cp "$(ICON)" "$(RESOURCES)/AppIcon.icns"; fi
	codesign --force --sign - "$(PROGRAMS)/psplit" "$(PROGRAMS)/Launcher" "$(PROGRAMS)/LinkRouter"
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
