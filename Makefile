# VERSION defines the project version for the bundle.
# Update this value when you upgrade the version of your project.
# To re-generate a bundle for another specific version without changing the standard setup, you can:
# - use the VERSION as arg of the bundle target (e.g make bundle VERSION=0.0.2)
# - use environment variables to overwrite this value (e.g export VERSION=0.0.2)
VERSION ?= 2.0.0
DATE := $(shell date '+%Y%m%d')
BUILD_VERSION := $(VERSION)-$(DATE)

# CHANNELS define the bundle channels used in the bundle.
CHANNELS = "stable"
# Add a new line here if you would like to change its default config. (E.g CHANNELS = "candidate,fast,stable")
# To re-generate a bundle for other specific channels without changing the standard setup, you can:
# - use the CHANNELS as arg of the bundle target (e.g make bundle CHANNELS=candidate,fast,stable)
# - use environment variables to overwrite this value (e.g export CHANNELS="candidate,fast,stable")
ifneq ($(origin CHANNELS), undefined)
BUNDLE_CHANNELS := --channels=$(CHANNELS)
endif

# DEFAULT_CHANNEL defines the default channel used in the bundle.
# Add a new line here if you would like to change its default config. (E.g DEFAULT_CHANNEL = "stable")
DEFAULT_CHANNEL = "stable"
# To re-generate a bundle for any other default channel without changing the default setup, you can:
# - use the DEFAULT_CHANNEL as arg of the bundle target (e.g make bundle DEFAULT_CHANNEL=stable)
# - use environment variables to overwrite this value (e.g export DEFAULT_CHANNEL="stable")
ifneq ($(origin DEFAULT_CHANNEL), undefined)
BUNDLE_DEFAULT_CHANNEL := --default-channel=$(DEFAULT_CHANNEL)
endif
BUNDLE_METADATA_OPTS ?= $(BUNDLE_CHANNELS) $(BUNDLE_DEFAULT_CHANNEL)

# IMAGE_TAG_BASE defines the docker.io namespace and part of the image name for remote images.
# This variable is used to construct full image tags for bundle and catalog images.
#
# For example, running 'make bundle-build bundle-push catalog-build catalog-push' will build and push both
# pulpproject.org/pulp-operator-bundle:$VERSION and pulpproject.org/pulp-operator-catalog:$VERSION.
#IMAGE_TAG_BASE ?= pulpproject.org/pulp-operator
IMAGE_TAG_BASE ?= quay.io/pulp/pulp-operator

# BUNDLE_IMG defines the image:tag used for the bundle.
# You can use it as an arg. (E.g make bundle-build BUNDLE_IMG=<some-registry>/<project-name-bundle>:<tag>)
BUNDLE_IMG ?= $(IMAGE_TAG_BASE)-bundle:v$(VERSION)

# BUNDLE_GEN_FLAGS are the flags passed to the operator-sdk generate bundle command
BUNDLE_GEN_FLAGS ?= -q --overwrite --version $(VERSION) $(BUNDLE_METADATA_OPTS)

# USE_IMAGE_DIGESTS defines if images are resolved via tags or digests
# You can enable this value if you would like to use SHA Based Digests
# To enable set flag to true
USE_IMAGE_DIGESTS ?= false
ifeq ($(USE_IMAGE_DIGESTS), true)
	BUNDLE_GEN_FLAGS += --use-image-digests
endif

# Image URL to use all building/pushing image targets
IMG ?= $(IMAGE_TAG_BASE):v$(VERSION)
NAMESPACE ?= pulp-operator-system
WATCH_NAMESPACE ?= $(NAMESPACE)

# ENVTEST_K8S_VERSION is the Kubernetes version used for envtest control-plane binaries.
# Derived from k8s.io/api so it matches the API types the operator builds against
# (e.g. k8s.io/api v0.35.2 -> 1.35). Override with `make test ENVTEST_K8S_VERSION=1.34` if needed.
ENVTEST_K8S_VERSION ?= $(shell go list -m -f '{{ .Version }}' k8s.io/api | awk -F '[v.]' '{printf "1.%d", $$3}')

GOLANG_VERSION=1.26.7
GOLANG_ARCH=linux-amd64
GOLANG_INSTALL_PATH=/tmp

export CONTAINER_TOOL ?= docker

