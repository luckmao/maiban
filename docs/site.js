'use strict';
(() => {
  const one = s => document.querySelector(s);
  const all = s => [...document.querySelectorAll(s)];
  const root = document.documentElement;
  const bar = one('.topbar');
  const nav = one('#nav');
  const toggle = one('#mobile-toggle');
  const links = all('nav a');
  const sections = links.map(link => one(link.hash));
  const theme = one('#theme');
  function refreshTheme() {
    const dark = root.dataset.theme === 'dark';
    theme.setAttribute('aria-label', dark ? '切换到浅色模式' : '切换到深色模式');
    theme.querySelector('use').setAttribute('href', dark ? '#moon' : '#sun');
    one('meta[name="theme-color"]').content = dark ? '#0e101a' : '#f6f7fa';
  }
  refreshTheme();
  theme.addEventListener('click', () => {
    root.dataset.theme = root.dataset.theme === 'dark' ? 'light' : 'dark';
    try { localStorage.setItem('maiban-theme', root.dataset.theme); } catch {}
    refreshTheme();
  });
  function setNav(open) {
    nav.classList.toggle('open', open);
    toggle.setAttribute('aria-expanded', open);
    toggle.setAttribute('aria-label', open ? '关闭导航' : '展开导航');
    toggle.querySelector('use').setAttribute('href', open ? '#close' : '#toggle');
  }
  toggle.addEventListener('click', () => setNav(!nav.classList.contains('open')));
  document.addEventListener('click', e => {
    if (!toggle.contains(e.target) && nav.classList.contains('open')) setNav(false);
  });
  bar.addEventListener('focusout', e => {
    if (!bar.contains(e.relatedTarget) && nav.classList.contains('open')) setNav(false);
  });

  let current;
  function highlightNav() {
    bar.classList.toggle('scrolled', scrollY > 20);
    const bottom = scrollY + innerHeight >= root.scrollHeight - 2;
    const top = Math.min(innerHeight * 0.38, 310);
    const index = bottom ? links.length - 1 : sections.reduce((last, section, i) =>
      section.getBoundingClientRect().top <= top ? i : last, 0);
    if (current === index) return;
    current = index;
    links.forEach((link, i) => {
      if (i === index) link.setAttribute('aria-current', 'location');
      else link.removeAttribute('aria-current');
    });
  }
  highlightNav();
  window.addEventListener('scroll', highlightNav, { passive:true });
  window.addEventListener('resize', highlightNav);

  const caps = all('#options button');
  const once = one('#once');
  let cap = 80;
  let chargingOnce = false;
  function charge() {
    const target = chargingOnce ? 100 : cap;
    one('#power-number').firstChild.nodeValue = target;
    one('#fill').style.width = target + '%';
    caps.forEach(b => b.setAttribute('aria-pressed', parseInt(b.textContent) === cap));
    once.setAttribute('aria-pressed', chargingOnce);
    once.querySelector('span').textContent = chargingOnce ? '取消本次充满' : '本次充满 100%';
    one('#charge-state').textContent = chargingOnce ?
      '本次充满后，自动恢复 ' + cap + '% 上限' : '充到 ' + cap + '% 时暂停充电';
  }
  caps.forEach(button => button.addEventListener('click', () => {
    cap = parseInt(button.textContent);
    chargingOnce = false;
    charge();
  }));
  once.addEventListener('click', () => {
    chargingOnce = !chargingOnce;
    charge();
  });

  const desktop = one('#desktop');
  const cat = one('#mini-cat');
  const panel = one('#panel');
  const extra = one('#extras');
  const showPanel = one('#toggle-panel');
  const showIcons = one('#toggle-icons');
  function positionPanel() {
    if (panel.hidden) return;
    const x = cat.offsetLeft + cat.offsetWidth / 2;
    const center = Math.max(panel.offsetWidth / 2 + 10, Math.min(desktop.clientWidth - panel.offsetWidth / 2 - 10, x));
    panel.style.setProperty('--anchor', center + 'px');
    panel.style.setProperty('--pointer', (x - center + panel.offsetWidth / 2) + 'px');
  }
  new ResizeObserver(positionPanel).observe(desktop);
  function setPanel(open) {
    panel.hidden = !open;
    one('.panel-off').hidden = open;
    showPanel.textContent = open ? '收起面板' : '展开面板';
    [showPanel, cat].forEach(b => b.setAttribute('aria-expanded', open));
    positionPanel();
  }
  function toggleIcons() {
    extra.hidden = !extra.hidden;
    showIcons.setAttribute('aria-expanded', !extra.hidden);
    showIcons.textContent = extra.hidden ? '展开隐藏区' : '收起隐藏区';
    positionPanel();
  }
  showIcons.addEventListener('click', toggleIcons);
  showPanel.addEventListener('click', () => setPanel(panel.hidden));
  cat.addEventListener('click', e => e.ctrlKey ? toggleIcons() : setPanel(panel.hidden));
  cat.addEventListener('contextmenu', e => {
    e.preventDefault();
    toggleIcons();
  });
  document.addEventListener('keydown', e => {
    if (e.key !== 'Escape') return;
    if (nav.classList.contains('open')) {
      setNav(false);
      toggle.focus();
    } else if (current === 2) setPanel(false);
  });
  const skins = [
    ['pearl','A · 原生极简','#fafbfd'], ['carbon','B · 石墨仪表','#181d24'],
    ['glass','C · 极光玻璃','#fbfcff'], ['forest','D · 青山晨雾','#eff6ee'],
    ['liquid','E · 液态玻璃','#e8eff8']
  ];
  let skin = 4;
  function changeSkin(step) {
    skin = (skin + step + skins.length) % skins.length;
    const [id, name, color] = skins[skin];
    one('#preview').src = './assets/preview-' + id + '.webp';
    one('#preview').alt = name + '主题的麦伴常用功能面板，展示三个仪表、温度曲线和风扇转速';
    one('#skin-name').textContent = name;
    panel.style.setProperty('--pointer-color', color);
    setPanel(true);
  }
  one('#prev').addEventListener('click', () => changeSkin(-1));
  one('#next').addEventListener('click', () => changeSkin(1));
})();
