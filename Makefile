KVER ?= $(if $(KVERSION),$(KVERSION),$(if $(KERNELRELEASE),$(KERNELRELEASE),$(shell uname -r)))
KDIR ?= /lib/modules/$(KVER)/build

ifndef LLVM
ifneq ($(wildcard $(KDIR)/.config),)
ifeq ($(shell grep -qs '^CONFIG_CC_IS_CLANG=y' $(KDIR)/.config && echo 1),1)
KBUILD_LLVM := LLVM=1
endif
else ifneq ($(wildcard $(KDIR)/include/config/auto.conf),)
ifeq ($(shell grep -qs '^CONFIG_CC_IS_CLANG=y' $(KDIR)/include/config/auto.conf && echo 1),1)
KBUILD_LLVM := LLVM=1
endif
endif
endif

.PHONY: all modules clean

all: modules

modules:
	$(MAKE) -C $(KDIR) M=$(CURDIR) $(KBUILD_LLVM) modules

clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) $(KBUILD_LLVM) clean