# Get the currently used golang install path (in GOPATH/bin, unless GOBIN is set)
ifeq (,$(shell go env GOBIN))
GOBIN=$(shell go env GOPATH)/bin
else
GOBIN=$(shell go env GOBIN)
endif

ifeq ($(shell go env GOROOT 2>/dev/null),)
PATH=$(shell echo $$PATH:$(GOLANG_INSTALL_PATH)/go/bin)
endif


# Setting SHELL to bash allows bash commands to be executed by recipes.
# This is a requirement for 'setup-envtest.sh' in the test target.
# Options are set to exit when a recipe line exits non-zero or a piped command fails.
SHELL = /usr/bin/env bash -o pipefail
.SHELLFLAGS = -ec

.PHONY: all
all: build

##@ General

# The help target prints out all targets with their descriptions organized
# beneath their categories. The categories are represented by '##@' and the
# target descriptions by '##'. The awk commands is responsible for reading the
# entire set of makefiles included in this invocation, looking for lines of the
# file as xyz: ## something, and then pretty-format the target and help. Then,
# if there's a line with ##@ something, that gets pretty-printed as a category.
# More info on the usage of ANSI control characters for terminal formatting:
# https://en.wikipedia.org/wiki/ANSI_escape_code#SGR_parameters
# More info on the awk command:
# http://linuxcommand.org/lc3_adv_awk.php

.PHONY: help
help: ## Display this help.
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_0-9-]+:.*?##/ { printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

##@ Development

.PHONY: manifests
manifests: tidy controller-gen crd-to-markdown ## Generate WebhookConfiguration, ClusterRole and CustomResourceDefinition objects.
	$(CONTROLLER_GEN) rbac:roleName=manager-role crd webhook paths="./..." output:crd:artifacts:config=config/crd/bases
	$(CRD_MARKDOWN) -f apis/repo-manager.pulpproject.org/v1/pulp_types.go -n Pulp > controllers/repo_manager/README.md
	$(CRD_MARKDOWN) -f apis/repo-manager.pulpproject.org/v1/pulp_backup_types.go -n PulpBackup > controllers/backup/README.md
	$(CRD_MARKDOWN) -f apis/repo-manager.pulpproject.org/v1/pulp_restore_types.go -n PulpRestore > controllers/restore/README.md

.PHONY: generate
generate: controller-gen ## Generate code containing DeepCopy, DeepCopyInto, and DeepCopyObject method implementations.
	$(CONTROLLER_GEN) object:headerFile="hack/boilerplate.go.txt" paths="./..."

.PHONY: tidy
tidy:
	go mod tidy

.PHONY: fmt
fmt: ## Run go fmt against code.
	go fmt ./...

.PHONY: vet
vet: ## Run go vet against code.
	go vet ./...

.PHONY: test
test: manifests generate fmt vet envtest ## Run tests.
	KUBEBUILDER_ASSETS="$(shell $(ENVTEST) use $(ENVTEST_K8S_VERSION) --bin-dir $(LOCALBIN) -p path)" go test -v ./... -coverprofile cover.out

.PHONY: testbin
testbin: envtest ## Install envtest control-plane binaries (etcd, kube-apiserver, kubectl) into $(LOCALBIN)/k8s.
# https://book.kubebuilder.io/reference/envtest.html
# The old "go.kubebuilder.io/test-tools" tarballs were retired upstream; setup-envtest
# is the current way to fetch envtest binaries.
	@echo "Installing envtest binaries for Kubernetes $(ENVTEST_K8S_VERSION) into $(LOCALBIN)/k8s ..."
	@$(ENVTEST) use $(ENVTEST_K8S_VERSION) --bin-dir $(LOCALBIN) -p path

.PHONY: envtest-path
envtest-path: ## Print the export command for KUBEBUILDER_ASSETS (useful for IDE / raw `go test` runs).
# stdout is meant for `eval`, so install output goes to stderr.
	@$(MAKE) -s testbin >&2
	@printf 'export KUBEBUILDER_ASSETS=%s\n' "$$($(ENVTEST) use $(ENVTEST_K8S_VERSION) --bin-dir $(LOCALBIN) -p path)"

