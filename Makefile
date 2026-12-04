mkfile_path := $(abspath $(lastword $(MAKEFILE_LIST)))
project_dir := $(patsubst %/,%,$(dir $(mkfile_path)))
system_name := $(shell uname -s)

clean:
	sudo nix-collect-garbage -d
	nix-collect-garbage -d
	sudo /run/current-system/bin/switch-to-configuration boot

update:
	nix flake update

update-obscure:
	nix flake update obscure

lint:
	nix run nixpkgs#statix check .

nixos:
	@if [ -z "$(filter $@,$(MAKECMDGOALS))" ]; then \
		echo "Please provide an argument: make $@ <argument>"; \
		exit 1; \
	fi
	@$(MAKE) --no-print-directory nixos-arg BASE=$@ ARG=$(word 2,$(MAKECMDGOALS))

nixos-arg:
	@sudo --preserve-env=SSH_AUTH_SOCK nixos-rebuild switch --show-trace --flake "$(project_dir)#$(ARG)"

home:
	@if [ -z "$(filter $@,$(MAKECMDGOALS))" ]; then \
		echo "Please provide an argument: make $@ <argument>"; \
		exit 1; \
	fi
	@$(MAKE) --no-print-directory homemanager-arg BASE=$@ ARG=$(word 2,$(MAKECMDGOALS))

homemanager-arg:
ifeq ($(system_name),Darwin)
	@nix run home-manager/master -- switch -b backup --show-trace --flake "$(project_dir)#$(ARG)"
else
	@home-manager switch -b backup --show-trace --flake "$(project_dir)#$(ARG)"
endif

switch:
	@if [ -z "$(filter $@,$(MAKECMDGOALS))" ]; then \
		echo "Please provide an argument: make $@ <argument>"; \
		exit 1; \
	fi
	@$(MAKE) --no-print-directory switch-arg BASE=$@ ARG=$(word 2,$(MAKECMDGOALS))

switch-arg:
	@$(MAKE) --no-print-directory nixos-arg ARG=$(ARG)

# Prevent make from treating `<argument>` as an unknown target
%:
	@true

.PHONY: clean home homemanager-arg lint nixos nixos-arg switch switch-arg update update-obscure
