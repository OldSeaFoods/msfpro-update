RUBY ?= ruby
PREFIX ?= /usr/local
PRO_DIR ?= /opt/metasploit
ENGINE_DIR ?= $(PRO_DIR)/apps/pro/engine
BINDIR ?= $(PREFIX)/bin
SCRIPT := sources/msfpro-update

.PHONY: all check test install uninstall

all: check test

check:
	$(RUBY) -c $(SCRIPT)

test:
	$(RUBY) test/msfpro_update_test.rb

install: check
	install -d "$(ENGINE_DIR)" "$(BINDIR)"
	install -m 0755 $(SCRIPT) "$(ENGINE_DIR)/msfpro-update"
	ln -sf "$(ENGINE_DIR)/msfpro-update" "$(BINDIR)/msfpro-update"

uninstall:
	rm -f "$(BINDIR)/msfpro-update"
	rm -f "$(ENGINE_DIR)/msfpro-update"
