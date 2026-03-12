#!/bin/bash
set -e

echo "🚀 Installing agputop..."

# Determine architecture
ARCH=$(uname -m)
if [ "$ARCH" = "x86_64" ]; then
    ASSET_NAME="agputop-x86_64"
elif [ "$ARCH" = "arm64" ]; then
    ASSET_NAME="agputop-arm64"
else
    echo "❌ Unsupported architecture: $ARCH"
    exit 1
fi

REPO="hbasria/agputop"
echo "🔍 Finding latest release for $ARCH..."

# Fetch the latest release data from GitHub API
LATEST_RELEASE=$(curl -s https://api.github.com/repos/$REPO/releases/latest)

# Extract the browser download URL for the specific architecture
DOWNLOAD_URL=$(echo "$LATEST_RELEASE" | grep "browser_download_url.*$ASSET_NAME" | cut -d '"' -f 4 | head -n 1)

if [ -z "$DOWNLOAD_URL" ]; then
    echo "❌ Could not find a release asset named $ASSET_NAME."
    echo "Please ensure you have published a release at https://github.com/$REPO/releases"
    exit 1
fi

TMP_DIR=$(mktemp -d)
cd "$TMP_DIR"

echo "📥 Downloading $ASSET_NAME from $DOWNLOAD_URL..."
curl -sL "$DOWNLOAD_URL" -o agputop

chmod +x agputop

echo "📦 Installing to /usr/local/bin (may prompt for password)"
sudo mv agputop /usr/local/bin/

# Allow the current user to run powermetrics without a password,
# so agputop can collect real metrics without "sudo agputop".
SUDOERS_FILE="/etc/sudoers.d/agputop"
CURRENT_USER=$(logname 2>/dev/null || whoami)
echo "🔑 Granting $CURRENT_USER passwordless access to powermetrics..."
echo "$CURRENT_USER ALL=(root) NOPASSWD: /usr/bin/powermetrics" | sudo tee "$SUDOERS_FILE" > /dev/null
sudo chmod 440 "$SUDOERS_FILE"

echo "🧹 Cleaning up..."
cd - > /dev/null
rm -rf "$TMP_DIR"

echo ""
echo "✅ agputop installed successfully!"
echo "🏃‍♂️ You can now run it from anywhere using:"
echo "   agputop          # no sudo needed after install"
echo "   sudo agputop     # also works"
echo ""
