APP := build/MouseFlip.app
VERSION := $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
ZIP := build/MouseFlip-$(VERSION).zip
# A real identity keeps the Accessibility grant across rebuilds; ad-hoc ("-") would lose it every time.
SIGN := $(or $(shell security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $$2; exit}'),-)
TS := --timestamp=none

app:
	rm -rf build && mkdir -p $(APP)/Contents/MacOS
	cp Info.plist $(APP)/Contents/
	for a in arm64 x86_64; do swiftc -O -target $$a-apple-macos13.0 main.swift -o build/mouseflip-$$a || exit 1; done
	lipo -create build/mouseflip-arm64 build/mouseflip-x86_64 -output $(APP)/Contents/MacOS/mouseflip
	codesign -f -o runtime $(TS) -s "$(SIGN)" $(APP)

install: app
	pkill -x mouseflip || true
	ditto $(APP) /Applications/MouseFlip.app
	open /Applications/MouseFlip.app

# make release NOTARY_PROFILE=<notarytool keychain profile>
release: TS := --timestamp
release: app
	ditto -c -k --keepParent $(APP) $(ZIP)
	xcrun notarytool submit $(ZIP) --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(APP)
	ditto -c -k --keepParent $(APP) $(ZIP)
	codesign --verify --deep --strict $(APP)
	spctl -a -vvv -t exec $(APP)
	shasum -a 256 $(ZIP)

.PHONY: app install release
