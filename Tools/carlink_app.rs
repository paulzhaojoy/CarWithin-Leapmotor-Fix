// QiYuan Link 单应用目录。字段依据公开 MiAuto 0.1.4 中 UCarProto 的字段常量和成员类型。
// 只登记本 App 提供的 CarPlay 画面，不枚举或启动 iOS 上的其他应用。
use crate::{protocol::{FieldValue as V, Fields}, require, Result};
use std::{collections::BTreeMap, time::{SystemTime, UNIX_EPOCH}};

pub const APP_ID: u64 = 1001; // 本连接内稳定的应用编号，与其他应用及身份资源无关。
const PACKAGE: &str = "com.hanlinzhou.SameDeviceCarPlayPoC";
const LABEL: &str = "CarWithin";
const CATEGORY: u64 = 14; // AppCategory.SYSTEM，登记为本 App 的车载入口。
const ICON: &[u8] = include_bytes!("qiyuan_icon.png"); // 编译期只读 PNG；生成步骤限制为 128 像素、64 KiB 内。

#[derive(Default)]
pub struct Catalog {
    pub canvas: Option<(u32,u32)>,
    active: Option<(u64, u64, u64)>, // 当前 displayMode、应用状态；STOP 清空，PAUSE 保留供恢复。
}

fn fields(values: impl IntoIterator<Item = (u32, V)>) -> Result<Vec<u8>> {
    Fields(values.into_iter().collect::<BTreeMap<_, _>>()).encode()
}

/// 编码单应用列表正文；外层加密、消息类型及请求序号由 Owner 负责。
pub fn list() -> Result<Vec<u8>> {
    let app = fields([(1, V::Varint(APP_ID)), (2, V::Bytes(LABEL.as_bytes().to_vec())), (3, V::Varint(CATEGORY))])?;
    fields([(1, V::Varint(1)), (2, V::Bytes(app))])
}

// 请求字段 2 为 repeated int32，可采用 packed 或普通 varint；最多接收 32 个编号、16 KiB。
fn requested_ids(body: &[u8]) -> Result<Vec<u64>> {
    require(body.len() <= 16_384, "app_request_too_large")?;
    fn number(body: &[u8], at: &mut usize) -> Result<u64> {
        let mut value = 0;
        for shift in (0..=63).step_by(7) {
            let byte = *body.get(*at).ok_or("truncated_app_request")?;
            *at += 1;
            require(shift < 63 || byte <= 1, "app_varint_overflow")?;
            value |= u64::from(byte & 127) << shift;
            if byte & 128 == 0 { return Ok(value); }
        }
        Err("app_varint_overflow".into())
    }
    let mut at = 0;
    let mut ids = Vec::new();
    while at < body.len() {
        let tag = number(body, &mut at)?;
        require(tag >> 3 > 0 && tag >> 3 < 1 << 29, "invalid_app_field")?;
        match tag & 7 {
            0 => {
                let value = number(body, &mut at)?;
                if tag >> 3 == 2 { ids.push(value); }
            }
            1 | 2 | 5 => {
                let size = match tag & 7 { 1 => 8, 5 => 4, _ => usize::try_from(number(body, &mut at)?)? };
                require(size <= body.len() - at, "truncated_app_request")?;
                let end = at + size;
                if tag >> 3 == 2 {
                    require(tag & 7 == 2, "invalid_app_id_type")?;
                    while at < end {
                        ids.push(number(&body[..end], &mut at)?);
                        require(ids.len() <= 32, "too_many_app_ids")?;
                    }
                } else { at = end; }
            }
            _ => return Err("invalid_app_wire_type".into()),
        }
        require(ids.len() <= 32, "too_many_app_ids")?;
    }
    Ok(ids)
}

/// 按请求编号编码详情；无编号表示查询全部，只有未知编号时回复空目录，不输出请求内容。
pub fn detail(body: &[u8]) -> Result<Vec<u8>> {
    let ids = requested_ids(body)?;
    if !ids.is_empty() && !ids.contains(&APP_ID) { return fields([(1, V::Varint(0))]); }
    let app = fields([
        (1, V::Varint(APP_ID)), (2, V::Bytes(LABEL.as_bytes().to_vec())),
        (3, V::Varint(CATEGORY)), (4, V::Bytes(PACKAGE.as_bytes().to_vec())), (5, V::Bytes(ICON.to_vec())),
    ])?;
    fields([(1, V::Varint(1)), (2, V::Bytes(app))])
}

