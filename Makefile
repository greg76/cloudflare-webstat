.DEFAULT_GOAL := build

PYTHON ?= python3
SIGN ?= -
INSTALL_DIR ?= /Applications


.PHONY: build run install clean unregister widget-status

build:
	$(PYTHON) scripts/build.py --sign "$(SIGN)"

run: build
	open build/WebStats.app

install: build
	sh scripts/install.sh build/WebStats.app "$(INSTALL_DIR)"

clean:
	rm -rf build
	rm -f compile_commands.json

unregister:
	sh scripts/widget-registration.sh

widget-status:
	/usr/bin/pluginkit -m -A -D -v -i com.greg.webstat.widget
