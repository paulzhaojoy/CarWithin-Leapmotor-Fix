"""A10: use one session canvas for the WFD extension, app bounds and placeholder."""
from pathlib import Path
import sys

def replace_once(path, original, replacement):
    """只修改固定上游的单个位置，重复构建时保留同一结果。"""
    source = path.read_text(encoding="utf-8")
    if replacement in source:
        assert source.count(replacement) == 1
        return
    assert source.count(original) == 1, f"Unexpected upstream startup layout: {path.name}"
    path.write_text(source.replace(original, replacement), encoding="utf-8")


upstream = Path(sys.argv[1])
src = upstream / "rust/oxp-clink/src"
# Use CEA 720p60 only if the peer advertises it. Preserve the actual decoder list.
wfd = src / "wfd.rs"
marker = '        self.mode = selected.ok_or("projection_timing_mismatch")?;'
text = wfd.read_text(encoding="utf-8")
if "self.mode.height = 640;" in text:
    start = text.index(marker)
    end = text.index("self.mode.height = 640;",start) + len("self.mode.height = 640;")
    wfd.write_text(text[:start]+marker+text[end:],encoding="utf-8")
# Upgrade an existing checkout as well as a fresh build.
old = "        let canvas = (self.mode.width, self.mode.height);\n"+marker+"\n        (self.mode.width, self.mode.height) = canvas;"
wfd.write_text(wfd.read_text(encoding="utf-8").replace(old,marker),encoding="utf-8")
replace_once(wfd, "                        if selected.is_none() && cea & (1 << 5) != 0 {", """                        if self.mode.fps == 60 && cea & (1 << 6) != 0
                            && !matches!(selected, Some(WfdMode { cea: 6, .. })) {
                            selected = Some(WfdMode { cea: 6, profile: profile as u8, level: bit as u8, ..Default::default() });
                        }
                        if selected.is_none() && cea & (1 << 5) != 0 {""")
replace_once(wfd,marker,"""        let canvas = (self.mode.width, self.mode.height, self.mode.fps);
        self.mode = selected.ok_or("projection_timing_mismatch")?;
        (self.mode.width, self.mode.height, self.mode.fps) = canvas;""")
replace_once(wfd, "            height: 720,", "            height: 640,")
replace_once(src / "session.rs", "    pub hevc: ClinkHevcMode,", "    pub hevc: ClinkHevcMode,\n    pub a10_fps: u32,")
replace_once(src / "session.rs", "            hevc: Default::default(),", "            hevc: Default::default(),\n            a10_fps: 30,")
init = "        let mut wfd = WfdSource::with_hevc_mode(a.local_ipv4.to_string(), ports, self.options.hevc);"
if "wfd.mode.height = h;" not in (src / "session.rs").read_text(encoding="utf-8"):
    replace_once(src / "session.rs", init, init+"""
        if let Some((w,h)) = self.options.picture_size {
            wfd.mode.width = w;
            wfd.mode.height = h;
        }""")
replace_once(src / "session.rs", "            wfd.mode.height = h;", "            wfd.mode.fps = self.options.a10_fps;\n            wfd.mode.height = h;")
# Owner and WFD both read the same immutable session options.
replace_once(src / "session.rs", "        let mut rtsp = RtspReader::default();",
             "        owner.app.canvas = self.options.picture_size;\n        let mut rtsp = RtspReader::default();")
path = src / "placeholder.rs"
source = path.read_text(encoding="utf-8")
if "pub fn for_rate(" not in source:
    a = source.index("    pub fn new() -> Result<Self> {")
    b = source.index("        let units = nal::units",a)
    arms = "".join(f'            ({w},{h},{rate}) => include_bytes!(concat!(env!("CARGO_MANIFEST_DIR"), "/../../kotlin/clink/src/main/resources/qiyuan-placeholder-{w}x{h}{suffix}.h264")),\n'
                   for w,h in [(1280,640),(1280,600),(1920,900),(2560,1200)]
                   for rate,suffix in [(30,""),(60,"-60")])
    source = source[:a]+"""    pub fn new() -> Result<Self> {
        Self::for_canvas((1280,640))
    }
    pub fn for_canvas(size: (u32,u32)) -> Result<Self> {
        Self::for_rate(size, 30)
    }
    pub fn for_rate(size: (u32,u32), fps: u32) -> Result<Self> {
        let clip: &[u8] = match (size.0,size.1,fps) {
""" + arms + """            _ => return Err("unknown_canvas_or_rate".into()),
        };
""" + source[b:]
    source = source.replace("Some(30.0)", "Some(fps as f64)", 1).replace("frames.len() == 30", "frames.len() == fps as usize",1)
    source = source.replace("fn fps(&self) -> u32 {\n        30", "fn fps(&self) -> u32 {\n        self.frames.len() as u32",1)
    path.write_text(source,encoding="utf-8")
tests = upstream / "rust/oxp-clink/tests/transport.rs"
replace_once(tests, '''            await_condition("media statistics", || {
                self.probe.reports.lock().unwrap().iter().any(&predicate)
''', '''            await_condition("media statistics", || {
                let errors = self.probe.errors.lock().unwrap();
                assert!(errors.is_empty(), "media worker error: {:?}", *errors);
                drop(errors);
                self.probe.reports.lock().unwrap().iter().any(&predicate)
''')
addition = Path(__file__).with_name("carlink_startup_tests.rs").read_text(encoding="utf-8")
marker = "    #[test]\n    fn output_tracks_emitted_sizes_views_and_statistics_across_reconnect() {"
replace_once(tests, marker, addition + "\n" + marker)