.PHONY: golang
golang: ## Ensure golang is installed
ifeq ($(shell which go 2>/dev/null), )
	curl -sSLo golang.tar.gz "https://go.dev/dl/go$(GOLANG_VERSION).$(GOLANG_ARCH).tar.gz"
	tar -C $(GOLANG_INSTALL_PATH) -xzf golang.tar.gz
endif

.PHONY: docs
docs: ## Build unified docs
	pulp-docs build

.PHONY: servedocs
servedocs: ## Build unified docs
	pulp-docs serve

##@ Build

.PHONY: build
build: generate fmt vet ## Build manager binary.
	go build -o bin/manager -ldflags="-X 'main.Version=$(BUILD_VERSION)'" main.go

.PHONY: run
run: manifests generate fmt vet ## Run a controller from your host.
	go run ./main.go

.PHONY: docker-build
docker-build: ## Build docker image with the manager.
	$(CONTAINER_TOOL) build --build-arg VERSION=${BUILD_VERSION} -t ${IMG} .

.PHONY: docker-push
docker-push: ## Push docker image with the manager.
	$(CONTAINER_TOOL) push ${IMG}

# PLATFORMS defines the target platforms for  the manager image be build to provide support to multiple
# architectures. (i.e. make docker-buildx IMG=myregistry/mypoperator:0.0.1). To use this option you need to:
# - able to use docker buildx . More info: https://docs.docker.com/build/buildx/
# - have enable BuildKit, More info: https://docs.docker.com/develop/develop-images/build_enhancements/
# - be able to push the image for your registry (i.e. if you do not inform a valid value via IMG=<myregistry/image:<tag>> than the export will fail)
# To properly provided solutions that supports more than one platform you should use this option.
PLATFORMS ?= linux/arm64,linux/amd64,linux/s390x,linux/ppc64le
.PHONY: docker-buildx
docker-buildx: ## Build and push docker image for the manager for cross-platform support
	# copy existing Dockerfile and insert --platform=${BUILDPLATFORM} into Dockerfile.cross, and preserve the original Dockerfile
	sed -e '1 s/\(^FROM\)/FROM --platform=\$$\{BUILDPLATFORM\}/; t' -e ' 1,// s//FROM --platform=\$$\{BUILDPLATFORM\}/' Dockerfile > Dockerfile.cross
	- docker buildx create --name project-v3-builder
	docker buildx use project-v3-builder
	- docker buildx build --push --platform=$(PLATFORMS) --tag ${IMG} --build-arg VERSION=${BUILD_VERSION} -f Dockerfile.cross .
	- docker buildx rm project-v3-builder
	rm Dockerfile.cross

##@ Deployment

ifndef ignore-not-found
  ignore-not-found = false
endif

.PHONY: install
install: manifests kustomize ## Install CRDs into the K8s cluster specified in ~/.kube/config.
	$(KUSTOMIZE) build config/crd | kubectl apply --server-side=true -f -

.PHONY: uninstall
uninstall: manifests kustomize ## Uninstall CRDs from the K8s cluster specified in ~/.kube/config. Call with ignore-not-found=true to ignore resource not found errors during deletion.
	$(KUSTOMIZE) build config/crd | kubectl delete --ignore-not-found=$(ignore-not-found) -f -

.PHONY: local
local: kustomize ## Run controller in the K8s cluster specified in ~/.kube/config.
	.ci/scripts/local.sh Pulp pulpproject.org pulps quay.io/pulp/pulp-minimal quay.io/pulp/pulp-web

.PHONY: deploy
deploy: manifests kustomize ## Deploy controller to the K8s cluster specified in ~/.kube/config.
	cd config/manager && $(KUSTOMIZE) edit set image controller=${IMG}
	cd config/default && $(KUSTOMIZE) edit set namespace ${NAMESPACE}
	$(KUSTOMIZE) build config/default | kubectl apply --server-side=true -f -

.PHONY: undeploy
undeploy: ## Undeploy controller from the K8s cluster specified in ~/.kube/config. Call with ignore-not-found=true to ignore resource not found errors during deletion.
	$(KUSTOMIZE) build config/default | kubectl delete --ignore-not-found=$(ignore-not-found) -f -

##@ Build Dependencies

## Location to install dependencies to
LOCALBIN ?= $(shell pwd)/bin
$(LOCALBIN):
	mkdir -p $(LOCALBIN)

