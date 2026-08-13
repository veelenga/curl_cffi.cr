VENDOR := vendor

.PHONY: lib test format check clean

lib:
	./scripts/install_lib.sh $(VENDOR)

test:
	LIBRARY_PATH="$(CURDIR)/$(VENDOR):$$LIBRARY_PATH" \
	DYLD_FALLBACK_LIBRARY_PATH="$(CURDIR)/$(VENDOR):$$DYLD_FALLBACK_LIBRARY_PATH" \
	LD_LIBRARY_PATH="$(CURDIR)/$(VENDOR):$$LD_LIBRARY_PATH" \
	crystal spec

format:
	crystal tool format

check:
	crystal tool format --check

clean:
	rm -rf $(VENDOR)
