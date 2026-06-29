VIM ?= vim
ROOT := $(CURDIR)
VIBECODING_DATA_DIR ?= $(ROOT)/.vibecoding-test

.PHONY: help test run clean

help:
	@printf '%s\n' \
		'make test    - headless Vim smoke test' \
		'make run     - open Vim with the plugin loaded' \
		'make clean   - remove local vibecoding state'

test:
	@rm -rf -- "$(VIBECODING_DATA_DIR)"; \
	$(VIM) -Nu NONE -n -i NONE -Es \
		+'set viminfo=' \
		+'set nomore' \
		+'execute "set runtimepath^=$(ROOT)"' \
		+'let g:vibecoding_data_dir = "$(VIBECODING_DATA_DIR)"' \
		+'let g:vibecoding_transport = "mock"' \
		+'runtime plugin/vibecoding.vim' \
		+'call vibecoding#state#ensure()' \
		+'call vibecoding#send("hello from make")' \
		+'sleep 800m' \
		+'qa!'; \
	test -f "$(VIBECODING_DATA_DIR)/state.json"; \
	grep -q 'hello from make' "$(VIBECODING_DATA_DIR)"/sessions/*.json

run:
	@$(VIM) -Nu NONE -n -i NONE \
		+'set runtimepath^=$(ROOT)' \
		+'runtime plugin/vibecoding.vim' \
		+'VibeOpen'

clean:
	@rm -rf -- "$(ROOT)/.vibecoding" "$(ROOT)/.vibecoding-test"
