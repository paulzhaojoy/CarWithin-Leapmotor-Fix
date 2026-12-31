// The static links still open GitHub's latest release if the API is unavailable.
async function showLatestRelease(url) {
  const response = await fetch(url, {cache: 'no-store'});
  if (!response.ok) throw new Error('Release unavailable');
  const {tag_name: tag} = await response.json();
  if (!/^v\d+\.\d+\.\d+$/.test(tag)) return;

  document.getElementById('version').textContent = tag;
}

showLatestRelease('./latest.json').catch(() =>
  showLatestRelease('https://api.github.com/repos/paulzhaojoy/CarWithin-Leapmotor-Fix/releases/latest')
).catch(() => {
  // Keep the fallback links on network errors.
});
