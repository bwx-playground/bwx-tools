.PHONY: check test lint
check: test lint

test:
	python3 -m unittest discover -s tests
	@for t in */test.sh; do echo "== $$t"; "./$$t" || exit 1; done

lint:
	shellcheck *.sh */*.sh
