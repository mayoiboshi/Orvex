#!/usr/bin/env bash
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

TEAM_ID="B42C727YGN"
BUNDLE_ID_PROD="dev.orvex.orvex.rn"
BUNDLE_ID_TEST="dev.orvex.orvex.rn.test"
AGENT_LABEL="dev.orvex.resign"
STATE_DIR="${ORVEX_RESIGN_STATE_DIR:-$HOME/.local/state/orvex-resign}"
STATE_FILE="$STATE_DIR/state.json"
TRIGGER_IN_DIR="$STATE_DIR/trigger-in"
TRIGGER_OUT_DIR="$STATE_DIR/trigger-out"
LOCK_DIR="/tmp/orvex-resign.lock"

VARIANT="prod"
THRESHOLD_HOURS=48
FORCE=0
REBUILD=0
VIA_AGENT=0
SHOW_STATUS=0
DAEMON_RUN=0
SAVE_SNAPSHOT_VARIANT=""
SAVE_SNAPSHOT_PATH=""
DEVICES_RAW=""

usage() {
  cat <<'EOF'
Usage: scripts/resign-lan.sh [options]
  --variant prod|test|both        Target app variant (default: prod)
  --device <UDID[,UDID...]>       Explicit target device UDID(s); default: all connected/available physical devices
  --threshold-hours <N>           Skip resign when remaining profile lifetime > N hours (default: 48)
  --force                         Force refresh 7-day profile and resign regardless of remaining lifetime
  --rebuild                       Run full incremental make install-device-release / install-device-fast
  --via-agent                     Forward request to Aqua LaunchAgent if installed (avoids SSH keychain prompt)
  --save-snapshot <prod|test> <app_path>
                                  Cache an existing built OrvexRN.app bundle for fast future resigns
  --status                        Print snapshot and per-device expiration status
  -h, --help                      Show help
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --variant)
      VARIANT="${2:-}"; shift 2 ;;
    --device)
      DEVICES_RAW="${DEVICES_RAW:+$DEVICES_RAW,}${2:-}"; shift 2 ;;
    --threshold-hours)
      THRESHOLD_HOURS="${2:-48}"; shift 2 ;;
    --force)
      FORCE=1; shift ;;
    --rebuild)
      REBUILD=1; shift ;;
    --via-agent)
      VIA_AGENT=1; shift ;;
    --status)
      SHOW_STATUS=1; shift ;;
    --daemon-run)
      DAEMON_RUN=1; shift ;;
    --save-snapshot)
      SAVE_SNAPSHOT_VARIANT="${2:-}"
      SAVE_SNAPSHOT_PATH="${3:-}"
      shift 3 ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2 ;;
  esac
done

case "$VARIANT" in
  prod|test|both) ;;
  *) echo "Invalid --variant: $VARIANT (expected prod|test|both)" >&2; exit 2 ;;
esac

mkdir -p "$STATE_DIR" "$TRIGGER_IN_DIR" "$TRIGGER_OUT_DIR"

bundle_id_for_variant() {
  if [ "$1" = "test" ]; then
    echo "$BUNDLE_ID_TEST"
  else
    echo "$BUNDLE_ID_PROD"
  fi
}

display_name_for_variant() {
  if [ "$1" = "test" ]; then
    echo "OrvexRN Test (test)"
  else
    echo "Orvex (prod)"
  fi
}

inspect_profile_json() {
  local profile_path="$1"
  python3 - "$profile_path" <<'PY'
import datetime, json, plistlib, subprocess, sys
path = sys.argv[1]
raw = subprocess.check_output(["security", "cms", "-D", "-i", path], stderr=subprocess.DEVNULL)
plist = plistlib.loads(raw)
ent = plist.get("Entitlements") or {}
def to_utc(dt):
    if not dt:
        return None
    return dt if dt.tzinfo is not None else dt.replace(tzinfo=datetime.timezone.utc)
exp = to_utc(plist.get("ExpirationDate"))
cre = to_utc(plist.get("CreationDate"))
print(json.dumps({
    "appId": ent.get("application-identifier", ""),
    "name": plist.get("Name", ""),
    "uuid": plist.get("UUID", ""),
    "createdAtIso": cre.isoformat() if cre else "",
    "expiresAtIso": exp.isoformat() if exp else "",
    "expiresAtEpoch": int(exp.timestamp()) if exp else 0,
}))
PY
}