## Tool Binaries
KUSTOMIZE ?= $(LOCALBIN)/kustomize
CONTROLLER_GEN ?= $(LOCALBIN)/controller-gen
ENVTEST ?= $(LOCALBIN)/setup-envtest
CRD_MARKDOWN ?= $(LOCALBIN)/crd-to-markdown
SDK_BIN = $(LOCALBIN)/operator-sdk

## Tool Versions
KUSTOMIZE_VERSION ?= v3.8.7
CONTROLLER_TOOLS_VERSION ?= v0.16.5
CRD_MARKDOWN_VERSION ?= v0.0.3
OPERATOR_SDK_VERSION ?= v1.31.0
# setup-envtest is pinned (instead of @latest) for reproducibility; it is
# installed from the Go module proxy, which is not subject to GitHub rate
# limits. Note that fetching the envtest binaries themselves still talks to
# GitHub (its index is on raw.githubusercontent.com), so CI caches bin/ to
# avoid re-downloading them.
SETUP_ENVTEST_VERSION ?= v0.25.3

# Build kustomize from source fetched through the Go module proxy
# (proxy.golang.org) instead of downloading anything from GitHub:
#   * the old install_kustomize.sh queried api.github.com anonymously and
#     GitHub-hosted runners share that per-IP rate limit across the whole
#     Actions fleet, which made CI fail with "Github rate-limiter failed the
#     request. Either authenticate or wait a couple of minutes."
#   * even pinned release-asset downloads still go through github.com, which
#     can also be rate-limited on shared runner IPs; the Go module proxy is
#     not subject to GitHub rate limits
#   * building the exact same version (v3.8.7) produces byte-identical output
#     to the official release binary
KUSTOMIZE_MODULE ?= sigs.k8s.io/kustomize/kustomize/v3
.PHONY: kustomize
kustomize: golang $(KUSTOMIZE) ## Build kustomize locally (from the Go module proxy) if necessary.
$(KUSTOMIZE): $(LOCALBIN)
	test -s $(LOCALBIN)/kustomize || { \
		go mod download $(KUSTOMIZE_MODULE)@$(KUSTOMIZE_VERSION) ;\
		cd $$(go env GOMODCACHE)/$(KUSTOMIZE_MODULE)@$(KUSTOMIZE_VERSION) && \
		go build -o $(abspath $(LOCALBIN)/kustomize) . ;\
	}

.PHONY: controller-gen
controller-gen: golang $(CONTROLLER_GEN) ## Download controller-gen locally if necessary.
$(CONTROLLER_GEN): $(LOCALBIN)
	test -s $(LOCALBIN)/controller-gen || GOBIN=$(LOCALBIN) go install sigs.k8s.io/controller-tools/cmd/controller-gen@$(CONTROLLER_TOOLS_VERSION)

.PHONY: crd-to-markdown
crd-to-markdown: $(CRD_MARKDOWN) ## Download crd-to-markdown locally if necessary.
$(CRD_MARKDOWN): $(LOCALBIN)
	test -s $(LOCALBIN)/crd-to-markdown || GOBIN=$(LOCALBIN) go install github.com/clamoriniere/crd-to-markdown@$(CRD_MARKDOWN_VERSION)

.PHONY: envtest
envtest: $(ENVTEST) ## Download setup-envtest locally if necessary.
$(ENVTEST): $(LOCALBIN)
	test -s $(LOCALBIN)/setup-envtest || GOBIN=$(LOCALBIN) go install sigs.k8s.io/controller-runtime/tools/setup-envtest@$(SETUP_ENVTEST_VERSION)

# operator-sdk is extracted from the official quay.io/operator-framework
# image instead of being downloaded from GitHub releases to avoid GitHub
# rate limits in CI. The image ships the same official release binary
# (at /usr/local/bin/operator-sdk) for the pinned version.
OPERATOR_SDK_IMAGE ?= quay.io/operator-framework/operator-sdk:$(OPERATOR_SDK_VERSION)
.PHONY: sdkbin
sdkbin: ## Extract operator-sdk from the official quay.io image, preferring the $(pwd)/bin path over global if both exist.
ifeq (,$(wildcard $(SDK_BIN)))
ifeq (,$(shell which operator-sdk 2>/dev/null))
	@{ \
	set -e ;\
	mkdir -p $(dir $(SDK_BIN)) ;\
	cid=`$(CONTAINER_TOOL) create $(OPERATOR_SDK_IMAGE)` ;\
	$(CONTAINER_TOOL) cp $$cid:/usr/local/bin/operator-sdk $(SDK_BIN) ;\
	$(CONTAINER_TOOL) rm $$cid > /dev/null ;\
	chmod +x $(SDK_BIN) ;\
	}
