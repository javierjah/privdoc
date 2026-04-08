PREFIX ?= /usr/local

.PHONY: install uninstall

install:
	install -d $(PREFIX)/bin
	install -m 755 privdoc $(PREFIX)/bin/privdoc

uninstall:
	rm -f $(PREFIX)/bin/privdoc