extract_profile_entitlements() {
  local profile_path="$1"
  local out_plist="$2"
  security cms -D -i "$profile_path" 2>/dev/null | plutil -extract Entitlements xml1 -o "$out_plist" -
}

save_snapshot() {
  local var="$1"
  local src_app="$2"
  case "$var" in
    prod|test) ;;
    *) echo "Invalid snapshot variant: $var" >&2; exit 2 ;;
  esac
  if [ ! -d "$src_app" ] || [ ! -f "$src_app/embedded.mobileprovision" ]; then
    echo "Snapshot source app or embedded.mobileprovision missing: $src_app" >&2
    exit 1
  fi
  local snap_dir="$STATE_DIR/snapshots/$var"
  local snap_tmp="$snap_dir/OrvexRN.app.tmp.$$"
  local snap_dst="$snap_dir/OrvexRN.app"
  mkdir -p "$snap_dir"
  rm -rf "$snap_tmp"
  ditto "$src_app" "$snap_tmp"
  rm -rf "$snap_dst"
  mv "$snap_tmp" "$snap_dst"

  local prof_json
  prof_json="$(inspect_profile_json "$snap_dst/embedded.mobileprovision")"
  python3 - "$STATE_FILE" "$var" "$snap_dst" "$prof_json" <<'PY'
import json, os, sys, time
state_file, var, snap_dst, prof_raw = sys.argv[1:5]
prof = json.loads(prof_raw)
state = {}
if os.path.exists(state_file):
    try:
        with open(state_file, "r", encoding="utf-8") as f:
            state = json.load(f)
    except Exception:
        state = {}
snapshots = state.setdefault("snapshots", {})
snapshots[var] = {
    "appPath": snap_dst,
    "appId": prof.get("appId", ""),
    "expiresAtIso": prof.get("expiresAtIso", ""),
    "expiresAtEpoch": int(prof.get("expiresAtEpoch", 0)),
    "savedAtEpoch": int(time.time()),
}
tmp = f"{state_file}.tmp.{os.getpid()}"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(state, f, indent=2, ensure_ascii=False)
os.replace(tmp, state_file)
PY
  echo "Saved $var snapshot -> $snap_dst"
}

if [ -n "$SAVE_SNAPSHOT_VARIANT" ]; then
  save_snapshot "$SAVE_SNAPSHOT_VARIANT" "$SAVE_SNAPSHOT_PATH"
  exit 0
fi

# Handle --via-agent before acquiring the resign lock so LaunchAgent does not deadlock.
if [ "$VIA_AGENT" -eq 1 ] && [ "$DAEMON_RUN" -eq 0 ]; then
  if launchctl list "$AGENT_LABEL" >/dev/null 2>&1; then
    req_id="req-$(date +%s)-$$"
    req_tmp="$TRIGGER_IN_DIR/request.json.tmp.$$"
    req_file="$TRIGGER_IN_DIR/request.json"
    result_file="$TRIGGER_OUT_DIR/result.json"
    python3 - "$req_tmp" "$req_id" "$VARIANT" "$THRESHOLD_HOURS" "$FORCE" "$REBUILD" "$DEVICES_RAW" <<'PY'
import json, sys
out, req_id, variant, thresh, force, rebuild, devices = sys.argv[1:8]
with open(out, "w", encoding="utf-8") as f:
    json.dump({
        "requestId": req_id,
        "variant": variant,
        "thresholdHours": int(thresh),
        "force": bool(int(force)),
        "rebuild": bool(int(rebuild)),
        "devices": devices,
    }, f)
PY
    mv "$req_tmp" "$req_file"
    deadline=$(( $(date +%s) + 180 ))
    while [ "$(date +%s)" -le "$deadline" ]; do
      if [ -f "$result_file" ]; then
        parsed="$(python3 - "$result_file" "$req_id" <<'PY'
