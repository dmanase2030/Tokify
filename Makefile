# Entry points; the real work is in scripts/. IPA defaults to the first file in ipa/.
IPA ?= $(firstword $(wildcard ipa/*.ipa))

.PHONY: build release package
build:    ## tweak IPA into out/
	./scripts/pipeline.sh $(IPA)
release:  ## same, for Codemagic
	./scripts/pipeline.sh $(IPA)
package:  ## plain .deb, no IPA needed (jailbreak install)
	gmake -C tweak clean package
