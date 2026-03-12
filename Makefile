APP_NAME = agputop
ARCH = $(shell uname -m)
BIN_NAME = $(APP_NAME)-$(ARCH)
BUILD_DIR = .build/release

.PHONY: all build clean install

all: build

build:
	@echo "🔨 Building $(APP_NAME) for $(ARCH)..."
	swift build -c release
	@cp $(BUILD_DIR)/$(APP_NAME) ./$(BIN_NAME)
	@echo "✅ Build successful! Binary created at ./$(BIN_NAME)"

clean:
	@echo "🧹 Cleaning up..."
	swift package clean
	rm -f $(APP_NAME)-*
	rm -rf .build

install: build
	./install.sh
