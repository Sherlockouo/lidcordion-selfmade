#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -O tools/probe.swift -o /tmp/lidcordion-selfmade-probe
exec /tmp/lidcordion-selfmade-probe
