#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release >/tmp/lidcordion-selfmade-build.log
grep -q 'heldCodes = Set<UInt16>()' Sources/LidcordionSelfMade/main.swift
grep -q 'event.isARepeat' Sources/LidcordionSelfMade/main.swift
grep -q 'NSEvent.addLocalMonitorForEvents(matching: .keyUp)' Sources/LidcordionSelfMade/main.swift
grep -q 'chordKeys' Sources/LidcordionSelfMade/main.swift
grep -q 'IOHIDDeviceGetReport' Sources/LidcordionSelfMade/main.swift
printf 'SMOKE_OK build=release keyboard=simultaneous chord=present hid=present\n'