// CarLink AppStateChanged: displayRotation and visibleRegion.mode are independent.
const FULL: u64 = 3;
const WINDOW: u64 = 1;
fn state(canvas: Option<(u32,u32)>, id: u64, layout: u64, value: u64) -> Result<Vec<u8>> {
    let (w,h) = canvas.unwrap_or((1280,640));
    let millis = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis().min(u64::MAX as u128) as u64;
    // Coordinates are pixels of the encoded frame, not of the vehicle panel.
    let region = fields([(1,V::Varint(layout)), (2,V::Varint(w.into())), (3,V::Varint(h.into())),
        (4,V::Varint(0)), (5,V::Varint(0)), (6,V::Varint(w.into())), (7,V::Varint(h.into()))])?;
    fields([(1,V::Varint(id)), (2,V::Varint(u64::from(value == 3))),
        (3,V::Varint(0)), (4,V::Varint(value)), (5,V::Varint(millis)),
        (6,V::Bytes(region)), (7,V::Varint(1))])
}

impl Catalog {
    /// 返回应用状态及是否请求关键帧；未知应用／动作不执行，错误负载不改变当前状态。
    pub fn invoke(&mut self, body: &[u8]) -> Result<Option<(Vec<u8>, bool)>> {
        require(body.len() <= 16_384, "app_request_too_large")?;
        let f = Fields::decode(body)?;
        let id = f.number(1)?;
        if !matches!(id, APP_ID | 10 | 11) { return Ok(None); }
        if f.0.contains_key(&2) {
            let package = f.bytes(2)?;
            // 显式空字符串与 proto 默认省略字段等价；非空包名必须匹配本 App。
            if id == APP_ID && !package.is_empty() && package != PACKAGE.as_bytes() { return Ok(None); }
        }
        let action = f.number(3)?;
        let mode = f.number(4)?;
        require(mode <= u64::from(u32::MAX), "invalid_app_mode")?;
        let current = self.active.filter(|a| a.0 == id);
        let old = current.map_or(FULL, |a| a.1);
        let layout = match action {
            // Start in landscape. Treat A10 app UPDATE as a target, not a rotation.
            0 => FULL,
            4 if id == APP_ID => if mode == 1 { WINDOW } else { FULL },
            4 if current.is_some() && old == FULL => WINDOW,
            4 => FULL,
            _ => old,
        };
        let value = match action {
            0 | 3 => 3,
            4 if id == APP_ID && current.is_none() => 1,
            4 => 3,
            1 | 2 => action,
            _ => return Ok(None),
        };
        let reply = state(self.canvas, id, layout, value)?;
        if value == 3 || current.is_some() {
            self.active = (value != 1).then_some((id, layout, value));
        }
        Ok(Some((reply, value == 3)))
    }

    /// 车机前后台切换只同步本应用状态；停止后不因收到前台通知而自行重启应用。
    pub fn foreground(&mut self, show: bool) -> Result<Option<Vec<u8>>> {
        let Some((id, mode, _)) = self.active else { return Ok(None); };
        let value = if show { 3 } else { 2 };
        self.active = Some((id, mode, value));
        state(self.canvas, id, mode, value).map(Some)
    }

