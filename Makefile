APP := build/MouseFlip.app
# A real identity keeps the Accessibility grant across rebuilds; ad-hoc ("-") would lose it every time.
SIGN := $(or $(shell security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $$2; exit}'),-)

app:
	mkdir -p $(APP)/Contents/MacOS
	cp Info.plist $(APP)/Contents/
	swiftc -O main.swift -o $(APP)/Contents/MacOS/mouseflip
	codesign -f --timestamp=none -s "$(SIGN)" $(APP)

install: app
	pkill -x mouseflip || true
	ditto $(APP) /Applications/MouseFlip.app
	open /Applications/MouseFlip.app

.PHONY: app install
