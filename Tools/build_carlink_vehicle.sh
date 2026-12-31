#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$root/.local/carlink-vehicle"
upstream="$work/upstream"
revision=5bedbd0713d6262c6f58cdbb75e31c2aaca2b598
manifest="$root/Native/CarLinkVehicle/Cargo.toml"

if [[ ! -f "$upstream/rust/oxp-clink/Cargo.toml" ]]; then
    mkdir -p "$upstream"
    git -C "$upstream" init -q
    git -C "$upstream" fetch -q --depth=1 https://github.com/OpenXPlay/OpenXPlay-Stream.git "$revision"
    git -C "$upstream" checkout -q --detach FETCH_HEAD
fi
[[ "$(git -C "$upstream" rev-parse HEAD)" == "$revision" ]]

# The upstream raw TCP connector supplies sockaddr_in.sin_len on macOS.
# iOS uses the same Darwin socket layout.
python3 - "$upstream/rust/oxp-clink/src/bound_socket.rs" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
original = '#[cfg(target_os = "macos")]'
patched = '#[cfg(target_vendor = "apple")]'
if original in source:
    assert source.count(original) == 1
    path.write_text(source.replace(original, patched))
else:
    assert patched in source
PY

python3 - "$upstream/rust/oxp-clink/src/protocol/auth.rs" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
original = '[1, 0x0501, 0x0701, 0x0901].contains(&f.number(1)?)'
patched = '[1, 0x0501, 0x0601, 0x0701, 0x0901].contains(&f.number(1)?)'
if original in source:
    assert source.count(original) == 1
    path.write_text(source.replace(original, patched))
else:
    assert source.count(patched) == 1

# Preserve the upstream M1 version when rebuilding a cached checkout.
source = path.read_text()
alternate_m1 = "(1, V::Varint(0x0901)),"
upstream = "(1, V::Varint(0x0701)),"
if source.count(alternate_m1) + source.count(upstream) != 1:
    raise RuntimeError("unexpected CarLink M1 layout")
if alternate_m1 in source:
    path.write_text(source.replace(alternate_m1, upstream))
if path.read_text().count(upstream) != 1:
    raise RuntimeError("expected AUTH request version 0x0701")
# CarBridge carlink.proto AuthRequest fields 10/11, sent on both pairing paths.
source = path.read_text()
anchor = "(9, V::Varint(confirmed as u64)),"
modes = anchor + """
            (10, V::Varint(1 | 256 | 512)),
            (11, V::Bytes(self.name.as_bytes().to_vec())),"""
if source.count(anchor) != 1:
    raise RuntimeError("unexpected AUTH capability layout")
if modes not in source:
    if "(10, V::" in source or "(11, V::" in source:
        raise RuntimeError("upstream already advertises AUTH capabilities")
    path.write_text(source.replace(anchor, modes))
print("Leapmotor: AUTH workModes=769 productName=device name")
print("Leapmotor: verified AUTH M1 field 1 = 0x0701")
PY

# 此 iPhone 输出没有 AAC 媒体入口，声音走蓝牙；不能在 WFD/PMT 宣告一个永远不发送的音轨。
python3 - "$upstream/rust/oxp-clink/src/wfd.rs" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
original = '        self.decoders = supported;'
patched = '        self.audio = false; // QiYuan Link: video-only transport, audio stays on Bluetooth.\n' + original
if patched not in source:
    assert source.count(original) == 1
    path.write_text(source.replace(original, patched))
else:
    assert source.count(patched) == 1
PY

sips -Z 128 "$root/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png" --out "$upstream/rust/oxp-clink/src/qiyuan_icon.png"
test "$(stat -f%z "$upstream/rust/oxp-clink/src/qiyuan_icon.png")" -le 65536
# 生成真实匹配的启动素材与集成测试帧；不得移除媒体工作线程的尺寸一致性检查。
if [[ -z "${FFMPEG:-}" ]]; then
    swiftc -swift-version 5 -parse-as-library "$root"/Sources/TDSCarKitCore/{Binary,Localization,AnnexB,VideoCodec}.swift \
    "$root"/App/{NinebotProtocol,NinebotH264Encoder,TailingH264Decoder}.swift "$root/Tools/CarLinkPlaceholder.swift" -o "$work/make-placeholder"
fi
resources="$upstream/kotlin/clink/src/main/resources"
for size in 1280x640 1280x600 1920x900 2560x1200; do
    for fps in 30 60; do
        suffix="$size"
        if [[ $fps == 60 ]]; then suffix="$size-60"; fi
        if [[ -z "${FFMPEG:-}" ]]; then
            "$work/make-placeholder" "$resources/qiyuan-placeholder-$suffix.h264" \
                "$resources/qiyuan-live-$suffix.h264" "${size%x*}" "${size#*x}" "$fps"
            continue
        fi
        case "$size:$fps" in
            1920x900:30) level=4.0 ;; 1920x900:60) level=4.2 ;;
            2560x1200:30) level=5.0 ;; 2560x1200:60) level=5.1 ;;
            *:60) level=3.2 ;; *) level=3.1 ;;
        esac
        for clip in placeholder live; do
            input="color=c=0x101C30:s=$size:r=$fps"
            for dx in -60 -12 36; do
                input+=",drawbox=x=iw/2+($dx):y=ih/2-12:w=24:h=24:color=0x52DCC5:t=fill"
            done
            if [[ "$clip" == live ]]; then input="color=c=0x46b41e:s=$size:r=$fps"; fi
            "$FFMPEG" -v error -y -f lavfi -i "$input" -frames:v "$fps" -an \
              -c:v libx264 -profile:v baseline -level:v "$level" -pix_fmt yuv420p -x264-params "aud=1:keyint=$fps:bframes=0" \
              "$resources/qiyuan-$clip-$suffix.h264"
        done
    done
done
python3 "$root/Tools/patch_carlink_shutdown.py" "$upstream"
python3 "$root/Tools/patch_carlink_control.py" "$upstream"
python3 "$root/Tools/patch_carlink_display.py" "$upstream"

export CARGO_TARGET_DIR="$work/target"
cargo build --locked --release --manifest-path "$manifest" --target aarch64-apple-ios
cat > "$work/output.xcconfig.tmp" <<'EOF'
CARLINK_VEHICLE_SWIFT_FLAGS[sdk=iphoneos*] = CARLINK_VEHICLE
CARLINK_VEHICLE_LINK_FLAGS[sdk=iphoneos*] = "$(SRCROOT)/.local/carlink-vehicle/target/aarch64-apple-ios/release/libcarwithin_carlink_vehicle.a" -lresolv -liconv -framework Security -framework SystemConfiguration
EOF
mv "$work/output.xcconfig.tmp" "$work/output.xcconfig"
