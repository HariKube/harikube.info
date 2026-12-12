HUGO_ENV?=staging
HUGO_BASEURL?="https://harikube.info/"

shell:
	@docker rm -f harikube-hugo-shell
	@docker run --name harikube-hugo-shell --rm -it \
		-w /src \
  		-v $(PWD):/src \
  		-v $(HOME)/hugo_cache:/tmp/hugo_cache \
		-p 38080:38080 \
  		hugomods/hugo:debian-node-git-0.151.1 \
  		/bin/sh

run:
	@docker rm -f harikube-hugo-run
	@docker run --name harikube-hugo-run --rm -it \
		-w /src \
  		-v $(PWD):/src \
  		-v $(HOME)/hugo_cache:/tmp/hugo_cache \
		-p 38080:38080 \
  		hugomods/hugo:debian-node-git-0.151.1 \
  		sh -c "npm install && npm run start"

gen: genCharts
	@rm -rf public/*
	@docker run --rm \
		-w /src \
  		-v $(PWD):/src \
		-e HUGO_ENV=$(HUGO_ENV) \
		-e HUGO_BASEURL=$(HUGO_BASEURL) \
  		hugomods/hugo:debian-node-git-0.151.1 \
  		npm run build

genCharts:
	@for version in 0.14.5 0.15.0 0.16.3 ; do \
		(cd static/harikube-helm-charts ; helm pull oci://quay.io/harikube/harikube --version $$version) \
	done
	(cd static/harikube-helm-charts ; helm repo index . --url https://harikube.info/harikube-helm-charts/)

validate: gen
	@# Reject en-dash (U+2013) and em-dash (U+2014) in project text sources; use '-' instead
	@bad=$$(git ls-files | grep -vE '^(static/|node_modules/)' | xargs env LC_ALL=C grep -l $$'\xe2\x80[\x93\x94]' 2>/dev/null); \
	if [ -n "$$bad" ]; then echo "ERROR: en/em-dash found; use '-' instead:"; echo "$$bad"; exit 1; fi

	@docker run --rm \
		-w /workspace \
		-v $(PWD):/workspace \
		python:3.12-slim python3 scripts/check-seo.py public

	@docker run --rm \
		-v $(PWD)/public:/public \
		-v $(PWD)/public/license/index.html:/public/pages/terms-conditions-mail.html \
		wjdp/htmltest /public --skip-external
	
	@docker run --rm \
		-v $(PWD)/public:/public \
		--entrypoint=kubeconform \
		stagex/kubeconform:0.6.4 -summary -ignore-missing-schemas -insecure-skip-tls-verify /public/manifests

