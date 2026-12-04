/*
 * Behaviour of the manual pages. Every page works without it (the topic is
 * plain HTML); with it, a page gains the topic tree, breadcrumbs, search,
 * a print button, "On this page", and links to the previous and next topic.
 *
 * Text is always inserted with textContent, never as HTML.
 */
(function () {
  'use strict';

  const toc = window.MANUAL_TOC || [];
  const body = document.body;
  const root = body.dataset.root || '';
  const current = body.dataset.topic || 'index.html';
  const flat = toc.flatMap((g) => g.topics.map((t) => ({ ...t, group: g.group })));
  const here = flat.findIndex((t) => t.path === current);

  const el = (tag, attrs = {}, ...children) => {
    const node = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs)) {
      if (k === 'text') node.textContent = v;
      else if (k === 'class') node.className = v;
      else node.setAttribute(k, v);
    }
    for (const child of children) if (child) node.append(child);
    return node;
  };

  const icon = (paths) => {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('fill', 'none');
    svg.setAttribute('stroke', 'currentColor');
    svg.setAttribute('stroke-width', '2');
    svg.setAttribute('stroke-linecap', 'round');
    svg.setAttribute('aria-hidden', 'true');
    for (const d of paths) {
      const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
      p.setAttribute('d', d);
      svg.append(p);
    }
    return svg;
  };

  // ---------------------------------------------------------- topic tree

  function buildTopics() {
    const nav = document.querySelector('.topics');
    if (!nav) return;
    for (const group of toc) {
      const list = el('ul');
      for (const topic of group.topics) {
        const link = el('a', { href: root + topic.path, text: topic.title });
        if (topic.path === current) link.setAttribute('aria-current', 'page');
        list.append(el('li', {}, link));
      }
      const details = el('details', {}, el('summary', { text: group.group }), list);
      details.open = true;
      nav.append(details);
    }
  }

  // ---------------------------------------------------------- breadcrumbs

  function buildBreadcrumbs() {
    const h1 = document.querySelector('article h1');
    if (!h1 || here < 0 || current === 'index.html') return;
    const crumbs = el(
      'ol',
      { class: 'breadcrumbs', 'aria-label': 'Breadcrumbs' },
      el('li', {}, el('a', { href: root + 'index.html', text: 'Manual' })),
      el('li', { text: flat[here].group }),
    );
    h1.before(crumbs);
  }

  // ---------------------------------------------------- on this page

  function buildOnThisPage() {
    const page = document.querySelector('.page');
    const headings = [...document.querySelectorAll('article h2[id]')];
    if (!page || headings.length < 2) return;
    const list = el('ul');
    const links = headings.map((h) => {
      const a = el('a', { href: '#' + h.id, text: h.textContent });
      list.append(el('li', {}, a));
      return a;
    });
    page.append(el('aside', { class: 'on-this-page', 'aria-label': 'On this page' }, el('h2', { text: 'On this page' }), list));

    if (!('IntersectionObserver' in window)) return;
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          links.forEach((a) => a.classList.toggle('active', a.hash === '#' + entry.target.id));
        }
      },
      { rootMargin: '-80px 0px -70% 0px' },
    );
    headings.forEach((h) => observer.observe(h));
  }

  // ------------------------------------------------------- prev / next

  function buildPager() {
    const article = document.querySelector('article');
    if (!article || here < 0) return;
    const pager = el('nav', { class: 'pager', 'aria-label': 'Previous and next topic' });
    const prev = flat[here - 1];
    const next = flat[here + 1];
    if (prev) pager.append(el('a', { class: 'prev', href: root + prev.path, rel: 'prev' }, el('span', { class: 'dir', text: 'Previous' }), document.createTextNode(prev.title)));
    if (next) pager.append(el('a', { class: 'next', href: root + next.path, rel: 'next' }, el('span', { class: 'dir', text: 'Next' }), document.createTextNode(next.title)));
    article.append(pager);
    article.append(
      el('footer', { class: 'site-footer', text: 'Dispatch user manual. Figures are taken from the app itself by the end-to-end tests.' }),
    );
  }

  // ------------------------------------------------------------ search

  let index = null;

  /** Fetches every topic once and keeps its text; falls back to the summaries. */
  async function loadIndex() {
    if (index) return index;
    const cached = sessionStorage.getItem('manual-index-v1');
    if (cached) return (index = JSON.parse(cached));
    try {
      const parser = new DOMParser();
      index = await Promise.all(
        flat.map(async (t) => {
          const response = await fetch(root + t.path);
          if (!response.ok) throw new Error(String(response.status));
          const doc = parser.parseFromString(await response.text(), 'text/html');
          const text = (doc.querySelector('article')?.textContent || '').replace(/\s+/g, ' ').trim();
          return { path: t.path, title: t.title, group: t.group, text };
        }),
      );
      sessionStorage.setItem('manual-index-v1', JSON.stringify(index));
    } catch {
      // Opened from the file system: no fetch. Search titles and summaries.
      index = flat.map((t) => ({ path: t.path, title: t.title, group: t.group, text: t.summary }));
    }
    return index;
  }

  function highlight(text, words) {
    const span = el('span', { class: 'result-text' });
    const pattern = new RegExp('(' + words.map((w) => w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('|') + ')', 'ig');
    let last = 0;
    for (const match of text.matchAll(pattern)) {
      span.append(document.createTextNode(text.slice(last, match.index)));
      span.append(el('mark', { text: match[0] }));
      last = match.index + match[0].length;
    }
    span.append(document.createTextNode(text.slice(last)));
    return span;
  }

  function search(entries, query) {
    const words = query.toLowerCase().split(/\s+/).filter((w) => w.length > 1);
    if (words.length === 0) return { words, hits: [] };
    const hits = [];
    for (const entry of entries) {
      const title = entry.title.toLowerCase();
      const text = entry.text.toLowerCase();
      if (!words.every((w) => title.includes(w) || text.includes(w))) continue;
      let score = 0;
      for (const w of words) {
        if (title.includes(w)) score += 10;
        score += Math.min(5, text.split(w).length - 1);
      }
      const at = Math.max(0, text.indexOf(words[0]) - 60);
      const snippet = (at > 0 ? '… ' : '') + entry.text.slice(at, at + 150).trim() + ' …';
      hits.push({ ...entry, score, snippet });
    }
    hits.sort((a, b) => b.score - a.score);
    return { words, hits: hits.slice(0, 8) };
  }

  function buildSearch(tools) {
    const input = el('input', {
      type: 'search',
      placeholder: window.matchMedia('(max-width: 640px)').matches ? 'Search' : 'Search the manual',
      'aria-label': 'Search the manual',
      autocomplete: 'off',
      role: 'combobox',
      'aria-expanded': 'false',
      'aria-controls': 'search-results',
    });
    const results = el('ul', { class: 'search-results', id: 'search-results', role: 'listbox', hidden: '' });
    const box = el('div', { class: 'search', role: 'search' }, icon(['M11 19a8 8 0 1 0 0-16 8 8 0 0 0 0 16z', 'M21 21l-4.3-4.3']), input, results);
    tools.append(box);

    let selected = -1;
    const options = () => [...results.querySelectorAll('a')];
    const close = () => {
      results.hidden = true;
      input.setAttribute('aria-expanded', 'false');
      selected = -1;
    };
    const select = (i) => {
      const all = options();
      selected = Math.max(-1, Math.min(i, all.length - 1));
      all.forEach((a, n) => a.setAttribute('aria-selected', String(n === selected)));
    };

    input.addEventListener('input', async () => {
      const query = input.value.trim();
      if (query.length < 2) return close();
      const { words, hits } = search(await loadIndex(), query);
      results.replaceChildren();
      if (hits.length === 0) {
        results.append(el('li', { class: 'empty', text: 'No topic matches "' + query + '".' }));
      }
      for (const hit of hits) {
        results.append(
          el(
            'li',
            { role: 'presentation' },
            el(
              'a',
              { href: root + hit.path, role: 'option' },
              el('span', { class: 'result-title', text: hit.title }),
              el('span', { class: 'result-path', text: ' · ' + hit.group }),
              highlight(hit.snippet, words),
            ),
          ),
        );
      }
      results.hidden = false;
      input.setAttribute('aria-expanded', 'true');
      selected = -1;
    });

    input.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowDown') { e.preventDefault(); select(selected + 1); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); select(selected - 1); }
      else if (e.key === 'Enter') {
        const target = options()[selected] || options()[0];
        if (target) { e.preventDefault(); location.href = target.href; }
      } else if (e.key === 'Escape') { close(); }
    });
    document.addEventListener('click', (e) => { if (!box.contains(e.target)) close(); });
    document.addEventListener('keydown', (e) => {
      if (e.key === '/' && document.activeElement !== input && !/input|textarea/i.test(document.activeElement?.tagName || '')) {
        e.preventDefault();
        input.focus();
      }
    });
  }

  // ----------------------------------------------------------- toolbar

  function buildToolbar() {
    const masthead = document.querySelector('.masthead');
    if (!masthead) return;
    const tools = el('div', { class: 'masthead-tools' });
    buildSearch(tools);

    const print = el('button', { type: 'button', class: 'tool-button print-button', title: 'Print this topic' }, icon(['M6 9V3h12v6', 'M6 18H4a1 1 0 0 1-1-1v-6a1 1 0 0 1 1-1h16a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1h-2', 'M6 14h12v7H6z']), el('span', { text: 'Print' }));
    print.addEventListener('click', () => window.print());
    tools.append(print);

    const menu = el('button', { type: 'button', class: 'tool-button menu-button', 'aria-label': 'Topics', 'aria-expanded': 'false' }, icon(['M4 6h16', 'M4 12h16', 'M4 18h16']));
    menu.addEventListener('click', () => {
      const open = body.classList.toggle('nav-open');
      menu.setAttribute('aria-expanded', String(open));
    });
    masthead.prepend(menu);
    masthead.append(tools);
  }

  buildToolbar();
  buildTopics();
  buildBreadcrumbs();
  buildOnThisPage();
  buildPager();
})();
