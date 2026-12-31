async function countVisitors() {
  const label = document.getElementById('visitors');
  if (location.hostname !== 'ztsdut.github.io') {
    label.textContent = '仅官网统计';
    return;
  }
  const key = 'carwithin-visitor';
  const headers = {'x-bsz-referer': 'https://ztsdut.github.io/CarWithin-Leapmotor-Edition/'};
  try {
    const id = localStorage.getItem(key);
    if (id) headers.Authorization = 'Bearer ' + id;
  } catch { /* Private browsing may block storage. */ }
  try {
    const response = await fetch('https://bsz.iirose.cn/api', {
      method: 'POST', headers, credentials: 'omit', referrerPolicy: 'no-referrer',
      signal: AbortSignal.timeout(8000)
    });
    if (!response.ok) throw new Error('Counter unavailable');
    const {success, data} = await response.json();
    if (!success || !Number.isSafeInteger(data.page_uv) || data.page_uv < 1) throw new Error('Invalid count');
    label.textContent = data.page_uv.toLocaleString('zh-CN') + ' 人';
    const id = response.headers.get('Set-Bsz-Identity');
    if (id) {
      try { localStorage.setItem(key, id); } catch { /* Storage is optional. */ }
    }
  } catch {
    label.textContent = '暂不可用';
  }
}
countVisitors();
