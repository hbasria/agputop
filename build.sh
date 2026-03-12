#!/bin/bash
set -e

echo "🔨 Building agputop..."
echo ""

cd "$(dirname "$0")"

# Build release
swift build -c release 2>&1

BINARY=".build/release/agputop"

if [ -f "$BINARY" ]; then
    echo ""
    echo "✅ Build successful!"
    echo ""
    echo "📦 Binary: $(pwd)/$BINARY"
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "🚀 Usage options:"
    echo ""
    echo "  1) Run directly (needs sudo for real metrics):"
    echo "     sudo ./.build/release/agputop"
    echo ""
    echo "  2) Install system-wide:"
    echo "     sudo cp .build/release/agputop /usr/local/bin/"
    echo "     sudo agputop"
    echo ""
    echo "  3) Demo mode (no sudo - simulated data):"
    echo "     ./.build/release/agputop"
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
    echo "Press q to quit the monitor when running."
else
    echo "❌ Build failed - check errors above"
    exit 1
fi