import json, sys
path, req_id = sys.argv[1:3]
try:
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    sys.exit(1)
if data.get("requestId") != req_id:
    sys.exit(1)
print(data.get("exitCode", 1))
print(data.get("message", ""))
PY
        )" || parsed=""
        if [ -n "$parsed" ]; then
          code="$(printf '%s\n' "$parsed" | head -n 1)"
          msg="$(printf '%s\n' "$parsed" | tail -n +2)"
          [ -n "$msg" ] && printf '%s\n' "$msg"
          exit "${code:-1}"
        fi
      fi
      sleep 0.4
    done
    echo "⚠️ Mac 后台续签代理等待超时（180s），请查看日志：$STATE_DIR/agent.log"
    exit 1
  fi
fi

# --daemon-run can either handle a trigger request.json or run the scheduled check.
DAEMON_REQ_ID=""
if [ "$DAEMON_RUN" -eq 1 ]; then
  req_file="$TRIGGER_IN_DIR/request.json"
  if [ -f "$req_file" ]; then
    req_parsed="$(python3 - "$req_file" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    d = json.load(f)
print(d.get("requestId", ""))
print(d.get("variant", "prod"))
print(int(d.get("thresholdHours", 48)))
print(1 if d.get("force") else 0)
print(1 if d.get("rebuild") else 0)
print(d.get("devices", ""))
PY
    )" || req_parsed=""
    rm -f "$req_file"
    if [ -n "$req_parsed" ]; then
      DAEMON_REQ_ID="$(printf '%s\n' "$req_parsed" | sed -n '1p')"
      VARIANT="$(printf '%s\n' "$req_parsed" | sed -n '2p')"
      THRESHOLD_HOURS="$(printf '%s\n' "$req_parsed" | sed -n '3p')"
      FORCE="$(printf '%s\n' "$req_parsed" | sed -n '4p')"
      REBUILD="$(printf '%s\n' "$req_parsed" | sed -n '5p')"
      DEVICES_RAW="$(printf '%s\n' "$req_parsed" | sed -n '6p')"
    fi
  elif [ -f "$STATE_DIR/agent-config.json" ]; then
    VARIANT="$(python3 - "$STATE_DIR/agent-config.json" <<'PY'
import json, sys
try:
    with open(sys.argv[1], "r", encoding="utf-8") as f:
        print(json.load(f).get("variant", "prod"))
except Exception:
    print("prod")
PY
    )"
  fi
fi

if [ "$SHOW_STATUS" -eq 1 ]; then
  python3 - "$STATE_FILE" "$STATE_DIR/agent.log" <<'PY'
import datetime, json, os, sys, time
path, log_path = sys.argv[1:3]
def fmt_local(epoch, fallback_iso):
    if epoch:
        return datetime.datetime.fromtimestamp(int(epoch)).astimezone().strftime("%Y-%m-%d %H:%M")
    return fallback_iso
if not os.path.exists(path):
    print("暂无续签状态记录（尚未生成 snapshot 或执行过续签）。")
else:
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)
    now = int(time.time())
    print("== 本地快照 ==")
    for var, info in (data.get("snapshots") or {}).items():
        exp = int(info.get("expiresAtEpoch", 0))
        rem_h = (exp - now) / 3600.0 if exp else 0.0
        exp_str = fmt_local(exp, info.get("expiresAtIso", ""))
        print(f"  [{var}] {info.get('appId')} | 过期: {exp_str} (剩余 {rem_h/24:.1f} 天) | {info.get('appPath')}")
    print("== 已记录设备 ==")
    for udid, dev in (data.get("devices") or {}).items():
        name = dev.get("name") or udid
        parts = []
        for var in ("prod", "test"):
            if var in dev:
                exp = int(dev[var].get("expiresAtEpoch", 0))
                rem_d = (exp - now) / 86400.0 if exp else 0.0
                exp_str = fmt_local(exp, dev[var].get("expiresAtIso", ""))
                parts.append(f"{var}: 剩余 {rem_d:.1f} 天 (至 {exp_str})")
        print(f"  {name} ({udid}): " + (" | ".join(parts) if parts else "无记录"))
