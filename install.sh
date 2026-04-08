#!/usr/bin/env bash
set -e

INSTALL_DIR="/usr/local/bin"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f "$SCRIPT_DIR/privdoc" ]; then
    printf 'Error: privdoc not found in %s\n' "$SCRIPT_DIR" >&2
    exit 1
fi

printf 'Installing privdoc to %s...\n' "$INSTALL_DIR"
cp "$SCRIPT_DIR/privdoc" "$INSTALL_DIR/privdoc"
chmod +x "$INSTALL_DIR/privdoc"
printf 'Done. Run: privdoc --help\n'
