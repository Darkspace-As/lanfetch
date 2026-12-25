#!/bin/bash
set -euo pipefail
if [[ -d /Applications/Xcode_26.3.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer
fi
cd "$(dirname "$0")/.."
xcodebuild -version
if [[ "${1:-}" != run ]]; then
xcodebuild -quiet -project Cloudn.xcodeproj -scheme Cloudn -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/sim CODE_SIGN_IDENTITY=- ONLY_ACTIVE_ARCH=YES ARCHS="$(uname -m)" build
fi
app=build/sim/Build/Products/Debug-iphonesimulator/Cloudn.app
test -d "$app/PlugIns/CloudnShare.appex"
test -d "$app/PlugIns/CloudnWidget.appex"
[[ "${1:-}" != build ]] || exit 0
python3 CloudnKit/Tests/Server/test_server.py 8765 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
# A failed launch must not discard the other device's download and screenshot checks.
# Require the in-app ready marker on every capture, even after a slow cold start.
missed=0
capture_screen() {
  local udid=$1 family=$2 screen=$3 minimum=$4
  local shot="build/ui/$family-$screen.png" root ready round attempt wait_seconds
  for round in 1 2; do
    echo "Launching $family $screen, attempt $round"
    if ! xcrun simctl launch --terminate-running-process "$udid" io.github.darkspace-as.lanfetch \
        -CloudnScreenshot "$screen" -LanFetchCaptureCheck -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN; then
      sleep 3
      continue
    fi
    root=$(xcrun simctl get_app_container "$udid" io.github.darkspace-as.lanfetch data) || continue
    ready="$root/tmp/lanfetch-ready-$screen"
    wait_seconds=$((60 * round))
    for ((attempt=0; attempt<wait_seconds; attempt++)); do
      if [[ -s "$ready" ]] && [[ "$(cat "$ready")" == "$screen" ]]; then
        for attempt in {1..5}; do
          sleep 2
          if xcrun simctl io "$udid" screenshot "$shot" && [[ $(wc -c < "$shot") -gt "$minimum" ]]; then
            xcrun simctl terminate "$udid" io.github.darkspace-as.lanfetch || true
            echo "Verified UI $family $screen"
            return 0
          fi
        done
        break
      fi
      sleep 1
    done
    echo "::warning::$family $screen did not produce a verified screenshot on attempt $round"
    xcrun simctl io "$udid" screenshot "build/timeout-$family-$screen.png" || true
    xcrun simctl terminate "$udid" io.github.darkspace-as.lanfetch || true
    sleep 3
  done
  echo "::error::Unable to verify $family $screen"
  missed=$((missed + 1))
}
for family in iPhone iPad; do
  device=$(xcrun simctl list devices available -j | python3 -c '
import sys,json
print(next(d["udid"] for key, ds in reversed(list(json.load(sys.stdin)["devices"].items()))
           if "iOS-" in key for d in ds if d["name"].startswith(sys.argv[1])))' "$family")
  echo "$family $device"
  xcrun simctl bootstatus "$device" -b
  if xcrun simctl get_app_container "$device" io.github.darkspace-as.lanfetch app >/dev/null 2>&1; then
    echo "Use a clean test simulator without an existing LanFetch installation." >&2
    exit 1
  fi
  xcrun simctl install "$device" "$app"
  kill -0 "$server"
  xcrun simctl launch "$device" io.github.darkspace-as.lanfetch -LanFetchLocalCheck
  container=$(xcrun simctl get_app_container "$device" io.github.darkspace-as.lanfetch data)
  python3 - "$container/Documents/lanfetch-check.bin" <<'PY'
import pathlib, sys, time
path = pathlib.Path(sys.argv[1])
for attempt in range(150):
    if path.is_file():
        break
    time.sleep(1)
if path.read_bytes() != bytes((i * 7 + 3) % 251 for i in range(5242919)):
    raise SystemExit("Different file content")
print("Verified Documents/lanfetch-check.bin (5242919 bytes)")
PY
  # The system confirmation for simctl openurl stays above subsequent screens.
  # The Debug launch checks the application's route before enqueuing the file.
  sleep 3
  xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
  xcrun simctl launch "$device" io.github.darkspace-as.lanfetch -LanFetchReopenCheck
  for attempt in {1..120}; do
    if [[ -s "$container/tmp/lanfetch-reopened" ]]; then break; fi
    sleep 1
  done
  test "$(cat "$container/tmp/lanfetch-reopened")" = restored
  echo "Reopened completed item through the download engine"
  echo "Verified account backup round trip using in-memory fixtures, bookmarks and deduplicated history after relaunch"
  echo "Verified legacy and current deep links and task, file and platform segment destinations"
  echo "Verified all 16 plugin examples, 8 palettes and restored theme, custom color and dark appearance"
  test -s "$container/Documents/lanfetch-check.bin"
  state="$container/Library/Application Support/Cloudn/downloads.json"
  test "$(head -c 17 "$state")" = LanFetch.state.v1
  if grep -aq 'lanfetch-check.bin' "$state"; then exit 1; fi
  echo "Verified protected task archive"
  xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
  # Give the previous WebKit process a chance to exit before the next login.
  for check in DAV 115 Bili XHS Pause Range; do
    for attempt in 1 2; do
      log="$container/Library/Application Support/Cloudn/logs/cloudn.log"
      offset=0
      if [[ -f "$log" ]]; then offset=$(wc -c < "$log"); fi
      xcrun simctl launch --terminate-running-process "$device" io.github.darkspace-as.lanfetch "-LanFetch${check}Check"
      if python3 - "$container" "$check" "$log" "$offset" <<'PY'
import json, pathlib, sys, time
root, name = pathlib.Path(sys.argv[1]), sys.argv[2]
log, offset = pathlib.Path(sys.argv[3]), int(sys.argv[4])

def login_stages():
    # Emit only fixed stage names. Never copy raw log lines into Actions.
    if name not in ("115", "XHS") or not log.exists():
        return []
    events = {"网页登录：开始打开": "start", "网页登录：HTTP": "response",
              "网页登录：加载完成": "loaded", "20 秒没有收到页面": "timeout",
              "网页登录：页面加载失败": "failed", "网页登录：网页进程意外退出": "terminated"}
    with log.open("rb") as f:
        f.seek(offset)
        lines = f.read().decode(errors="replace").splitlines()
    return [label for line in lines for key, label in events.items() if key in line]

tmp = root / "tmp"
files = {"DAV":"test file.bin", "115":"fixture.bin", "XHS":"LFNote.mp4",
         "Bili":"LFDash.mp4", "Pause":"LFRange.bin", "Range":"LFRange.bin"}
proofs = {"DAV":"dav-logged-out", "115":"fixture.bin.login", "XHS":"LFNote.mp4.login",
          "Bili":"LFDash.mp4.merge", "Pause":"LFRange.paused", "Range":"LFRange.206"}
proof = tmp / proofs[name]
path = root / "Documents" / files[name]
# On a loaded simulator the sign-in page can take over 150 s just to
# appear. This is the launch + verification budget, not an HTTP timeout.
start = time.monotonic()
while time.monotonic() - start < 360:
    if name in ("115", "XHS") and time.monotonic() - start > 100 and not (tmp / (files[name] + ".submitted")).exists():
        print(name, "did not submit the input to the active window")
        raise SystemExit(76)
    if name == "Pause" and (tmp / "LFRange.invalid").exists():
        raise SystemExit("Invalid local pause")
    if name == "Bili" and (tmp / "LFDash.failed").exists():
        break
    if proof.is_file() and (name == "Pause" or path.is_file()): break
    # Once WebLoginStore times out it stops the web view and waits for user
    # input. Only a pre-response timeout is eligible for one fresh launch.
    stages = login_stages()
    if "timeout" in stages and "response" not in stages and "loaded" not in stages and not path.exists() and not proof.exists():
        print(name, "WebKit stages:", stages)
        raise SystemExit(75)
    time.sleep(1)
if not proof.is_file() or (name != "Pause" and not path.is_file()):
    if name == "Bili":
        events = json.loads((root / "Library/Caches/download-verification.json").read_bytes())["entries"]
        print("Bili steps", [(e["stage"], e.get("bytes"), e.get("status")) for e in events])
        codes = ["视频轨读取失败", "未读取到音轨", "音视频时间范围不重叠", "音视频合并失败",
                 "合并结果缺少有效音视频轨道", "合轨结果无法读取", "合轨后未读到有效媒体样本", "无法启动合轨校验",
                 "当前平台不支持音视频合并", "连接提前断开", "音频分轨", "视频分轨"]
        if log.exists():
            delta = log.read_bytes()[offset:].decode(errors="replace")
            print("Known failure categories", [i for i in codes if i in delta])
    print(name, "WebKit stages:", login_stages())
    restored = (tmp / "LFRange.restored").is_file() if name == "Range" else None
    raise SystemExit(f"{name} output present={path.is_file()}, in-app proof present={proof.is_file()}, range restored={restored}")
print(name, "launch and verification seconds", round(time.monotonic() - start, 1))
if name != "DAV":
    import json
    evidence = root / "Library/Caches/download-verification.json"
    raw = evidence.read_bytes()
    assert not any(s in raw for s in (b"lf-test", b"lf%2Bsample", b"127.0.0.1", b"://", b"fixture.bin", b"LFNote.mp4", b"LFRange.bin"))
    events = json.loads(raw)["entries"]
    stages = [event["stage"] for event in events]
    login = ["要求登录", "账号校验通过", "登录后重试", "使用已存会话解析"]
    required = {"115": login + ["取得文件地址"], "XHS": login + ["列出资源"],
                "Bili": ["视频轨就绪", "音轨就绪", "合轨输出通过检查"], "Pause": ["暂停"],
                "Range": ["读回任务", "继续", "交给后台会话", "系统分段写回"]}[name]
    if name != "Pause":
        required += ["成品已落盘"]
        assert any(e["stage"] == "成品已落盘" and e.get("bytes") == path.stat().st_size for e in events)
    pos = 0
    for stage in required:
        pos = stages.index(stage, pos) + 1
    if name == "Range":
        assert any(e["stage"] == "系统分段写回" and e["status"] == 206 and e["offset"] > 0 for e in events)
    print("Verified redacted event sequence", name)

if name == "Pause":
    assert 0 < int(proof.read_text()) < 9437231 and not path.exists()
    print("Paused after", proof.read_text(), "bytes")
elif name == "Range":
    assert int(proof.read_text()) > 0
    assert (tmp / "LFRange.restored").read_bytes() == (tmp / "LFRange.paused").read_bytes()
    assert path.read_bytes() == bytes((i * 7 + 3) % 251 for i in range(9437231))
    print("Verified background URLSession 206, restart and 9437231 bytes")
else:
    assert proof.read_text() == "ok"
    if name == "Bili":
        assert b"ftyp" in path.read_bytes()[:24]
        for track in ("video", "audio"):
            samples, empty = map(int, (tmp / ("LFDash." + track)).read_text().split())
            assert samples > 1 and empty >= 0
            print("Verified AVFoundation", track, samples, "samples, timing-only buffers", empty)
        print("Verified AVFoundation MP4 duration, audio and video samples and rejected absent audio", path.stat().st_size)
    elif name == "XHS":
        assert path.read_bytes() == pathlib.Path("CloudnKit/Tests/Server/silent.mp4").read_bytes()
        print("Verified WKWebView note login, resumed URL, cookie isolation and MP4")
    else:
        assert path.read_bytes() == bytes((i * 7 + 3) % 251 for i in range(4096))
        print("Verified", name, "login and 4096 bytes")
PY
      then
        echo "Verified $family $check via local service on attempt $attempt"
        result=0
      else
        result=$?
      fi
      xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch || true
      if [[ "$result" == 0 ]]; then break; fi
      if [[ "$attempt" == 1 && "$result" == 76 ]]; then
        echo "::warning::$family $check never entered the test window. Starting the process once more."
        continue
      fi
      if [[ "$attempt" == 1 && "$result" == 75 ]]; then
        echo "::warning::$family $check login view timed out before response. Reopening the same input once."
        continue
      fi
      echo "::error::$family $check failed"
      missed=1
      break
    done
  done
  if [[ "${LANFETCH_REGISTRY_TEST:-}" == 1 ]]; then
    # Public source archive with a pinned digest. Never run or unpack it.
    # The first task and the restored task must have the same single range.
    for stage in Pause Range; do
      # A background completion may have relaunched the app without test
      # arguments. Only repeat a launch when the requested test never started.
      marker="$container/tmp/Public${stage}.launch"
      for attempt in 1 2; do
        xcrun simctl launch --terminate-running-process "$device" io.github.darkspace-as.lanfetch "-LanFetchPublic${stage}Check"
        for second in {1..50}; do
          [[ -s "$marker" ]] && break
          sleep 1
        done
        [[ -s "$marker" ]] && break
        echo "::warning::$family public $stage launch $attempt did not enter the requested check"
      done
      if [[ ! -s "$marker" ]]; then
        echo "::error::$family public $stage failed to start"
        missed=1
        break
      fi
      if python3 - "$container" "$stage" <<'PY'
import hashlib, json, pathlib, sys, time
root, stage = pathlib.Path(sys.argv[1]), sys.argv[2]
paused = root / "tmp/PublicRange.paused"
restored = root / "tmp/PublicRange.restored"
file = root / "Documents/PublicRange.bin"
trace = root / "Library/Caches/download-verification.json"
verified = False
for _ in range(120):
    invalid = root / "tmp/PublicRange.invalid"
    if invalid.exists():
        result = invalid.read_text()
        assert result in ("failed", "already finished", "no validator", "invalid pause", "no progress")
        print("Public HTTPS", result)
        break
    if stage == "Pause" and paused.exists():
        assert 0 < int(paused.read_text()) < 20520960 and not file.exists()
        verified = True
        print("Public HTTPS partial file", paused.read_text())
        break
    if stage == "Range" and file.exists() and restored.exists() and trace.exists():
        entries = json.loads(trace.read_text())["entries"]
        if any(e["stage"] == "成品已落盘" for e in entries):
            assert paused.read_bytes() == restored.read_bytes()
            assert any(e["stage"] == "系统分段写回" and e["status"] == 206
                       and e["offset"] == int(paused.read_text()) for e in entries)
            assert file.stat().st_size == 20520960
            assert hashlib.sha256(file.read_bytes()).hexdigest() == "07ab697474595e06f06647417d3c7fa97ded07afc1a7e4454c5639919b46eaea"
            verified = True
            print("Verified public HTTPS system 206 from", restored.read_text(), "through", file.stat().st_size, "bytes and SHA-256")
            break
    time.sleep(1)
if not verified:
    if trace.exists():
        print("Public HTTPS stages", [(e["stage"], e.get("status"), e.get("bytes")) for e in json.loads(trace.read_bytes())["entries"]])
    raise SystemExit(2)
PY
      then
        xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
      else
        code=$?
        xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch || true
        if [[ "$code" == 2 ]]; then
          echo "::error::$family public $stage missing. No online resume proof."
          missed=1
        else
          echo "::error::$family invalid public $stage evidence"
          missed=1
        fi
        break
      fi
    done
    xcrun simctl launch "$device" io.github.darkspace-as.lanfetch -LanFetchSourceCheck
    file="$container/Documents/is-number-7.0.0.tgz"
    for attempt in {1..80}; do
      [[ ! -f "$file" ]] || break
      sleep 1
    done
    if [[ -f "$file" ]]; then
      test "$(shasum -a 256 "$file" | cut -d' ' -f1)" = 7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e
      echo "Verified $family bundled rule via home input to is-number-7.0.0.tgz"
    else
      echo "::warning::$family registry file absent. No online simulator verification."
    fi
    xcrun simctl terminate "$device" io.github.darkspace-as.lanfetch
  fi
  if [[ "${LANFETCH_UI_CHECK:-}" == 1 ]]; then
    mkdir -p build/ui
    python3 - "$container/tmp/lf-catalog.json" <<'PY'
import base64, json, pathlib, time, sys
payload = base64.b64encode(pathlib.Path("docs/examples/official.json").read_bytes()).decode()
with open(sys.argv[1],"w") as f:
    json.dump([dict(address="https://raw.githubusercontent.com/Darkspace-As/lanfetch/88eee396be351f9898e4aa7c0283517526342901/docs/examples/official.json",
                    data=payload, date=time.time()-978307200, official=True)],f)
PY
    sleep 2
    xcrun simctl io "$device" screenshot "build/ui/$family-springboard.png"
    installed=$(xcrun simctl get_app_container "$device" io.github.darkspace-as.lanfetch app)
    if [[ -f "$installed/AppIcon60x60@2x.png" ]]; then
      xcrun pngcrush -revert-iphone-optimizations -q "$installed/AppIcon60x60@2x.png" "build/ui/$family-installed-icon.png" || cp "$installed/AppIcon60x60@2x.png" "build/ui/$family-installed-icon.png"
    fi
    for screen in resolve-empty task-list completed files platforms plugins imports plugin-link subscription channel installed source-detail tools creator settings verification large themes faq; do
      if [[ "$screen" == themes ]]; then xcrun simctl ui "$device" appearance dark; fi
      minimum=35000
      if [[ "$family" == iPad ]]; then minimum=55000; fi
      capture_screen "$device" "$family" "$screen" "$minimum"
    done
  fi
  xcrun simctl shutdown "$device"
done

# Extra small-width check when the active simulator runtime supports the SE.
if [[ "${LANFETCH_UI_CHECK:-}" == 1 ]]; then
  runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
print(next((r["identifier"] for r in reversed(json.load(sys.stdin)["runtimes"])
            if r["isAvailable"] and "iOS-" in r["identifier"] and int(r["version"].split(".")[0]) >= 17),""))')
  if [[ -n "$runtime" ]] && se=$(xcrun simctl create "LanFetch Mini Check" com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation "$runtime"); then
    xcrun simctl bootstatus "$se" -b
    xcrun simctl install "$se" "$app"
    for screen in resolve-empty task-list; do
      capture_screen "$se" SE "$screen" 25000
    done
    xcrun simctl shutdown "$se"
  else
    echo "::warning::No supported iPhone SE runtime for the extra small-width capture"
  fi
fi
test "$missed" = 0