    /// 正常退出前发送 DESTROYED，清除本轮可见状态；写出不代表车机已经收起窗口。
    pub fn withdraw(&mut self) -> Result<Option<Vec<u8>>> {
        let Some((id, mode, _)) = self.active.take() else { return Ok(None); };
        state(self.canvas, id, mode, 4).map(Some)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn a10_app_landscape_and_full_frame() {
        let mut catalog = Catalog::default();
        // Synthetic protobuf requests with the lengths and transitions seen on A10.
        for (request, layout) in [
            (&[8,233,7,32,1][..], FULL),
            (&[8,233,7,24,4][..], FULL),
            (&[8,233,7,24,4,32,1][..], WINDOW),
            (&[8,233,7,24,4,32,1][..], WINDOW),
            (&[8,233,7,24,4][..], FULL),
            (&[8,11,24,4][..], FULL),
        ] {
            let (body, key) = catalog.invoke(request).unwrap().unwrap();
            assert!(key);
            for bytes in [body, catalog.foreground(false).unwrap().unwrap(), catalog.foreground(true).unwrap().unwrap()] {
                let f = Fields::decode(&bytes).unwrap();
                assert_eq!(f.number(3).unwrap(), 0);
                let region = Fields::decode(f.bytes(6).unwrap()).unwrap();
                assert_eq!([1,2,3,4,5,6,7].map(|n| region.number(n).unwrap()), [layout,1280,640,0,0,1280,640]);
            }
        }
    }
    #[test]
    fn a10_canvas_tracks_fullscreen_and_window() {
        for (w,h) in [(1280,600),(1280,640),(1920,900),(2560,1200)] {
            let mut c = Catalog {canvas: Some((w,h)), ..Default::default()};
            for action in [0,4,3] {
                let body = fields([(1,V::Varint(APP_ID)),(3,V::Varint(action)),(4,V::Varint(1))]).unwrap();
                let response = Fields::decode(&c.invoke(&body).unwrap().unwrap().0).unwrap();
                let r = Fields::decode(response.bytes(6).unwrap()).unwrap();
                assert_eq!([2,3,6,7].map(|i| r.number(i).unwrap()), [w as u64,h as u64,w as u64,h as u64]);
            }
        }
    }
    #[test]
    fn a10_window_lifecycle() {
        let mut c = Catalog::default();
        for id in [10, 11] {
            for (action, expected, layout) in [(0,3,3),(0,3,3),(4,3,1),(2,2,1),(3,3,1),(4,3,3),(1,1,3)] {
                let req = fields([(1,V::Varint(id)),(3,V::Varint(action))]).unwrap();
                let (body, key) = c.invoke(&req).unwrap().unwrap();
                let r = Fields::decode(&body).unwrap();
                assert_eq!((r.number(1).unwrap(),r.number(4).unwrap(),key),(id,expected,expected==3));
                let view = Fields::decode(r.bytes(6).unwrap()).unwrap();
                assert_eq!((view.number(1).unwrap(),view.number(6).unwrap(),view.number(7).unwrap()),(layout,1280,640));
            }
            assert!(c.withdraw().unwrap().is_none());
        }
    }
    #[test]
    fn qiyuan_catalog_list_and_icon_have_real_protocol_fields() {
        let list = Fields::decode(&list().unwrap()).unwrap();
        assert_eq!(list.number(1).unwrap(), 1);
        let app = Fields::decode(list.bytes(2).unwrap()).unwrap();
        assert_eq!(app.number(1).unwrap(), APP_ID);
        let detail = Fields::decode(&detail(&[8, 1, 18, 2, 0xe9, 7]).unwrap()).unwrap();
        let app = Fields::decode(detail.bytes(2).unwrap()).unwrap();
        assert_eq!(app.bytes(4).unwrap(), PACKAGE.as_bytes());
        assert!(app.bytes(5).unwrap().starts_with(b"\x89PNG\r\n\x1a\n"));
        assert!(app.bytes(5).unwrap().len() <= 65_536);
    }
    #[test]
    fn qiyuan_detail_accepts_both_repeated_encodings_and_rejects_truncation() {
        assert_eq!(requested_ids(&[16, 0xe9, 7, 16, 2]).unwrap(), vec![1001, 2]);
        assert_eq!(requested_ids(&[18, 3, 0xe9, 7, 2]).unwrap(), vec![1001, 2]);
        assert!(requested_ids(&[18, 1, 0x80]).is_err());
        assert!(requested_ids(&[16, 0x80]).is_err());
        assert!(requested_ids(&[16, 1].repeat(33)).is_err());
        assert_eq!(Fields::decode(&detail(&[16, 2]).unwrap()).unwrap().number(1).unwrap(), 0);
    }
    #[test]
    fn qiyuan_invoke_transitions_keep_landscape_and_do_not_restart_after_stop() {
        let mut catalog = Catalog::default();
        let invoke = |action, mode| fields([(1,V::Varint(APP_ID)),(3,V::Varint(action)),(4,V::Varint(mode))]).unwrap();
        for (action, show) in [(0,1),(2,0),(3,1),(4,1),(1,0),(4,0)] {
            let (body, keyframe) = catalog.invoke(&invoke(action,3)).unwrap().unwrap();
            let fields = Fields::decode(&body).unwrap();
            assert_eq!(fields.number(2).unwrap(), show);
            assert_eq!(fields.number(3).unwrap(), 0);
            assert_eq!(keyframe, show == 1);
            assert!(fields.number(5).unwrap() > 0);
        }
        assert!(catalog.foreground(true).unwrap().is_none());
        catalog.invoke(&invoke(0,3)).unwrap();
        assert_eq!(Fields::decode(&catalog.withdraw().unwrap().unwrap()).unwrap().number(4).unwrap(),4);
        assert!(catalog.withdraw().unwrap().is_none());
        assert!(catalog.invoke(&fields([(1,V::Varint(9))]).unwrap()).unwrap().is_none());
        assert!(catalog.invoke(&fields([(1,V::Varint(APP_ID)),(2,V::Bytes(b"other.app".to_vec()))]).unwrap()).unwrap().is_none());
        assert!(catalog.foreground(true).unwrap().is_none());
        assert!(catalog.invoke(&fields([(1,V::Varint(APP_ID)),(2,V::Bytes(vec![]))]).unwrap()).unwrap().is_some());
    }
}
