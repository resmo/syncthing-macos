all: debug
debug:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -configuration Debug -scheme syncthing
test:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -scheme syncthingTests -destination "platform=macOS" test
	cd cmd/ghreleases2appcast && go test ./...
debug-dist:
	mkdir -p Build/Products/Debug/dist
	cp -r Build/Products/Debug/Syncthing.app Build/Products/Debug/dist
debug-dmg:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -configuration Debug -scheme syncthing-dmg
release:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -configuration Release -scheme syncthing -destination "generic/platform=macOS"
release-dmg:
	xcodebuild -workspace "syncthing.xcworkspace" -derivedDataPath $(PWD) -configuration Release -scheme syncthing-dmg -destination "generic/platform=macOS"
update-release:
	$(MAKE) -C cmd/update-release run
clean:
	rm -Rf Build Index Logs ModuleCache.noindex info.plist
