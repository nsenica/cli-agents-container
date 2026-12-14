# Downstream additions by nsenica, 2026-12-14: use Ubuntu AMD64 local targets.
IMAGE_NAME ?= agents-image

.PHONY: all ubuntu buildx-ubuntu smoke

all: ubuntu

ubuntu:
	docker build --platform linux/amd64 -t $(IMAGE_NAME) .

buildx-ubuntu:
	docker buildx build --platform linux/amd64 --load -t $(IMAGE_NAME) .

smoke: ubuntu
	docker run --rm --platform linux/amd64 --network none \
		--volume "$(CURDIR)/tests:/image-smoke:ro" \
		--workdir /image-smoke \
		$(IMAGE_NAME) bash /image-smoke/smoke.sh
