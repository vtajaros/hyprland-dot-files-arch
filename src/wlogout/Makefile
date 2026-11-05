CC ?= gcc
CFLAGS ?= -O2 -Wall -Wextra -Wno-unused-parameter -Wno-unused-result
PKG_CONFIG ?= pkg-config

GTK_CFLAGS := $(shell $(PKG_CONFIG) --cflags gtk+-3.0 gtk-layer-shell-0)
GTK_LIBS := $(shell $(PKG_CONFIG) --libs gtk+-3.0 gtk-layer-shell-0)

PREFIX ?= $(HOME)/.local
BINDIR ?= $(PREFIX)/bin

all: wlogout

wlogout: main.c config.h
	$(CC) $(CFLAGS) -I. main.c $(GTK_CFLAGS) $(GTK_LIBS) -DLAYERSHELL=1 -o wlogout

install: wlogout
	install -d $(BINDIR)
	install -m 755 wlogout $(BINDIR)/wlogout

clean:
	rm -f wlogout

.PHONY: all install clean
