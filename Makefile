.PHONY: app release clean

app:
	./scripts/build.sh

release: app
	cd build && ditto -c -k --sequesterRsrc --keepParent "Studio XDR Brightness.app" "Studio-XDR-Brightness.zip"

clean:
	rm -rf build