if os.path.exists(log_path):
    with open(log_path, "r", encoding="utf-8", errors="replace") as f:
        lines = [line.rstrip("\n") for line in f if line.strip()]
    if lines:
        print("== 最近巡检日志 ==")
        for line in lines[-5:]:
            print(f"  {line}")
PY
  exit 0
fi

acquire_lock() {
  local attempts=0
  while ! mkdir "$LOCK_DIR" 2>/dev/null; do
    if [ -f "$LOCK_DIR/pid" ]; then
      local old_pid
      old_pid="$(cat "$LOCK_DIR/pid" 2>/dev/null || true)"
      if [ -n "$old_pid" ] && ! kill -0 "$old_pid" 2>/dev/null; then
        rm -rf "$LOCK_DIR"
        continue
      fi
    fi
    attempts=$((attempts + 1))
    if [ "$attempts" -ge 30 ]; then
      echo "⚠️ 另一个续签任务正在运行，请稍后重试。" >&2
      return 1
    fi
    sleep 1
  done
  printf '%s\n' "$$" > "$LOCK_DIR/pid"
}

WORK_ROOT=""
cleanup() {
  if [ -n "$WORK_ROOT" ] && [ -d "$WORK_ROOT" ]; then
    rm -rf "$WORK_ROOT"
  fi
  if [ -f "$LOCK_DIR/pid" ] && [ "$(cat "$LOCK_DIR/pid" 2>/dev/null || true)" = "$$" ]; then
    rm -rf "$LOCK_DIR"
  fi
}
trap cleanup EXIT

acquire_lock

list_available_devices() {
  xcrun devicectl list devices 2>/dev/null | python3 -c '
import re, sys
for line in sys.stdin:
    if "physical" not in line or "unavailable" in line:
        continue
    if "connected" not in line and "available" not in line:
        continue
    m = re.search(r"([0-9A-F]{8}-[0-9A-F]{16})", line)
    if m:
        udid = m.group(1)
        name = re.split(r"\s{2,}", line.strip())[0]
        print(f"{udid}\t{name}")
'
}

resolve_targets() {
  local available
  available="$(list_available_devices)"
  if [ -n "$DEVICES_RAW" ]; then
    local IFS=','
    for raw_udid in $DEVICES_RAW; do
      local clean_udid
      clean_udid="$(printf '%s' "$raw_udid" | tr -d '[:space:]')"
      [ -z "$clean_udid" ] && continue
      local found_name
      found_name="$(printf '%s\n' "$available" | awk -F'\t' -v u="$clean_udid" '$1==u {print $2; exit}')"
      printf '%s\t%s\n' "$clean_udid" "${found_name:-$clean_udid}"
    done
  else
    printf '%s\n' "$available" | sed '/^$/d'
  fi
}

min_remaining_hours_for_variant() {
  local var="$1"
  shift
  python3 - "$STATE_FILE" "$var" "$@" <<'PY'
import json, os, sys, time
state_file, var = sys.argv[1:3]
udids = sys.argv[3:]
now = int(time.time())
state = {}
if os.path.exists(state_file):
    try:
        with open(state_file, "r", encoding="utf-8") as f:
            state = json.load(f)
    except Exception:
        state = {}
devices = state.get("devices") or {}
snaps = state.get("snapshots") or {}
snap_exp = int((snaps.get(var) or {}).get("expiresAtEpoch", 0))
mins = []
for u in udids:
    rec = (devices.get(u) or {}).get(var) or {}
    exp = int(rec.get("expiresAtEpoch", 0)) or snap_exp
    if exp <= 0:
        mins.append(-1.0)
    else:
        mins.append((exp - now) / 3600.0)
print(f"{min(mins) if mins else -1.0:.2f}")
PY
}

