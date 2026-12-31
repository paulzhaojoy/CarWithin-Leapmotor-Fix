const feedback = document.querySelector('#feedback form');
const photos = [...feedback.querySelectorAll('input[type=file]')];
function validatePhotos() {
  const files = photos.flatMap(input => [...input.files]);
  const invalid = files.some(file => !['image/jpeg', 'image/png'].includes(file.type));
  const total = files.reduce((bytes, file) => bytes + file.size, 0);
  const error = invalid ? '请选择 JPG 或 PNG 图片。' :
    total > 10000000 ? '图片合计超过 10 MB，请压缩或减少图片。' : '';
  feedback.querySelector('[role=alert]').textContent = error;
  feedback.querySelector('button').disabled = !!error;
  return !error;
}
photos.forEach(input => input.addEventListener('change', validatePhotos));
const endpoint = feedback.action;
const delivery = document.getElementById('delivery');
const submitFeedback = feedback.querySelector('button');
submitFeedback.disabled = false;
feedback.addEventListener('submit', async event => {
  event.preventDefault();
  if (!validatePhotos()) return;
  const data = new FormData(feedback);
  if (!data.get('message').trim()) {
    delivery.textContent = '请填写反馈内容。';
    return;
  }
  const fields = [...feedback.querySelectorAll('input, textarea, button')];
  fields.forEach(field => field.disabled = true);
  delivery.textContent = '发送中…';
  try {
    const result = await fetch(endpoint, {method:'POST', body:data, credentials:'omit', signal:AbortSignal.timeout(60000)});
    if ([400, 413, 429].includes(result.status)) {
      delivery.textContent = result.status === 429 ? '反馈较多，请稍后重试或直接发送邮件。' : '请检查反馈内容和图片格式、大小后重试。';
      return;
    }
    if (!result.ok || (await result.json()).ok !== true) throw new Error();
    delivery.textContent = '邮件服务器已接收反馈，谢谢！';
    feedback.reset();
  } catch {
    delivery.textContent = '未能确认发送结果。请通过上方邮箱直接发送反馈。';
  } finally {
    fields.forEach(field => field.disabled = false);
  }
});
