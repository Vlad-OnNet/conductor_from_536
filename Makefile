ROOT = ../..
PROJECT = zconductor
KZ_VERSION = $(shell grep vsn src/zconductor.app.src | awk -F\" '{print $$2}')

all: check_zconductor_deps compile

check_zconductor_deps:
	if grep -q "erlami" $(ROOT)/make/deps.mk; then \
	   echo "erlami exists"; \
	else \
	  echo "" >> $(ROOT)/make/deps.mk; \
	  echo "DEPS += erlami" >> $(ROOT)/make/deps.mk; \
	  echo "dep_erlami = git https://github.com/telepark/erlami" >> $(ROOT)/make/deps.mk; \
	  echo "" >> $(ROOT)/make/deps.mk; \
	fi

include $(ROOT)/make/kz.mk

