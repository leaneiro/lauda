.PHONY: app run dev core-ios icon dmg clean ui-audit

dmg:
	Scripts/make-dmg.sh

app:
	Scripts/build-app.sh release

run: app
	@osascript -e 'quit app "Lauda"' 2>/dev/null || true
	@sleep 1
	open build/Lauda.app

dev:
	swift build

# LaudaCore for iOS, where AppKit doesn't exist: a core file that imports
# it, or a type of the Mac app, fails here.
core-ios:
	swift build --target LaudaCore --triple arm64-apple-ios --sdk "$$(xcrun --sdk iphoneos --show-sdk-path)" --scratch-path .build/ios

icon:
	Scripts/make-icon.sh

clean:
	rm -rf .build build

ui-audit:
	Scripts/ui-audit.sh
