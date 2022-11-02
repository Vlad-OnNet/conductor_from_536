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
	if grep -q "mysql" $(ROOT)/make/deps.mk; then \
	   echo "mysql exists"; \
	else \
	  echo "" >> $(ROOT)/make/deps.mk; \
	  echo "DEPS += mysql" >> $(ROOT)/make/deps.mk; \
	  echo "dep_mysql = git https://github.com/mysql-otp/mysql-otp 1.7.0" >> $(ROOT)/make/deps.mk; \
	  echo "" >> $(ROOT)/make/deps.mk; \
	fi
	if grep -q "mysql_poolboy" $(ROOT)/make/deps.mk; then \
	   echo "mysql_poolboy exists"; \
	else \
	  echo "" >> $(ROOT)/make/deps.mk; \
	  echo "DEPS += mysql_poolboy" >> $(ROOT)/make/deps.mk; \
	  echo "dep_mysql_poolboy = git https://github.com/mysql-otp/mysql-otp-poolboy 0.2.1" >> $(ROOT)/make/deps.mk; \
	  echo "" >> $(ROOT)/make/deps.mk; \
	fi

include $(ROOT)/make/kz.mk