ensure_snapshot_exists() {
  local var="$1"
  local snap_app="$STATE_DIR/snapshots/$var/OrvexRN.app"
  if [ -d "$snap_app" ] && [ -f "$snap_app/Info.plist" ]; then
    return 0
  fi
  local fallback=""
  if [ "$var" = "test" ]; then
    fallback="$REPO_ROOT/build/DerivedData/Build/Products/Test-iphoneos/OrvexRN.app"
  else
    fallback="$REPO_ROOT/build/DerivedData/Build/Products/Release-iphoneos/OrvexRN.app"
  fi
  if [ -d "$fallback" ] && [ -f "$fallback/embedded.mobileprovision" ]; then
    local bid
    bid="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$fallback/Info.plist" 2>/dev/null || true)"
    local expected_bid
    expected_bid="$(bundle_id_for_variant "$var")"
    if [ "$bid" = "$expected_bid" ]; then
      save_snapshot "$var" "$fallback" >/dev/null
      return 0
    fi
  fi
  return 1
}

purge_cached_profiles_for_app_id() {
  local target_app_id="$1"
  python3 - "$target_app_id" <<'PY'
import glob, os, plistlib, subprocess, sys
target = sys.argv[1]
roots = [
    os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles/*.mobileprovision"),
    os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles/*.mobileprovision"),
]
for pattern in roots:
    for p in glob.glob(pattern):
        try:
            raw = subprocess.check_output(["security", "cms", "-D", "-i", p], stderr=subprocess.DEVNULL)
            ent = plistlib.loads(raw).get("Entitlements") or {}
            if ent.get("application-identifier") == target:
                os.remove(p)
        except Exception:
            pass
PY
}

fetch_fresh_profile() {
  local var="$1"
  shift
  local udids=("$@")
  local bundle_id
  bundle_id="$(bundle_id_for_variant "$var")"
  local target_app_id="${TEAM_ID}.${bundle_id}"

  # Remove cached provisioning profiles for this exact App ID so Xcode issues a fresh 7-day profile.
  purge_cached_profiles_for_app_id "$target_app_id"

  local fetcher_dir="$STATE_DIR/profile-fetcher"
  local fetcher_dd="$STATE_DIR/profile-fetcher-dd"
  local scheme_path="$fetcher_dir/ProfileFetcher.xcodeproj/xcshareddata/xcschemes/ProfileFetcher.xcscheme"
  if [ ! -f "$fetcher_dir/ProfileFetcher.xcodeproj/project.pbxproj" ] || [ ! -f "$scheme_path" ]; then
    mkdir -p "$fetcher_dir/ProfileFetcher"
    cat > "$fetcher_dir/ProfileFetcher/main.m" <<'OBJC'
int main(void) { return 0; }
OBJC
    python3 - "$fetcher_dir/ProfileFetcher.xcodeproj/project.pbxproj" "$scheme_path" "$TEAM_ID" <<'PY'
import os, sys
pbx_path, scheme_path, team_id = sys.argv[1:4]
os.makedirs(os.path.dirname(pbx_path), exist_ok=True)
os.makedirs(os.path.dirname(scheme_path), exist_ok=True)
pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{
		AA0000010000000000000001 /* main.m in Sources */ = {{isa = PBXBuildFile; fileRef = AA0000020000000000000001 /* main.m */; }};
		AA0000020000000000000001 /* main.m */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.c.objc; path = ProfileFetcher/main.m; sourceTree = "<group>"; }};
		AA0000030000000000000001 /* ProfileFetcher.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ProfileFetcher.app; sourceTree = BUILT_PRODUCTS_DIR; }};
		AA0000040000000000000001 /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				AA0000010000000000000001 /* main.m in Sources */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		AA0000050000000000000001 = {{
			isa = PBXGroup;
			children = (
				AA0000020000000000000001 /* main.m */,
				AA0000030000000000000001 /* ProfileFetcher.app */,
			);
			sourceTree = "<group>";
		}};
		AA0000060000000000000001 /* ProfileFetcher */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = AA0000070000000000000001;
			buildPhases = (
				AA0000040000000000000001 /* Sources */,
			);
			buildRules = ();
			dependencies = ();
			name = ProfileFetcher;
			productName = ProfileFetcher;
			productReference = AA0000030000000000000001 /* ProfileFetcher.app */;
			productType = "com.apple.product-type.application";
		}};
		AA0000080000000000000001 /* Project object */ = {{
			isa = PBXProject;
			buildConfigurationList = AA0000090000000000000001;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (en);
			mainGroup = AA0000050000000000000001;
			productRefGroup = AA0000050000000000000001;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				AA0000060000000000000001 /* ProfileFetcher */,
			);
		}};
		AA00000A0000000000000001 /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_OBJC_ARC = YES;
				CODE_SIGN_STYLE = Automatic;
				DEVELOPMENT_TEAM = {team_id};
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = ProfileFetcher;
				IPHONEOS_DEPLOYMENT_TARGET = 26.0;
				MARKETING_VERSION = 1.0;
				CURRENT_PROJECT_VERSION = 1;
				PRODUCT_BUNDLE_IDENTIFIER = dev.orvex.orvex.rn;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SDKROOT = iphoneos;
				SUPPORTED_PLATFORMS = iphoneos;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release;
		}};
		AA00000B0000000000000001 /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				SDKROOT = iphoneos;
			}};
			name = Release;
		}};
		AA0000070000000000000001 = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				AA00000A0000000000000001 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		AA0000090000000000000001 = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				AA00000B0000000000000001 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
	}};
	rootObject = AA0000080000000000000001 /* Project object */;
}}
"""
with open(pbx_path, "w", encoding="utf-8") as f:
    f.write(pbx)

scheme = """<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="NO" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">
        <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="AA0000060000000000000001" BuildableName="ProfileFetcher.app" BlueprintName="ProfileFetcher" ReferencedContainer="container:ProfileFetcher.xcodeproj"/>
      </BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
