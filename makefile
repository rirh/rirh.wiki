VERSION := $(shell TZ="Asia/Shanghai" date +"%y.%m%d.%H%M")

# 提交版本变更到Git
push-version:
	@echo "Committing version change"
	@git add . && \
		git commit -m "bump version to v$(VERSION)" && \
		git push || \
		(echo "Git commit failed"; exit 1)

# 创建并推送标签
push-tag: push-version
	@echo "Creating and pushing tag v$(VERSION)"
	@git tag v$(VERSION) && \
		git push origin v$(VERSION) || \
		(echo "Failed to create and push tag"; exit 1)

.PHONY: update-version push-version push-tag 