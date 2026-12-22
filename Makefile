all: debug
debug:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -configuration Debug -scheme syncthing
test:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -scheme syncthingTests -destination "platform=macOS" test
	cd cmd/ghreleases2appcast && go test ./...
debug-dist:
	mkdir -p Build/Products/Debug/dist
	cp -r Build/Products/Debug/Syncthing.app Build/Products/Debug/dist
release:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -configuration Release -scheme syncthing -destination "generic/platform=macOS"
release-dmg:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -configuration Release -scheme syncthing-dmg -destination "generic/platform=macOS"
update-release:
	$(MAKE) -C cmd/update-release run
clean:
	rm -Rf Build Index.noindex Logs ModuleCache.noindex CompilationCache.noindex SDKExplicitPrecompiledModules SDKStatCaches.noindex SourcePackages TestResults info.plist

.PHONY: all debug test debug-dist release release-dmg update-release clean