</Scheme>
"""
with open(scheme_path, "w", encoding="utf-8") as f:
    f.write(scheme)
PY
  fi

  local out_profile="$fetcher_dd/Build/Products/Release-iphoneos/ProfileFetcher.app/embedded.mobileprovision"
  rm -f "$out_profile"
  for target_udid in "${udids[@]}"; do
    if [ -f "$out_profile" ] && \
       security cms -D -i "$out_profile" 2>/dev/null | grep -q "$target_app_id" && \
       security cms -D -i "$out_profile" 2>/dev/null | grep -q "$target_udid"; then
      continue
    fi
    if [ -f "$out_profile" ]; then
      purge_cached_profiles_for_app_id "$target_app_id"
    fi
    xcodebuild -quiet \
      -project "$fetcher_dir/ProfileFetcher.xcodeproj" \
      -scheme ProfileFetcher \
      -configuration Release \
      -destination "id=$target_udid" \
      -derivedDataPath "$fetcher_dd" \
      -allowProvisioningUpdates \
      CODE_SIGN_STYLE=Automatic \
      CODE_SIGN_IDENTITY="Apple Development" \
      DEVELOPMENT_TEAM="$TEAM_ID" \
      PRODUCT_BUNDLE_IDENTIFIER="$bundle_id" \
      build >&2 || return 1
  done

  if [ ! -f "$out_profile" ]; then
    echo "ProfileFetcher 未生成 embedded.mobileprovision" >&2
    return 1
  fi
  local prof_app_id
  prof_app_id="$(inspect_profile_json "$out_profile" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("appId",""))')"
  if [ "$prof_app_id" != "$target_app_id" ]; then
    echo "拉取到的描述文件 AppID 不匹配: $prof_app_id != $target_app_id" >&2
    return 1
  fi
  echo "$out_profile"
}

resolve_signing_sha() {
  local sha
  sha="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}')"
  if [ -z "$sha" ]; then
    echo "本机钥匙串未找到有效的 Apple Development 签名证书（可能已锁屏，请用 LaunchAgent 或先解锁钥匙串）" >&2
    return 1
  fi
  echo "$sha"
}

record_device_install() {
  local var="$1"
  local udid="$2"
  local dev_name="$3"
  local prof_json="$4"
  python3 - "$STATE_FILE" "$var" "$udid" "$dev_name" "$prof_json" <<'PY'
import json, os, sys, time
state_file, var, udid, dev_name, prof_raw = sys.argv[1:6]
prof = json.loads(prof_raw)
state = {}
if os.path.exists(state_file):
    try:
        with open(state_file, "r", encoding="utf-8") as f:
            state = json.load(f)
    except Exception:
        state = {}
devices = state.setdefault("devices", {})
entry = devices.setdefault(udid, {})
entry["name"] = dev_name or entry.get("name") or udid
entry[var] = {
    "installedAtEpoch": int(time.time()),
    "expiresAtEpoch": int(prof.get("expiresAtEpoch", 0)),
    "expiresAtIso": prof.get("expiresAtIso", ""),
}
tmp = f"{state_file}.tmp.{os.getpid()}"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(state, f, indent=2, ensure_ascii=False)
os.replace(tmp, state_file)
PY
}

resign_and_install_variant() {
  local var="$1"
  local targets_tsv="$2"
  local label
  label="$(display_name_for_variant "$var")"

  local udids=()
  while IFS=$'\t' read -r udid _name; do
    [ -n "$udid" ] && udids+=("$udid")
  done <<< "$targets_tsv"

  if [ "${#udids[@]}" -eq 0 ]; then
    echo "⚠️ 当前无在线物理设备（跳过 ${label}）"
    return 1
  fi

  local min_hours
  min_hours="$(min_remaining_hours_for_variant "$var" "${udids[@]}")"
  local need_resign
  need_resign="$(python3 - "$min_hours" "$THRESHOLD_HOURS" "$FORCE" <<'PY'
import sys
min_h, thresh, force = float(sys.argv[1]), float(sys.argv[2]), int(sys.argv[3])
print(1 if (force or min_h < 0 or min_h <= thresh) else 0)
PY
  )"

  if [ "$need_resign" -eq 0 ]; then
    local rem_days
    rem_days="$(python3 - "$min_hours" <<'PY'
import sys
print(f"{float(sys.argv[1])/24.0:.1f}")
PY
    )"
    echo "✅ $label 仍剩 ${rem_days} 天（> ${THRESHOLD_HOURS}h），无需续签"
    return 0
  fi

  if [ "$REBUILD" -eq 1 ]; then
    local target_arg
    target_arg="$(printf '%s' "${udids[*]}" | tr ' ' '\n' | head -n 1)"
    if [ "$var" = "test" ]; then
      make -C "$REPO_ROOT" install-device-fast DEVICE="$target_arg"
    else
      make -C "$REPO_ROOT" install-device-release DEVICE="$target_arg"
    fi
    return $?
  fi

  if ! ensure_snapshot_exists "$var"; then
    echo "❌ 未找到 $label 本地快照，请先执行一次 $([ "$var" = "test" ] && echo 'make install-device-fast' || echo 'make install-device-release')" >&2
    return 1
  fi

  local snap_app="$STATE_DIR/snapshots/$var/OrvexRN.app"
  local fresh_profile
  fresh_profile="$(fetch_fresh_profile "$var" "${udids[@]}")" || return 1
  local sign_sha
  sign_sha="$(resolve_signing_sha)" || return 1

  WORK_ROOT="/tmp/orvex-resign-work-$$-$var"
  rm -rf "$WORK_ROOT"
  mkdir -p "$WORK_ROOT"
  local work_app="$WORK_ROOT/OrvexRN.app"
  local entitlements_plist="$WORK_ROOT/entitlements.plist"

  ditto "$snap_app" "$work_app" || return 1
  cp "$fresh_profile" "$work_app/embedded.mobileprovision" || return 1
  extract_profile_entitlements "$fresh_profile" "$entitlements_plist" || return 1

  if [ -d "$work_app/Frameworks" ]; then
    while IFS= read -r fw; do
      [ -z "$fw" ] && continue
      codesign --force --sign "$sign_sha" --timestamp=none "$fw" || return 1
    done < <(find "$work_app/Frameworks" -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \))
  fi

  codesign --force --sign "$sign_sha" --entitlements "$entitlements_plist" --timestamp=none "$work_app" || return 1
  codesign --verify --deep --strict "$work_app" || return 1

  save_snapshot "$var" "$work_app" >/dev/null || return 1
  local prof_json
  prof_json="$(inspect_profile_json "$work_app/embedded.mobileprovision")"
  local exp_pretty
  exp_pretty="$(python3 - "$prof_json" <<'PY'
import datetime, json, sys
iso = json.loads(sys.argv[1]).get("expiresAtIso", "")
if iso:
    dt = datetime.datetime.fromisoformat(iso).astimezone()
    print(dt.strftime("%m-%d %H:%M"))
PY
  )"

  local ok_names=()
  local fail_names=()
  while IFS=$'\t' read -r udid dev_name; do
    [ -z "$udid" ] && continue
    if xcrun devicectl device install app --device "$udid" "$work_app" >/dev/null 2>&1; then
      record_device_install "$var" "$udid" "$dev_name" "$prof_json"
      ok_names+=("$dev_name")
    else
      fail_names+=("$dev_name")
    fi
  done <<< "$targets_tsv"

  rm -rf "$WORK_ROOT"
  WORK_ROOT=""

  if [ "${#ok_names[@]}" -eq 0 ]; then
    echo "❌ $label 重签成功但安装失败（设备可能已锁屏或断开）：${fail_names[*]}" >&2
    return 1
  elif [ "${#fail_names[@]}" -gt 0 ]; then
    echo "⚠️ $label 已续签至 ${exp_pretty}（已装: ${ok_names[*]}；未装: ${fail_names[*]}）"
  else
    echo "✅ $label 已极速续签至 ${exp_pretty}（设备: ${ok_names[*]}）"
  fi
  return 0
}

run_main() {
  local targets_tsv
  targets_tsv="$(resolve_targets)"
  if [ -z "$targets_tsv" ]; then
    echo "⚠️ 当前未发现已连接的物理 iPhone / iPad，请确认设备已解锁并与 Mac 同 Wi-Fi"
    return 1
  fi

  local variants=()
  if [ "$VARIANT" = "both" ]; then
    variants=("prod" "test")
  else
    variants=("$VARIANT")
  fi

  local summaries=()
  local overall_rc=0
  for var in "${variants[@]}"; do
    local line
    if line="$(resign_and_install_variant "$var" "$targets_tsv" 2>&1)"; then
      summaries+=("$line")
    else
      overall_rc=1
      summaries+=("$line")
    fi
  done

  printf '%s\n' "${summaries[@]}"
  return "$overall_rc"
}

OUTPUT=""
EXIT_CODE=0
OUTPUT="$(run_main)" || EXIT_CODE=$?
if [ "$DAEMON_RUN" -eq 1 ]; then
  log_ts="$(date '+%Y-%m-%d %H:%M:%S')"
  log_src="schedule"
  [ -n "$DAEMON_REQ_ID" ] && log_src="shortcut"
  while IFS= read -r out_line; do
    [ -z "$out_line" ] && continue
    printf '[%s] [%s] %s\n' "$log_ts" "$log_src" "$out_line"
  done <<< "$OUTPUT"
else
  printf '%s\n' "$OUTPUT"
fi

if [ -n "$DAEMON_REQ_ID" ]; then
  res_tmp="$TRIGGER_OUT_DIR/result.json.tmp.$$"
  python3 - "$res_tmp" "$DAEMON_REQ_ID" "$EXIT_CODE" "$OUTPUT" <<'PY'
import json, sys, time
out, req_id, code, msg = sys.argv[1:5]
with open(out, "w", encoding="utf-8") as f:
    json.dump({
        "requestId": req_id,
        "exitCode": int(code),
        "message": msg.strip(),
        "completedAtEpoch": int(time.time()),
    }, f, ensure_ascii=False)
PY
  mv "$res_tmp" "$TRIGGER_OUT_DIR/result.json"
fi

exit "$EXIT_CODE"
