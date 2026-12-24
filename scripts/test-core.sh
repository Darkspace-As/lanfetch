#!/bin/bash
set -euo pipefail
if [[ -d /Applications/Xcode_26.3.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer
fi
cd "$(dirname "$0")/../CloudnKit"
swift --version
python3 Tests/Server/test_server.py 8765 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
sleep 1
kill -0 "$server"
CLOUDN_TEST_SERVER=http://127.0.0.1:8765 swift test