else
SDK_BIN = $(shell which operator-sdk)
endif
endif

.PHONY: bundle
bundle: sdkbin manifests kustomize ## Generate bundle manifests and metadata, then validate generated files.
	$(SDK_BIN) generate kustomize manifests -q
	cd config/manager && $(KUSTOMIZE) edit set image controller=$(IMG)
	$(KUSTOMIZE) build config/manifests | $(SDK_BIN) generate bundle $(BUNDLE_GEN_FLAGS)
	$(SDK_BIN) bundle validate ./bundle

.PHONY: bundle-build
bundle-build: ## Build the bundle image.
	$(CONTAINER_TOOL) build -f bundle.Dockerfile -t $(BUNDLE_IMG) .

.PHONY: bundle-push
bundle-push: ## Push the bundle image.
	$(MAKE) docker-push IMG=$(BUNDLE_IMG)


.PHONY: bundle-check
bundle-check: sdkbin kustomize
	$(KUSTOMIZE) build config/manifests | $(SDK_BIN) generate bundle -q --output-dir=/tmp/bundle --overwrite=false --version $(VERSION) $(BUNDLE_METADATA_OPTS)

# opm is extracted from the official quay.io/operator-framework/opm image
# instead of being downloaded from GitHub releases to avoid GitHub rate
# limits in CI. quay.io only publishes opm >= v1.50.0 (no v1.23.0 image),
# but `opm index add` (sqlite mode, used by catalog-build) is still fully
# supported in v1.50.0.
OPM_VERSION ?= v1.50.0
OPM_IMAGE ?= quay.io/operator-framework/opm:$(OPM_VERSION)
.PHONY: opm
OPM = ./bin/opm
opm: ## Extract opm locally from the official quay.io image if necessary.
ifeq (,$(wildcard $(OPM)))
ifeq (,$(shell which opm 2>/dev/null))
	@{ \
	set -e ;\
	mkdir -p $(dir $(OPM)) ;\
	cid=`$(CONTAINER_TOOL) create $(OPM_IMAGE)` ;\
	$(CONTAINER_TOOL) cp $$cid:/bin/opm $(OPM) ;\
	$(CONTAINER_TOOL) rm $$cid > /dev/null ;\
	chmod +x $(OPM) ;\
	}
else
OPM = $(shell which opm)
endif
endif

# A comma-separated list of bundle images (e.g. make catalog-build BUNDLE_IMGS=example.com/operator-bundle:v0.1.0,example.com/operator-bundle:v0.2.0).
# These images MUST exist in a registry and be pull-able.
BUNDLE_IMGS ?= $(BUNDLE_IMG)

# The image tag given to the resulting catalog image (e.g. make catalog-build CATALOG_IMG=example.com/operator-catalog:v0.2.0).
CATALOG_IMG ?= $(IMAGE_TAG_BASE)-catalog:v$(VERSION)

# Set CATALOG_BASE_IMG to an existing catalog image tag to add $BUNDLE_IMGS to that image.
ifneq ($(origin CATALOG_BASE_IMG), undefined)
FROM_INDEX_OPT := --from-index $(CATALOG_BASE_IMG)
endif

# Build a catalog image by adding bundle images to an empty catalog using the operator package manager tool, 'opm'.
# This recipe invokes 'opm' in 'semver' bundle add mode. For more information on add modes, see:
# https://github.com/operator-framework/community-operators/blob/7f1438c/docs/packaging-operator.md#updating-your-existing-operator
.PHONY: catalog-build
catalog-build: opm ## Build a catalog image.
	$(OPM) index add --container-tool $(CONTAINER_TOOL) --mode semver --tag $(CATALOG_IMG) --bundles $(BUNDLE_IMGS) $(FROM_INDEX_OPT)

# Push the catalog image.
.PHONY: catalog-push
catalog-push: ## Push a catalog image.
	$(MAKE) docker-push IMG=$(CATALOG_IMG)
